import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'config.dart';
import 'i18n.dart';
import 'network.dart';

/// Error de la API con el mensaje en el idioma de la app listo para mostrar y los errores de cada campo.
class ApiException implements Exception {
  ApiException(this.status, this.code, this.message, [this.fields = const {}, this.retryAfter]);

  final int status;
  final String code;
  final String message;
  final Map<String, String> fields;
  final int? retryAfter;

  String? field(String key) => fields[key];

  @override
  String toString() => message;
}

String errorText(Object error) =>
    error is ApiException ? error.message : tr('Ocurrió un error inesperado. Inténtalo de nuevo.');

class ApiResponse {
  ApiResponse(this.data, this.meta);

  final dynamic data;
  final Map<String, dynamic> meta;

  Map<String, dynamic> get map => data is Map ? Map<String, dynamic>.from(data as Map) : <String, dynamic>{};

  List<Map<String, dynamic>> get list => data is List
      ? (data as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : <Map<String, dynamic>>[];

  Map<String, dynamic>? get next => meta['next'] is Map ? Map<String, dynamic>.from(meta['next'] as Map) : null;
}

/// Archivo para un envío multipart.
class Upload {
  const Upload(
    this.field,
    this.path, {
    this.filename,
    this.bytes,
    this.contentType,
  });

  final String field;
  final String path;
  final String? filename;
  /// Cuando la ruta del sistema no sirve (p. ej. galería en iOS), se envían estos bytes.
  final Uint8List? bytes;
  final String? contentType;
}

/// Multipart que avisa cuánto se envió (0 a 1) mientras sube.
class _ProgressMultipart extends http.MultipartRequest {
  _ProgressMultipart(super.method, super.url, this.onProgress);

  final void Function(double) onProgress;

  @override
  http.ByteStream finalize() {
    final total = contentLength;
    var sent = 0;
    return http.ByteStream(super.finalize().transform(StreamTransformer.fromHandlers(handleData: (data, sink) {
      sent += data.length;
      if (total > 0) onProgress((sent / total).clamp(0.0, 1.0));
      sink.add(data);
    })));
  }
}

/// Cliente de la API v1 (token Bearer, JSON y multipart).
class Api {
  Api._();

  static final Api instance = Api._();

  http.Client _client = http.Client();

  http.Client replaceClientForTesting(http.Client client) {
    final previous = _client;
    _client = client;
    _gets.clear();
    return previous;
  }

  /// GET idénticos en curso: se comparten en lugar de repetirse.
  final Map<String, Future<ApiResponse>> _gets = {};
  String? token;

  /// Desbloqueo vigente de los chats privados (ver PrivateChats).
  String? privateToken;

  /// Consultas en segundo plano (avisos con la app cerrada): no cuentan como «en línea».
  bool background = false;

  /// Se llama cuando el servidor rechaza el token (sesión cerrada o vencida).
  void Function()? onUnauthorized;

  Uri _uri(String path, Map<String, dynamic>? query) {
    final base = Uri.parse(AppConfig.apiBase + path);
    if (query == null || query.isEmpty) return base;
    final params = Map<String, String>.from(base.queryParameters);
    query.forEach((key, value) {
      if (value != null && '$value' != '') params[key] = '$value';
    });
    return base.replace(queryParameters: params);
  }

  Future<ApiResponse> request(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? body,
    Map<String, String>? fields,
    List<Upload> files = const [],
    String? asToken,
    bool background = false,
    void Function(double)? onProgress,
  }) async {
    final uri = _uri(path, query);
    if (method != 'GET') _gets.clear();
    final http.BaseRequest req;
    final multipart = files.isNotEmpty || fields != null;
    if (multipart) {
      final m = onProgress != null ? _ProgressMultipart(method, uri, onProgress) : http.MultipartRequest(method, uri);
      if (fields != null) m.fields.addAll(fields);
      for (final f in files) {
        if (f.bytes != null) {
          m.files.add(http.MultipartFile.fromBytes(
            f.field,
            f.bytes!,
            filename: f.filename ?? 'upload.bin',
          ));
        } else {
          m.files.add(await http.MultipartFile.fromPath(f.field, f.path, filename: f.filename));
        }
      }
      req = m;
    } else {
      final r = http.Request(method, uri);
      if (body != null) {
        r.headers['Content-Type'] = 'application/json';
        r.body = jsonEncode(body);
      }
      req = r;
    }
    req.headers['Accept'] = 'application/json';
    req.headers['Accept-Language'] = Lang.instance.code;
    final t = asToken ?? token;
    if (t != null) req.headers['Authorization'] = 'Bearer $t';
    if (background || (asToken != null && asToken != token)) {
      req.headers['X-Trevix-Background'] = '1';
    }
    final unlock = privateToken;
    if (unlock != null && asToken == null) req.headers['X-Private-Chats'] = unlock;

    final http.Response res;
    try {
      final streamed = await _client.send(req).timeout(Duration(seconds: multipart ? 3 * 3600 : 30));
      res = await http.Response.fromStream(streamed).timeout(const Duration(seconds: 45));
    } on TimeoutException {
      throw ApiException(0, 'timeout', tr('La conexión tardó demasiado. Inténtalo de nuevo.'));
    } on SocketException {
      throw ApiException(0, 'offline', tr('Sin conexión a internet. Revisa tu red e inténtalo de nuevo.'));
    } on http.ClientException {
      throw ApiException(0, 'offline', tr('No pudimos conectar con TREVIX. Inténtalo de nuevo.'));
    }

    dynamic json;
    try {
      json = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      json = null;
    }
    if (method != 'GET') _gets.clear();
    if (json is Map && json['ok'] == true) {
      final meta = json['meta'] is Map ? Map<String, dynamic>.from(json['meta'] as Map) : <String, dynamic>{};
      return ApiResponse(json['data'], meta);
    }

    final err = json is Map && json['error'] is Map ? Map<String, dynamic>.from(json['error'] as Map) : <String, dynamic>{};
    final fieldErrors = <String, String>{};
    if (err['fields'] is Map) {
      (err['fields'] as Map).forEach((k, v) => fieldErrors['$k'] = '$v');
    }
    final code = '${err['code'] ?? 'server_error'}';
    // Solo cerrar sesión si el servidor dice que el token no vale. Un 401 de un servicio externo
    // mal reenviado (p. ej. Agora Media Gateway) no debe sacar al usuario al login.
    if (res.statusCode == 401 && t != null && asToken == null && t == token && _isSessionUnauthorized(code)) {
      onUnauthorized?.call();
    }
    throw ApiException(
      res.statusCode,
      code,
      '${err['message'] ?? tr('Ocurrió un error en el servidor ({status}).', {'status': res.statusCode})}',
      fieldErrors,
      int.tryParse(res.headers['retry-after'] ?? ''),
    );
  }

  Future<ApiResponse> get(String path, [Map<String, dynamic>? query]) {
    final key = '$token|$privateToken|${Lang.instance.code}|${_uri(path, query)}';
    final running = _gets[key];
    if (running != null) return running;
    late final Future<ApiResponse> job;
    job = _getWithRetry(path, query).whenComplete(() {
      if (identical(_gets[key], job)) _gets.remove(key);
    });
    _gets[key] = job;
    return job;
  }

  Future<ApiResponse> _getWithRetry(String path, Map<String, dynamic>? query) async {
    try {
      return await request('GET', path, query: query);
    } on ApiException catch (e) {
      if (e.status != 0 || e.code != 'offline' || !NetworkStatus.instance.online) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 600));
      return request('GET', path, query: query);
    }
  }

  Future<ApiResponse> post(String path, [Map<String, dynamic>? body]) => request('POST', path, body: body ?? {});

  Future<ApiResponse> patch(String path, Map<String, dynamic> body) => request('PATCH', path, body: body);

  Future<ApiResponse> put(String path, Map<String, dynamic> body) => request('PUT', path, body: body);

  Future<ApiResponse> delete(String path, [Map<String, dynamic>? body]) => request('DELETE', path, body: body);

  /// Descarga un archivo protegido de la API (cifrado o de visualización única) con el token de la sesión.
  Future<Uint8List> bytes(String url) async {
    final req = http.Request('GET', Uri.parse(url));
    req.headers['Accept-Language'] = Lang.instance.code;
    final t = token;
    if (t != null) req.headers['Authorization'] = 'Bearer $t';
    final http.Response res;
    try {
      res = await http.Response.fromStream(await _client.send(req).timeout(const Duration(seconds: 120)))
          .timeout(const Duration(seconds: 120));
    } on TimeoutException {
      throw ApiException(0, 'timeout', tr('La descarga tardó demasiado. Inténtalo de nuevo.'));
    } on SocketException {
      throw ApiException(0, 'offline', tr('Sin conexión a internet. Revisa tu red e inténtalo de nuevo.'));
    } on http.ClientException {
      throw ApiException(0, 'offline', tr('No pudimos conectar con TREVIX. Inténtalo de nuevo.'));
    }
    if (res.statusCode == 200) return res.bodyBytes;
    var message = tr('No se pudo abrir el archivo ({status}).', {'status': res.statusCode});
    var code = 'server_error';
    try {
      final json = jsonDecode(utf8.decode(res.bodyBytes));
      if (json is Map && json['error'] is Map) {
        message = '${json['error']['message'] ?? message}';
        code = '${json['error']['code'] ?? code}';
      }
    } catch (_) {}
    if (res.statusCode == 401 && t != null && _isSessionUnauthorized(code)) {
      onUnauthorized?.call();
    }
    throw ApiException(res.statusCode, code, message);
  }

  /// Descarga un archivo protegido directo a disco (archivos grandes que no caben en memoria).
  Future<void> download(String url, String path, {void Function(double)? onProgress}) async {
    final req = http.Request('GET', Uri.parse(url));
    req.headers['Accept-Language'] = Lang.instance.code;
    final t = token;
    if (t != null) req.headers['Authorization'] = 'Bearer $t';
    final http.StreamedResponse res;
    try {
      res = await _client.send(req).timeout(const Duration(seconds: 60));
    } on TimeoutException {
      throw ApiException(0, 'timeout', tr('La descarga tardó demasiado. Inténtalo de nuevo.'));
    } on SocketException {
      throw ApiException(0, 'offline', tr('Sin conexión a internet. Revisa tu red e inténtalo de nuevo.'));
    } on http.ClientException {
      throw ApiException(0, 'offline', tr('No pudimos conectar con TREVIX. Inténtalo de nuevo.'));
    }
    if (res.statusCode != 200) {
      await res.stream.drain<void>();
      throw ApiException(res.statusCode, 'server_error', tr('No se pudo abrir el archivo ({status}).', {'status': res.statusCode}));
    }
    final total = res.contentLength ?? 0;
    final sink = File(path).openWrite();
    var got = 0;
    try {
      await for (final chunk in res.stream.timeout(const Duration(seconds: 60))) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) onProgress?.call(got / total);
      }
      await sink.flush();
    } on TimeoutException {
      throw ApiException(0, 'timeout', tr('La descarga tardó demasiado. Inténtalo de nuevo.'));
    } finally {
      await sink.close();
    }
  }

  /// Códigos de error que sí significan «tu sesión de TREVIX ya no vale».
  static bool _isSessionUnauthorized(String code) {
    const sessionCodes = {
      'unauthenticated',
      'unauthorized',
      'expired',
      'token_expired',
      'invalid_token',
    };
    return sessionCodes.contains(code.toLowerCase());
  }

  /// Multipart: siempre POST (el servidor solo recibe archivos por POST).
  Future<ApiResponse> upload(String path, {Map<String, String> fields = const {}, List<Upload> files = const [], void Function(double)? onProgress}) =>
      request('POST', path, fields: Map<String, String>.from(fields), files: files, onProgress: onProgress);
}

final api = Api.instance;
