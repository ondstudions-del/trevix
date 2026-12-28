import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import '../models/models.dart';
import 'api.dart';
import 'i18n.dart';
import 'push.dart';

/// Contenido descifrado de un mensaje cifrado de extremo a extremo.
///
/// JSON dentro del texto cifrado: {"v":1, "t":"text|image|video|voice|gif|location|post", "b":"texto",
/// "f":{"k":clave, "m":mime, "s":bytes, "w":ancho, "h":alto, "d":segundos, "th":miniatura del video en base64},
/// "g":{gif}, "l":{"lat","lng","name"}, "p":{publicación compartida, como shared_post del servidor}}.
class E2eePayload {
  E2eePayload(this.raw);

  final Map<String, dynamic> raw;

  String get type => '${raw['t'] ?? 'text'}';
  String get body => '${raw['b'] ?? ''}';
  Map<String, dynamic>? get file => raw['f'] is Map ? Map<String, dynamic>.from(raw['f'] as Map) : null;
  Map<String, dynamic>? get gif => raw['g'] is Map ? Map<String, dynamic>.from(raw['g'] as Map) : null;
  Map<String, dynamic>? get location => raw['l'] is Map ? Map<String, dynamic>.from(raw['l'] as Map) : null;
  SharedPostRef? get sharedPost => type == 'post' && raw['p'] is Map ? SharedPostRef.fromJson(Map<String, dynamic>.from(raw['p'] as Map)) : null;
  String? get fileKey => file?['k'] is String ? file!['k'] as String : null;

  /// Archivo cifrado por partes (videos grandes): se descifra en streaming a disco.
  bool get fileChunked => file?['c'] == 1;
  String get mime => '${file?['m'] ?? ''}';
  int get duration => (file?['d'] as num?)?.toInt() ?? 0;
  double? get aspect {
    final w = (file?['w'] as num?)?.toDouble() ?? 0;
    final h = (file?['h'] as num?)?.toDouble() ?? 0;
    return w > 0 && h > 0 ? w / h : null;
  }

  /// Miniatura pequeña de un video (JPEG en base64), cifrada junto con el resto del mensaje.
  Uint8List? get thumb {
    final t = file?['th'];
    if (t is! String || t.isEmpty) return null;
    try {
      return base64Decode(t);
    } catch (_) {
      return null;
    }
  }

  /// Resumen en una línea (respuestas, vistas previas).
  String get summary => switch (type) {
        'image' => body.isNotEmpty ? '📷 $body' : '📷 ${tr('Foto')}',
        'video' => body.isNotEmpty ? '🎥 $body' : '🎥 ${tr('Video')}',
        'voice' => '🎤 ${tr('Nota de voz')}',
        'gif' => gif?['kind'] == 'sticker' ? 'Sticker' : 'GIF',
        'location' => '📍 ${tr('Ubicación')}',
        'post' => body.isNotEmpty ? body : tr('Publicación compartida'),
        _ => body,
      };
}

/// Estado del cifrado de la cuenta en el servidor.
class E2eeStatus {
  E2eeStatus(Map<String, dynamic> j)
      : configured = j['configured'] == true,
        keyId = (j['key_id'] as num?)?.toInt(),
        publicKey = j['public_key'] as String?,
        hasBackup = j['has_backup'] == true,
        salt = j['salt'] as String?,
        escrow = j['escrow'] == true,
        escrowOn = j['escrow_on'] == true;

  final bool configured;
  final int? keyId;
  final String? publicKey;
  final bool hasBackup;
  final String? salt;

  /// El servidor guarda la clave de los chats: cualquier sesión de la cuenta la recibe sin pedir nada.
  final bool escrow;
  final bool escrowOn;
}

class ChatMember {
  ChatMember(this.userId, this.keyId, this.publicKey);

  final int userId;
  final int? keyId;
  final String? publicKey;
}

/// Claves de un chat tal como las devuelve el servidor.
class ChatKeys {
  ChatKeys(Map<String, dynamic> j)
      : e2ee = j['e2ee'] == true,
        epoch = (j['epoch'] as num?)?.toInt() ?? 0,
        stale = j['stale'] == true,
        members = [
          for (final m in (j['members'] as List? ?? const []).whereType<Map>())
            ChatMember((m['user_id'] as num).toInt(), (m['key_id'] as num?)?.toInt(), m['public_key'] as String?),
        ],
        wraps = [for (final w in (j['wraps'] as List? ?? const []).whereType<Map>()) Map<String, dynamic>.from(w)];

  final bool e2ee;
  final int epoch;
  final bool stale;
  final List<ChatMember> members;
  final List<Map<String, dynamic>> wraps;

  bool get everyoneHasKey => members.isNotEmpty && members.every((m) => m.publicKey != null);
  List<String> get publicKeys => [for (final m in members) if (m.publicKey != null) m.publicKey!];
}

/// Archivo cifrado listo para subir (se borra después del envío).
class SealedFile {
  SealedFile(this.path, this.key, this.size, {this.chunked = false});

  final String path;
  final String key;
  final int size;
  final bool chunked;
}

/// Formato por partes: «TXC1» ‖ tamaño de parte (4 B) ‖ nonce base (12 B) y luego cada parte cifrada con AES-GCM
/// (cifrado ‖ etiqueta de 16 B). El nonce de la parte i es el base con sus últimos 4 bytes XOR i, y el AAD es i ‖
/// «es la última», así no se pueden reordenar, quitar ni añadir partes.
const _chunkMagic = [0x54, 0x58, 0x43, 0x31];
const _chunkSize = 1 << 20;

/// A partir de este tamaño el archivo se cifra por partes (los más chicos siguen el formato de siempre).
const e2eeChunkedFrom = 48 * 1024 * 1024;

List<int> _chunkNonce(List<int> base, int i) {
  final n = List<int>.from(base);
  n[8] ^= (i >> 24) & 0xff;
  n[9] ^= (i >> 16) & 0xff;
  n[10] ^= (i >> 8) & 0xff;
  n[11] ^= i & 0xff;
  return n;
}

List<int> _chunkAad(int i, bool last) => [(i >> 24) & 0xff, (i >> 16) & 0xff, (i >> 8) & 0xff, i & 0xff, last ? 1 : 0];

Future<int> _sealChunked(String inPath, String outPath, List<int> key, List<int> nonce) async {
  final aes = AesGcm.with256bits();
  final secret = SecretKey(key);
  final input = await File(inPath).open();
  final out = await File(outPath).open(mode: FileMode.write);
  try {
    final total = await input.length();
    await out.writeFrom([
      ..._chunkMagic,
      (_chunkSize >> 24) & 0xff,
      (_chunkSize >> 16) & 0xff,
      (_chunkSize >> 8) & 0xff,
      _chunkSize & 0xff,
      ...nonce,
    ]);
    var read = 0;
    var i = 0;
    while (read < total || (total == 0 && i == 0)) {
      final clear = await input.read(_chunkSize);
      read += clear.length;
      final last = read >= total;
      final box = await aes.encrypt(clear, secretKey: secret, nonce: _chunkNonce(nonce, i), aad: _chunkAad(i, last));
      await out.writeFrom(box.cipherText);
      await out.writeFrom(box.mac.bytes);
      i++;
      if (last) break;
    }
    await out.flush();
    return total;
  } finally {
    await input.close();
    await out.close();
  }
}

Future<void> _openChunked(String inPath, String outPath, List<int> key) async {
  final aes = AesGcm.with256bits();
  final secret = SecretKey(key);
  final input = await File(inPath).open();
  final out = await File(outPath).open(mode: FileMode.write);
  try {
    final total = await input.length();
    final header = await input.read(20);
    if (header.length < 20 || !List.generate(4, (k) => header[k] == _chunkMagic[k]).every((x) => x)) {
      throw const FormatException('chunked');
    }
    final size = (header[4] << 24) | (header[5] << 16) | (header[6] << 8) | header[7];
    final nonce = header.sublist(8, 20);
    var pos = 20;
    var i = 0;
    while (pos < total) {
      final take = min(size + 16, total - pos);
      final part = await input.read(take);
      pos += part.length;
      final last = pos >= total;
      final box = SecretBox(part.sublist(0, part.length - 16), nonce: _chunkNonce(nonce, i), mac: Mac(part.sublist(part.length - 16)));
      await out.writeFrom(await aes.decrypt(box, secretKey: secret, aad: _chunkAad(i, last)));
      i++;
    }
    await out.flush();
  } finally {
    await input.close();
    await out.close();
  }
}

/// La cuenta aún no tiene la clave en este teléfono (hay que crear o recuperar el PIN).
class E2eeLocked implements Exception {
  const E2eeLocked();

  @override
  String toString() => tr('Escribe tu contraseña para desbloquear tus chats cifrados.');
}

/// Cifrado de extremo a extremo de los chats.
///
/// - Cada cuenta tiene un par X25519; la privada vive en el llavero del teléfono y se respalda en el servidor cifrada
///   con una clave derivada del PIN de 6 dígitos (PBKDF2-SHA256 + HKDF). Del PIN sale también la prueba «auth».
/// - Cada chat tiene una clave AES-256 por época que quien escribe cifra para cada participante: HKDF de
///   ECDH(efímera, destinatario) ‖ ECDH(estática de quien cifra, destinatario).
/// - Los mensajes son AES-GCM con la clave de su época; los archivos, AES-GCM con una clave propia que viaja dentro
///   del mensaje.
class E2ee {
  E2ee._();

  static final E2ee instance = E2ee._();

  static const _pinIterations = 100000;
  static const _storage = FlutterSecureStorage(iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock));

  final _x25519 = X25519();
  final _aes = AesGcm.with256bits();
  final _random = Random.secure();

  int? _uid;
  SimpleKeyPair? _identity;
  String? _publicKey;
  int? _keyId;
  E2eeStatus? status;

  final Map<int, Map<int, SecretKey>> _epochKeys = {};
  final Map<int, ChatKeys> _chatKeys = {};
  final Map<int, E2eePayload?> _plain = {};
  final Set<String> _keptEpochs = {};

  bool get ready => _identity != null;
  String? get publicKey => _publicKey;

  /// Descarta lo que hay en memoria (al cerrar sesión). La clave queda en el llavero para la próxima vez.
  void forget() {
    _uid = null;
    _identity = null;
    _publicKey = null;
    _keyId = null;
    status = null;
    _pendingPassword = null;
    unlocking = null;
    _epochKeys.clear();
    _chatKeys.clear();
    _plain.clear();
    _plainOf.clear();
    _keptEpochs.clear();
  }

  String _privKey(int uid) => 'trevix_e2ee_priv_$uid';
  String _idKey(int uid) => 'trevix_e2ee_kid_$uid';

  Uint8List _bytes(int n) => Uint8List.fromList(List<int>.generate(n, (_) => _random.nextInt(256)));

  Future<E2eeStatus>? _loading;

  /// Carga la clave de este teléfono y comprueba con el servidor que sigue siendo la de la cuenta. Las llamadas
  /// simultáneas comparten la misma carga (si no, dos podrían crear claves nuevas a la vez).
  ///
  /// [create]: si no hay clave aquí ni copia en el servidor, crea una nueva. Lo desactivan los flujos que recuperan
  /// la clave por su cuenta (contraseña al entrar, VINCRIPTAR), y antes de crear se espera a que terminen.
  Future<E2eeStatus> load(int uid, {bool create = true}) {
    if (!create) return _load(uid, create: false);
    final running = _loading;
    if (running != null && _uid == uid) return running;
    final job = () async {
      try {
        await unlocking;
      } catch (_) {}
      return _load(uid, create: true);
    }();
    _loading = job;
    job.then((_) {}, onError: (_) {}).whenComplete(() {
      if (identical(_loading, job)) _loading = null;
    });
    return job;
  }

  Future<E2eeStatus> _load(int uid, {required bool create}) async {
    if (_uid != uid) {
      forget();
      _uid = uid;
    }
    final s = E2eeStatus((await api.get('me/keys')).map);
    status = s;
    if (_identity == null) {
      String? seed;
      try {
        seed = await _storage.read(key: _privKey(uid));
      } catch (_) {
        seed = null;
      }
      if (seed != null) {
        final pair = await _x25519.newKeyPairFromSeed(base64Decode(seed));
        final pub = base64Encode((await pair.extractPublicKey()).bytes);
        if (s.configured && s.publicKey == pub) {
          _identity = pair;
          _publicKey = pub;
          _keyId = s.keyId;
        }
      }
    } else if (!s.configured || s.publicKey != _publicKey) {
      _identity = null;
      _publicKey = null;
      _epochKeys.clear();
      _chatKeys.clear();
    } else {
      _keyId = s.keyId;
    }
    if (s.escrowOn) {
      try {
        await _syncEscrow(s, create: create);
      } on ApiException {
        // Sin conexión o la cuenta no usa cifrado (soporte): sigue como antes.
      }
    }
    await _shareWithNotifications();
    return status ?? s;
  }

  /// Copia de la clave en el servidor: la sube si este teléfono la tiene, la baja si falta aquí y, si no hay copia,
  /// crea una clave nueva. Así todas las sesiones leen los chats sin contraseña ni PIN.
  Future<void> _syncEscrow(E2eeStatus s, {required bool create}) async {
    final mine = _identity;
    if (mine != null) {
      if (!s.escrow) await api.put('me/keys/escrow', {'seed': base64Encode(await mine.extractPrivateKeyBytes())});
      return;
    }
    if (s.configured && s.escrow) {
      final res = (await api.get('me/keys/escrow')).map;
      final pair = await _x25519.newKeyPairFromSeed(base64Decode('${res['seed']}'));
      if (base64Encode((await pair.extractPublicKey()).bytes) != s.publicKey) return;
      await _keep(pair, (res['key_id'] as num?)?.toInt() ?? s.keyId, escrowed: true);
      return;
    }
    if (!create) return;
    // Sin clave en la cuenta, o con una que ningún teléfono subió (solo protegida con PIN o contraseña): clave nueva,
    // sin pedir nada. Los mensajes cifrados con la anterior quedan como «Mensaje no disponible».
    final pair = await _x25519.newKeyPair();
    final pub = base64Encode((await pair.extractPublicKey()).bytes);
    status = E2eeStatus((await api.put('me/keys', {'public_key': pub})).map);
    await _keep(pair, status!.keyId);
  }

  /// Las notificaciones de Android (PushService) descifran y responden con la misma clave que la app.
  Future<void> _shareWithNotifications() async {
    if (!AndroidPush.supported) return;
    final pair = _identity;
    final uid = _uid;
    final keyId = _keyId;
    if (pair == null || uid == null || keyId == null) return AndroidPush.forgetKey();
    await AndroidPush.shareKey(uid, keyId, base64Encode(await pair.extractPrivateKeyBytes()));
  }

  Future<void> _keep(SimpleKeyPair pair, int? keyId, {bool escrowed = false}) async {
    final uid = _uid!;
    final seed = await pair.extractPrivateKeyBytes();
    if (!escrowed && status?.escrowOn == true) {
      try {
        await api.put('me/keys/escrow', {'seed': base64Encode(seed)});
      } on ApiException {
        // Se vuelve a intentar en la próxima carga (load).
      }
    }
    await _storage.write(key: _privKey(uid), value: base64Encode(seed));
    if (keyId != null) await _storage.write(key: _idKey(uid), value: '$keyId');
    _identity = pair;
    _publicKey = base64Encode((await pair.extractPublicKey()).bytes);
    _keyId = keyId;
    _epochKeys.clear();
    _chatKeys.clear();
    _plain.clear();
    _plainOf.clear();
    await _shareWithNotifications();
  }

  // ---- PIN ----

  /// [auth, enc] derivados del PIN (PBKDF2 en otro hilo para no congelar la pantalla).
  static Future<List<Uint8List>> _pinKeys(String pin, Uint8List salt) => Isolate.run(() async {
        final master = await Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: _pinIterations, bits: 256)
            .deriveKeyFromPassword(password: pin, nonce: salt);
        final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
        final zero = List<int>.filled(32, 0);
        final auth = await hkdf.deriveKey(secretKey: master, nonce: zero, info: utf8.encode('trevix-pin-auth'));
        final enc = await hkdf.deriveKey(secretKey: master, nonce: zero, info: utf8.encode('trevix-pin-enc'));
        return [Uint8List.fromList(await auth.extractBytes()), Uint8List.fromList(await enc.extractBytes())];
      });

  Future<Map<String, String>> _backup(SimpleKeyPair pair, String pin, {int saltLength = 16}) async {
    final salt = _bytes(saltLength);
    final keys = await _pinKeys(pin, salt);
    final box = await _aes.encrypt(await pair.extractPrivateKeyBytes(),
        secretKey: SecretKey(keys[1]), nonce: _bytes(12), aad: utf8.encode('trevix-key-backup'));
    return {
      'blob': base64Encode(box.concatenation()),
      'salt': base64Encode(salt),
      'auth': base64Encode(keys[0]),
    };
  }

  /// Primera vez (o clave nueva tras olvidar el PIN): par nuevo, copia con el PIN y clave pública al servidor.
  /// Con una clave nueva, los mensajes cifrados anteriores ya no se pueden leer en este teléfono.
  Future<void> create(String pin, {int saltLength = 16}) async {
    final pair = await _x25519.newKeyPair();
    final pub = base64Encode((await pair.extractPublicKey()).bytes);
    final res = await api.put('me/keys', {'public_key': pub, 'backup': await _backup(pair, pin, saltLength: saltLength)});
    final s = E2eeStatus(res.map);
    status = s;
    await _keep(pair, s.keyId);
  }

  /// Recupera la clave de la cuenta en este teléfono con el PIN (403 en «pin» si no es correcto).
  Future<void> recover(String pin) async {
    final salt = status?.salt ?? E2eeStatus((await api.get('me/keys')).map).salt;
    if (salt == null) throw ApiException(404, 'no_backup', tr('Esta cuenta no tiene una copia de la clave con PIN.'));
    final keys = await _pinKeys(pin, base64Decode(salt));
    final res = (await api.post('me/keys/recover', {'auth': base64Encode(keys[0])})).map;
    final blob = base64Decode('${res['blob']}');
    final box = SecretBox.fromConcatenation(blob, nonceLength: 12, macLength: 16);
    final List<int> seed;
    try {
      seed = await _aes.decrypt(box, secretKey: SecretKey(keys[1]), aad: utf8.encode('trevix-key-backup'));
    } on SecretBoxAuthenticationError {
      throw ApiException(403, 'bad_pin', tr('El PIN no es correcto.'), {'pin': tr('El PIN no es correcto.')});
    }
    final pair = await _x25519.newKeyPairFromSeed(seed);
    final pub = base64Encode((await pair.extractPublicKey()).bytes);
    if (pub != res['public_key']) {
      throw ApiException(409, 'key_mismatch', tr('La copia de la clave no coincide con tu cuenta. Crea una clave nueva.'));
    }
    status = E2eeStatus((await api.get('me/keys')).map);
    await _keep(pair, (res['key_id'] as num?)?.toInt());
  }

  /// Cambia el PIN (misma clave, copia nueva).
  Future<void> changePin(String pin) async {
    final pair = _identity;
    if (pair == null) throw const E2eeLocked();
    status = E2eeStatus((await api.put('me/keys/backup', await _backup(pair, pin))).map);
  }

  // ---- Contraseña de la cuenta ----
  //
  // La copia de la clave se protege con la contraseña de TREVIX: al iniciar sesión los chats quedan cifrados y
  // legibles sin pedir nada más. Las cuentas que tenían PIN pasan a la contraseña la primera vez que se desbloquean.

  /// Las copias con la contraseña usan una sal de 24 bytes; las del PIN antiguo, de 16.
  static const _passwordSalt = 24;

  /// Contraseña escrita en este inicio de sesión (solo en memoria) para pasar a ella una clave que tenía PIN.
  String? _pendingPassword;

  bool get needsOldPin => _pendingPassword != null;

  /// Desbloqueo automático en curso tras iniciar sesión (para no pedir la contraseña mientras termina).
  Future<bool>? unlocking;

  /// La copia de la clave en el servidor ya está protegida con la contraseña de la cuenta.
  bool get backupUsesPassword {
    final salt = status?.salt;
    if (salt == null) return false;
    try {
      return base64Decode(salt).length == _passwordSalt;
    } catch (_) {
      return false;
    }
  }

  /// Protege la copia de la clave con [password] (tras iniciar sesión o cambiar la contraseña).
  Future<void> rewrapWithPassword(String password) async {
    final pair = _identity;
    if (pair == null) return;
    status = E2eeStatus((await api.put('me/keys/backup', await _backup(pair, password, saltLength: _passwordSalt))).map);
    _pendingPassword = null;
  }

  /// Comprueba que [password] es la contraseña de la cuenta (422 en «password» si no).
  Future<void> checkPassword(String password) => api.post('me/keys/password', {'password': password});

  /// Clave nueva protegida con la contraseña (si la copia no se puede abrir). Los mensajes cifrados anteriores ya no
  /// se podrán leer en este teléfono.
  Future<void> resetWithPassword(String password) => create(password, saltLength: _passwordSalt);

  /// Tras recuperar la clave con el PIN antiguo: si hay contraseña pendiente, la copia pasa a la contraseña.
  Future<void> migratePendingPassword() async {
    final pw = _pendingPassword;
    if (pw != null && ready) await rewrapWithPassword(pw);
  }

  /// Al iniciar sesión con contraseña: crea la clave si la cuenta no tiene, la recupera con la contraseña si falta
  /// en este teléfono y, si la copia aún usa el PIN antiguo, la pasa a la contraseña. Devuelve true si quedó lista;
  /// false si la copia es de un PIN antiguo y hay que escribirlo una vez (la contraseña queda pendiente).
  Future<bool> unlockWithPassword(int uid, String password) async {
    final s = await load(uid, create: false);
    if (ready) {
      // También si la contraseña se restableció por correo: la copia queda con la contraseña con la que entró.
      await rewrapWithPassword(password);
      return true;
    }
    if (!s.configured || !s.hasBackup) {
      await create(password, saltLength: _passwordSalt);
      return true;
    }
    if (!backupUsesPassword) {
      if (s.escrowOn) {
        // Copia solo con el PIN antiguo y ningún teléfono con la clave: clave nueva sin pedir el PIN.
        await resetWithPassword(password);
        return true;
      }
      _pendingPassword = password;
      return false;
    }
    try {
      await recover(password);
    } on ApiException catch (e) {
      // La copia se hizo con una contraseña anterior (se restableció): la que acaba de escribir es la buena.
      if (e.code != 'bad_pin' && e.code != 'key_mismatch') rethrow;
      await resetWithPassword(password);
    }
    return true;
  }

  // ---- VINCRIPTAR ----
  //
  // El teléfono que autoriza la vinculación envía la clave de la cuenta cifrada para una clave efímera del teléfono
  // nuevo (ECDH X25519 + HKDF + AES-GCM): el servidor solo guarda la caja, que no puede abrir.

  /// Par efímero del teléfono nuevo mientras espera la autorización.
  Future<SimpleKeyPair> linkKeyPair() => _x25519.newKeyPair();

  Future<String> linkPublic(SimpleKeyPair pair) async => base64Encode((await pair.extractPublicKey()).bytes);

  Future<SecretKey> _linkKey(List<int> shared, List<int> guestPublic) => Hkdf(hmac: Hmac.sha256(), outputLength: 32)
      .deriveKey(secretKey: SecretKey(shared), nonce: guestPublic, info: utf8.encode('trevix-vincriptar-key'));

  /// Teléfono que autoriza: la clave de la cuenta sellada para [guestPublic] (null si aquí no está desbloqueada).
  Future<String?> sealForLink(String guestPublic) async {
    final mine = _identity;
    if (mine == null) return null;
    final remote = base64Decode(guestPublic);
    if (remote.length != 32) return null;
    final eph = await _x25519.newKeyPair();
    final key = await _linkKey(await _ecdh(eph, remote), remote);
    final box = await _aes.encrypt(await mine.extractPrivateKeyBytes(),
        secretKey: key, nonce: _bytes(12), aad: utf8.encode('trevix-vincriptar'));
    return base64Encode(utf8.encode(jsonEncode({
      'v': 1,
      'epk': base64Encode((await eph.extractPublicKey()).bytes),
      'box': base64Encode(box.concatenation()),
    })));
  }

  /// Teléfono nuevo: abre la caja con su par efímero y guarda la clave si es la de la cuenta.
  Future<bool> openFromLink(int uid, String sealed, SimpleKeyPair pair) async {
    final m = jsonDecode(utf8.decode(base64Decode(sealed))) as Map<String, dynamic>;
    final mine = base64Decode(await linkPublic(pair));
    final key = await _linkKey(await _ecdh(pair, base64Decode('${m['epk']}')), mine);
    final box = SecretBox.fromConcatenation(base64Decode('${m['box']}'), nonceLength: 12, macLength: 16);
    final seed = await _aes.decrypt(box, secretKey: key, aad: utf8.encode('trevix-vincriptar'));
    final s = await load(uid, create: false);
    final account = await _x25519.newKeyPairFromSeed(seed);
    if (!s.configured || base64Encode((await account.extractPublicKey()).bytes) != s.publicKey) return false;
    await _keep(account, s.keyId);
    return true;
  }

  // ---- Código de seguridad ----

  /// 60 cifras en 12 grupos de 5, iguales en los teléfonos de todo el chat mientras nadie cambie de clave.
  Future<String> securityCode(List<String> publicKeys) async {
    final sorted = [...publicKeys]..sort();
    final hash = await Sha256().hash(utf8.encode('trevix-safety:${sorted.join(',')}'));
    final more = await Sha256().hash([...hash.bytes, ...utf8.encode('2')]);
    final bytes = [...hash.bytes, ...more.bytes];
    final groups = <String>[];
    for (var i = 0; i < 12; i++) {
      final n = (bytes[i * 3] << 16) | (bytes[i * 3 + 1] << 8) | bytes[i * 3 + 2];
      groups.add((n % 100000).toString().padLeft(5, '0'));
    }
    return groups.join(' ');
  }

  // ---- Claves del chat ----

  Future<ChatKeys> chatKeys(int conversationId, {bool refresh = false}) async {
    final cached = _chatKeys[conversationId];
    if (cached != null && !refresh) return cached;
    final keys = ChatKeys((await api.get('conversations/$conversationId/keys')).map);
    _chatKeys[conversationId] = keys;
    final mine = _identity;
    if (mine != null) {
      final epochs = _epochKeys.putIfAbsent(conversationId, () => {});
      for (final w in keys.wraps) {
        final epoch = (w['epoch'] as num).toInt();
        if (epochs.containsKey(epoch) || (w['key_id'] as num?)?.toInt() != _keyId) continue;
        final key = await _unwrap(conversationId, epoch, '${w['wrapped']}', '${w['wrapper_public']}', mine);
        if (key != null) {
          epochs[epoch] = key;
          unawaited(_keepEpoch(conversationId, epoch, key));
        }
      }
    }
    return keys;
  }

  /// Si los mensajes nuevos de este chat se deben cifrar: siempre si el chat ya está cifrado; si no, cuando todos
  /// los participantes (y este teléfono) tienen clave. Lanza [E2eeLocked] si el chat está cifrado y falta el PIN.
  Future<bool> shouldEncrypt(int conversationId, {required bool chatEncrypted}) async {
    if (!ready) {
      if (chatEncrypted) throw const E2eeLocked();
      return false;
    }
    if (chatEncrypted) return true;
    try {
      return (await chatKeys(conversationId, refresh: true)).everyoneHasKey;
    } on ApiException {
      return false;
    }
  }

  List<int> _info(int conversationId, int epoch, int recipientId) =>
      utf8.encode('trevix-wrap:$conversationId:$epoch:$recipientId');

  Future<SecretKey> _wrapKey(List<int> s1, List<int> s2, List<int> info) =>
      Hkdf(hmac: Hmac.sha256(), outputLength: 32)
          .deriveKey(secretKey: SecretKey([...s1, ...s2]), nonce: List<int>.filled(32, 0), info: info);

  Future<List<int>> _ecdh(SimpleKeyPair pair, List<int> remote) async =>
      (await _x25519.sharedSecretKey(keyPair: pair, remotePublicKey: SimplePublicKey(remote, type: KeyPairType.x25519)))
          .extractBytes();

  Future<String> _wrap(int conversationId, int epoch, int recipientId, String recipientPublic, SecretKey chatKey) async {
    final remote = base64Decode(recipientPublic);
    final eph = await _x25519.newKeyPair();
    final ephPub = (await eph.extractPublicKey()).bytes;
    final info = _info(conversationId, epoch, recipientId);
    final k = await _wrapKey(await _ecdh(eph, remote), await _ecdh(_identity!, remote), info);
    final box = await _aes.encrypt(await chatKey.extractBytes(), secretKey: k, nonce: _bytes(12), aad: info);
    return base64Encode([...ephPub, ...box.concatenation()]);
  }

  Future<SecretKey?> _unwrap(int conversationId, int epoch, String wrapped, String wrapperPublic, SimpleKeyPair mine) async {
    try {
      final raw = base64Decode(wrapped);
      if (raw.length < 32 + 12 + 16) return null;
      final info = _info(conversationId, epoch, _uid!);
      final k = await _wrapKey(await _ecdh(mine, raw.sublist(0, 32)), await _ecdh(mine, base64Decode(wrapperPublic)), info);
      final box = SecretBox.fromConcatenation(raw.sublist(32), nonceLength: 12, macLength: 16);
      return SecretKey(await _aes.decrypt(box, secretKey: k, aad: info));
    } catch (_) {
      return null;
    }
  }

  /// Época vigente y su clave para escribir. Si no hay o ya no cubre a los participantes, crea una nueva y la
  /// reparte (reintenta si otra persona se adelantó).
  Future<(int, SecretKey)> sendingKey(int conversationId) async {
    if (!ready) throw const E2eeLocked();
    for (var attempt = 0; attempt < 3; attempt++) {
      final keys = await chatKeys(conversationId, refresh: true);
      final current = _epochKeys[conversationId]?[keys.epoch];
      if (keys.epoch > 0 && !keys.stale && current != null) return (keys.epoch, current);
      final epoch = keys.epoch + 1;
      final chatKey = SecretKey(_bytes(32));
      final wraps = <Map<String, dynamic>>[];
      for (final m in keys.members) {
        if (m.publicKey == null || m.keyId == null) continue;
        wraps.add({'user_id': m.userId, 'key_id': m.keyId, 'wrapped': await _wrap(conversationId, epoch, m.userId, m.publicKey!, chatKey)});
      }
      try {
        await api.post('conversations/$conversationId/keys', {'epoch': epoch, 'keys': wraps});
        _epochKeys.putIfAbsent(conversationId, () => {})[epoch] = chatKey;
        _chatKeys.remove(conversationId);
        return (epoch, chatKey);
      } on ApiException catch (e) {
        if (e.status != 409 || attempt == 2) rethrow;
      }
    }
    throw ApiException(409, 'epoch', tr('Las claves del chat cambiaron. Vuelve a intentarlo.'));
  }

  /// Llamar cuando el servidor responde 409 en «e2ee_epoch»: la próxima vez se vuelven a pedir las claves.
  void invalidate(int conversationId) => _chatKeys.remove(conversationId);

  /// Si este teléfono todavía abre la época, deja la clave en el servidor para que la web y las demás sesiones lean esos mensajes.
  Future<void> _keepEpoch(int conversationId, int epoch, SecretKey key) async {
    final tag = '$conversationId:$epoch';
    if (!_keptEpochs.add(tag)) return;
    try {
      await api.post('conversations/$conversationId/keys/keep', {
        'epoch': epoch,
        'key': base64Encode(await key.extractBytes()),
      });
    } catch (_) {
      _keptEpochs.remove(tag);
    }
  }

  // ---- Mensajes ----

  List<int> _aad(int conversationId, int epoch, int senderId) => utf8.encode('msg:$conversationId:$epoch:$senderId');

  Future<String> seal(int conversationId, int epoch, SecretKey key, int senderId, Map<String, dynamic> payload) async {
    final box = await _aes.encrypt(utf8.encode(jsonEncode({'v': 1, ...payload})),
        secretKey: key, nonce: _bytes(12), aad: _aad(conversationId, epoch, senderId));
    return base64Encode(box.concatenation());
  }

  /// Ya descifrado (sin esperar). null si no está en memoria o no se pudo descifrar.
  /// Texto cifrado del que salió cada contenido: un mensaje editado no reutiliza la versión anterior.
  final Map<int, String> _plainOf = {};

  E2eePayload? cached(int messageId, [String? ciphertext]) {
    final known = _plainOf[messageId];
    if (ciphertext != null && known != null && known != ciphertext) return null;
    return _plain[messageId];
  }

  bool isKnown(int messageId) => _plain.containsKey(messageId);

  /// Mensaje ya descifrado guardado en el teléfono (el chat abre sin volver a descifrar ni pedir claves).
  void remember(int messageId, Map<String, dynamic> raw, [String? ciphertext]) {
    if (messageId <= 0) return;
    final stale = ciphertext != null && _plainOf[messageId] != null && _plainOf[messageId] != ciphertext;
    if (_plain[messageId] == null || stale) _plain[messageId] = E2eePayload(raw);
    if (ciphertext != null) _plainOf[messageId] = ciphertext;
  }

  void forgetMessage(int messageId) {
    _plain.remove(messageId);
    _plainOf.remove(messageId);
  }

  /// Descifra un mensaje; null si falta la clave de su época (otra clave de la cuenta o no estaba en el chat).
  Future<E2eePayload?> open(int conversationId, int messageId, int epoch, int senderId, String ciphertext) async {
    final hit = cached(messageId, ciphertext);
    if (hit != null) {
      _plainOf[messageId] = ciphertext;
      return hit;
    }
    final payload = await openText(conversationId, epoch, senderId, ciphertext);
    if (messageId > 0) {
      _plain[messageId] = payload;
      _plainOf[messageId] = ciphertext;
    }
    return payload;
  }

  Future<E2eePayload?> openText(int conversationId, int epoch, int senderId, String ciphertext) async {
    if (!ready) return null;
    var key = _epochKeys[conversationId]?[epoch];
    if (key == null) {
      try {
        await chatKeys(conversationId, refresh: true);
      } catch (_) {
        return null;
      }
      key = _epochKeys[conversationId]?[epoch];
      if (key == null) return null;
    }
    try {
      final box = SecretBox.fromConcatenation(base64Decode(ciphertext), nonceLength: 12, macLength: 16);
      final clear = await _aes.decrypt(box, secretKey: key, aad: _aad(conversationId, epoch, senderId));
      final json = jsonDecode(utf8.decode(clear));
      return json is Map ? E2eePayload(Map<String, dynamic>.from(json)) : null;
    } catch (_) {
      return null;
    }
  }

  // ---- Archivos ----

  /// Cifra un archivo con una clave propia (nonce ‖ cifrado ‖ etiqueta) en un temporal.
  /// Se ejecuta en un Isolate secundario para no bloquear el hilo de UI (evita ANR en DartAesGcm._ghash).
  Future<SealedFile> sealFile(String path) async {
    final dir = await getTemporaryDirectory();
    final outPath = '${dir.path}/e2ee_${DateTime.now().microsecondsSinceEpoch}.bin';
    final key = _bytes(32);
    final nonce = _bytes(12);
    if (await File(path).length() >= e2eeChunkedFrom) {
      final total = await Isolate.run(() => _sealChunked(path, outPath, key, nonce));
      return SealedFile(outPath, base64Encode(key), total, chunked: true);
    }
    final length = await Isolate.run(() async {
      final clear = await File(path).readAsBytes();
      final aes = AesGcm.with256bits();
      final box = await aes.encrypt(clear, secretKey: SecretKey(key), nonce: nonce);
      await File(outPath).writeAsBytes(box.concatenation(), flush: true);
      return clear.length;
    });
    return SealedFile(outPath, base64Encode(key), length);
  }

  /// Descifra un archivo cifrado por partes de disco a disco, sin cargarlo entero en memoria.
  Future<void> openFileChunked(String inPath, String outPath, String key) {
    final keyBytes = base64Decode(key);
    return Isolate.run(() => _openChunked(inPath, outPath, keyBytes));
  }

  /// Descifra un archivo en un Isolate secundario para no bloquear el hilo de UI (evita ANR en DartAesGcm._ghash).
  Future<Uint8List> openFile(Uint8List data, String key) {
    final keyBytes = base64Decode(key);
    return Isolate.run(() async {
      final aes = AesGcm.with256bits();
      final box = SecretBox.fromConcatenation(data, nonceLength: 12, macLength: 16);
      return Uint8List.fromList(await aes.decrypt(box, secretKey: SecretKey(keyBytes)));
    });
  }
}

final e2ee = E2ee.instance;
