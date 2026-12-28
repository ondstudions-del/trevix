import 'dart:ui' show ImageFilter;

import 'package:camera/camera.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart' show ImageSource;

import '../../core/profile_image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/livekit_api.dart';
import '../../core/nav.dart';
import '../../trevix_stream/trevix_stream_config.dart';
import 'package:record/record.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/logo.dart';
import '../profile/edit_profile_screen.dart';
import 'live_glass.dart';
import 'live_obs_sheet.dart';
import 'obs_copy_field.dart';
import 'livekit_room_screen.dart';
import '../../widgets/emoji_text.dart';

const _liveCategories = ['Gaming', 'Música', 'Charla', 'Belleza', 'Deportes', 'Otro'];

/// Estudio Trevix Stream — cámara, voz en vivo u OBS.
class StreamStudioScreen extends StatefulWidget {
  const StreamStudioScreen({super.key});

  @override
  State<StreamStudioScreen> createState() => _StreamStudioScreenState();
}

@Deprecated('Usa StreamStudioScreen')
typedef LiveSetupScreen = StreamStudioScreen;

class _StreamStudioScreenState extends State<StreamStudioScreen> {
  final _title = EmojiEditingController();
  final _description = EmojiEditingController();
  final _hashtags = TextEditingController();
  String _category = _liveCategories.first;
  String _liveMode = 'camera';
  String? _coverUrl;
  bool _starting = false;
  CameraController? _camera;
  bool _cameraReady = false;
  bool _backCamera = false;
  bool _isAdultLive = false;
  LiveObsCredentials? _obsCreds;
  bool _obsLoading = false;
  String? _obsLoadError;

  @override
  void initState() {
    super.initState();
    final me = context.read<AppState>().me?.user;
    _coverUrl = me?.coverUrl ?? me?.avatarUrl;
    if (_title.text.isEmpty && me != null) {
      _title.text = me.displayName;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _alignLiveModeWithConfig();
      _syncCamera();
    });
  }

  TrevixStreamConfig? _streamConfig() => TrevixStreamConfig.of(context);

  bool get _streamReady {
    final s = _streamConfig();
    if (s != null && s.ready) return true;
    return LiveKitConfig.of(context)?.ready ?? false;
  }

  List<({String id, IconData icon, String label})> _enabledLiveModes() {
    const defs = [
      ('voice_chat', CupertinoIcons.mic_fill, null),
      ('camera', CupertinoIcons.videocam_fill, null),
      ('obs', CupertinoIcons.tv, null),
    ];
    final cfg = _streamConfig();
    final out = <({String id, IconData icon, String label})>[];
    for (final d in defs) {
      final id = d.$1;
      final icon = d.$2;
      final label = id == 'voice_chat'
          ? tr('Voz')
          : id == 'camera'
              ? tr('Cámara')
              : tr('OBS');
      if (cfg == null) {
        out.add((id: id, icon: icon, label: label));
        continue;
      }
      final ok = switch (id) {
        'camera' => cfg.camera,
        'voice_chat' => cfg.voiceChat,
        'obs' => cfg.obs,
        _ => false,
      };
      if (ok) out.add((id: id, icon: icon, label: label));
    }
    return out;
  }

  void _alignLiveModeWithConfig() {
    if (!mounted) return;
    final modes = _enabledLiveModes();
    if (modes.isEmpty) return;
    if (modes.any((m) => m.id == _liveMode)) return;
    setState(() => _liveMode = modes.first.id);
  }

  Future<bool> _ensureLivePermissions() async {
    final needMic = _liveMode == 'camera' || _liveMode == 'voice_chat';
    if (needMic) {
      final mic = AudioRecorder();
      if (!await mic.hasPermission()) {
        if (mounted) toast(context, tr('Activa el micrófono para el LIVE.'), error: true);
        return false;
      }
    }
    return true;
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _hashtags.dispose();
    _camera?.dispose();
    super.dispose();
  }

  /// Libera la cámara del plugin `camera` antes de que LiveKit use WebRTC.
  Future<void> _releaseCamera() async {
    final prev = _camera;
    _camera = null;
    if (mounted) setState(() => _cameraReady = false);
    if (prev != null) {
      try {
        await prev.dispose();
      } catch (_) {}
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }

  Future<void> _ensureObsCredentials() async {
    if (_obsLoading || (_obsCreds?.valid ?? false)) return;
    setState(() {
      _obsLoading = true;
      _obsLoadError = null;
    });
    // Cede un frame para pintar el spinner antes de la red (evita ANR percibido al pulsar Reintentar).
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    try {
      final creds = await liveKitPrepareObs().timeout(
        const Duration(seconds: 25),
        onTimeout: () => throw ApiException(0, 'timeout', tr('LiveKit tardó demasiado. Inténtalo de nuevo.')),
      );
      if (!mounted) return;
      setState(() {
        _obsCreds = creds;
        _obsLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _obsLoading = false;
        _obsLoadError = errorText(e);
      });
    }
  }

  Future<void> _syncCamera() async {
    if (_liveMode == 'obs') {
      await _releaseCamera();
      await _ensureObsCredentials();
      return;
    }
    if (_liveMode != 'camera') {
      await _releaseCamera();
      return;
    }
    try {
      final cams = await availableCameras();
      if (cams.isEmpty || !mounted) return;
      final pick = _backCamera
          ? cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cams.first)
          : cams.firstWhere((c) => c.lensDirection == CameraLensDirection.front, orElse: () => cams.first);
      final ctrl = CameraController(pick, ResolutionPreset.high, enableAudio: false);
      await ctrl.initialize();
      await _camera?.dispose();
      _camera = ctrl;
      if (mounted) setState(() => _cameraReady = true);
    } catch (_) {
      if (mounted) setState(() => _cameraReady = false);
    }
  }

  void _flipCamera() {
    setState(() => _backCamera = !_backCamera);
    _syncCamera();
  }

  Future<void> _pickCover() async {
    try {
      final file = await pickProfileImage(ImageSource.gallery, maxWidthCamera: 2400.0);
      if (file == null) return;
      final res = await api.upload('me/cover', files: [await profileImageUpload('cover', file)]);
      if (!mounted) return;
      final user = asMap(res.map['user']);
      final url = asStrOrNull(user['cover_url']) ?? asStrOrNull(user['avatar_url']);
      context.read<AppState>().setMe(user);
      setState(() => _coverUrl = url);
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  Future<void> _openDetails() async {
    await showLiveGlassSheet(
      context,
      title: tr('Ajustes del LIVE'),
      subtitle: tr('Describe tu transmisión y define la audiencia.'),
      footer: SoftButton(label: tr('Listo'), expand: true, height: 48, onPressed: () => Navigator.pop(context)),
      children: [
        _sheetField(_description, tr('Descripción'), hint: tr('Cuénta a tu audiencia de qué va'), maxLines: 3),
        const SizedBox(height: 14),
        _sheetField(_hashtags, tr('Hashtags'), hint: tr('gaming charla música'), prefix: '#'),
        const SizedBox(height: 18),
        Text(tr('Categoría'), style: Tx.body(13, weight: FontWeight.w600, color: Tx.muted)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in _liveCategories)
              PillChip(label: tr(c), selected: _category == c, onTap: () => setState(() => _category = c)),
          ],
        ),
        const SizedBox(height: 18),
        DecoratedBox(
          decoration: BoxDecoration(
            color: Tx.surface3,
            borderRadius: BorderRadius.circular(Tx.radiusMd),
            border: Border.all(color: Tx.border),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('Este live muestra contenido para adultos?'), style: Tx.body(14.5, weight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      Text(
                        tr('Antes de entrar se mostrará una advertencia +18. No se muestra a menores.'),
                        style: Tx.body(12, color: Tx.muted, height: 1.35),
                      ),
                    ],
                  ),
                ),
                CupertinoSwitch(
                  value: _isAdultLive,
                  activeTrackColor: Tx.purple500,
                  onChanged: (v) => setState(() => _isAdultLive = v),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _start() async {
    final me = context.read<AppState>().me;
    if (me == null || !me.user.isStreamer) return;
    if (!_streamReady) {
      toast(context, tr('Trevix Stream no está disponible todavía.'), error: true);
      return;
    }
    final modes = _enabledLiveModes();
    if (modes.isEmpty || !modes.any((m) => m.id == _liveMode)) {
      toast(context, tr('Este modo de LIVE no está disponible.'), error: true);
      return;
    }
    if (!await _ensureLivePermissions()) return;
    setState(() => _starting = true);
    try {
      if (_liveMode == 'camera') {
        await _releaseCamera();
      }
      final join = await liveKitStartLiveJoin(
        title: _title.text,
        description: _description.text,
        hashtags: _hashtags.text.replaceAll('#', '').trim(),
        category: _category,
        coverUrl: _coverUrl,
        liveMode: _liveMode,
        isAdult: _isAdultLive,
      );
      if (!mounted) return;
      if (_liveMode == 'obs' && join.hasObs) {
        await showLiveObsSheet(
          context,
          LiveObsCredentials(
            rtmpUrl: join.obsRtmpUrl!,
            streamKey: join.obsStreamKey!,
            overlayCommentsUrl: join.obsOverlayCommentsUrl,
            overlayGiftsUrl: join.obsOverlayGiftsUrl,
          ),
        );
      }
      if (!mounted) return;
      await push(
        context,
        LiveKitRoomScreen(
          join: join,
          title: join.session.title ?? (_title.text.trim().isNotEmpty ? _title.text.trim() : tr('En vivo')),
          video: _liveMode == 'camera',
          mode: LiveKitRoomMode.live,
          backCamera: _backCamera,
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _starting = false);
  }

  Widget _streamerGate() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          DecoratedBox(
            decoration: BoxDecoration(shape: BoxShape.circle, gradient: Tx.brandSoft),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Icon(CupertinoIcons.dot_radiowaves_left_right, size: 40, color: Tx.purple500),
            ),
          ),
          const SizedBox(height: 20),
          Center(child: GradientText(tr('Trevix Stream'), style: Tx.display(22))),
          const SizedBox(height: 10),
          Text(
            tr('Para iniciar un LIVE, activa la categoría de creador «Stream» en tu perfil.'),
            style: Tx.body(15, color: Tx.muted, height: 1.35),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 26),
          GradientButton(label: tr('Editar perfil'), onPressed: () => push(context, const EditProfileScreen())),
        ]),
      ),
    );
  }

  Widget _previewBackground(User? user) {
    if (_liveMode == 'camera' && _cameraReady && _camera != null) {
      return FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(width: _camera!.value.previewSize?.height ?? 1, height: _camera!.value.previewSize?.width ?? 1, child: CameraPreview(_camera!)),
      );
    }
    if (_coverUrl != null) {
      return NetImage(_coverUrl, fit: BoxFit.cover);
    }
    return ColoredBox(color: Tx.bg);
  }

  Widget _obsPreview(User? user) {
    return ColoredBox(
      color: Tx.bg,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 48, 20, 180),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: GradientText(tr('Trevix Stream · OBS'), style: Tx.display(20))),
            const SizedBox(height: 8),
            Text(
              tr('Copia el servidor y la clave en OBS. Usa «Mostrar» y el icono de copiar en la clave. Las URLs de overlay salen al iniciar el LIVE.'),
              textAlign: TextAlign.center,
              style: Tx.body(13.5, color: Tx.muted, height: 1.4),
            ),
            const SizedBox(height: 18),
            if (_obsLoading)
              const Center(child: Padding(padding: EdgeInsets.all(12), child: CupertinoActivityIndicator(color: Colors.white)))
            else if (_obsLoadError != null) ...[
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Tx.surface3,
                  borderRadius: BorderRadius.circular(Tx.radiusMd),
                  border: Border.all(color: Tx.alpha(Tx.danger, .35)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(_obsLoadError!, textAlign: TextAlign.center, style: Tx.body(13.5, color: Tx.danger, height: 1.4)),
                ),
              ),
              const SizedBox(height: 12),
              SoftButton(label: tr('Reintentar'), icon: CupertinoIcons.arrow_clockwise, expand: true, onPressed: () {
                setState(() {
                  _obsCreds = null;
                  _obsLoadError = null;
                });
                _ensureObsCredentials();
              }),
            ]
            else if (_obsCreds?.valid ?? false) ...[
              ObsCopyField(label: tr('Servidor'), value: _obsCreds!.rtmpUrl),
              const SizedBox(height: 10),
              ObsCopyField(label: tr('Clave de retransmisión'), value: _obsCreds!.streamKey, secret: true),
              const SizedBox(height: 10),
              Text(
                tr('Las URLs para OBS (comentarios y regalos por separado) aparecen al pulsar «Iniciar LIVE».'),
                style: Tx.body(12, color: Colors.white38, height: 1.3),
              ),
            ] else
              SoftButton(label: tr('Obtener servidor RTMP'), onPressed: _ensureObsCredentials),
          ],
        ),
      ),
    );
  }

  Widget _voiceChatPreview(User? user) {
    return ColoredBox(
      color: Tx.bg,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 168),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Tx.radiusXl),
                  gradient: Tx.brandSoft,
                  border: Border.all(color: Tx.borderStrong),
                  boxShadow: [BoxShadow(color: Tx.alpha(Tx.purple500, .12), blurRadius: 28, offset: const Offset(0, 12))],
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
                  child: Column(
                    children: [
                      if (user != null)
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox(width: 96, height: 96, child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, gradient: Tx.ring))),
                            Avatar(user: user, size: 62),
                            Positioned(
                              right: 4,
                              bottom: 4,
                              child: DecoratedBox(
                                decoration: BoxDecoration(color: Tx.bg, shape: BoxShape.circle, border: Border.all(color: Tx.borderStrong)),
                                child: const Padding(
                                  padding: EdgeInsets.all(7),
                                  child: Icon(CupertinoIcons.mic_fill, size: 16, color: Tx.purple500),
                                ),
                              ),
                            ),
                          ],
                        )
                      else
                        Icon(CupertinoIcons.mic_fill, size: 48, color: Tx.muted),
                      const SizedBox(height: 16),
                      Text(tr('Chat de voz en vivo'), style: Tx.display(18)),
                      const SizedBox(height: 8),
                      Text(
                        tr('Tú en el centro. Los oyentes pueden pedir hablar y los invitas desde la sala.'),
                        textAlign: TextAlign.center,
                        style: Tx.body(13.5, color: Tx.muted, height: 1.4),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var i = 0; i < 3; i++)
                            Padding(
                              padding: EdgeInsets.only(left: i > 0 ? 12 : 0),
                              child: DecoratedBox(
                                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Tx.border)),
                                child: const SizedBox(width: 44, height: 44),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(tr('Espacio para invitados a la mesa'), style: Tx.body(11.5, color: Tx.subtle)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = context.read<AppState>().me;
    final user = me?.user;
    final isStreamer = user?.isStreamer ?? false;

    final modes = _enabledLiveModes();
    final streamOk = _streamReady && modes.isNotEmpty;

    return Scaffold(
      backgroundColor: Tx.bg,
      body: !isStreamer
          ? SafeArea(child: _streamerGate())
          : !streamOk
              ? SafeArea(child: _streamUnavailable())
              : Stack(
              fit: StackFit.expand,
              children: [
                if (_liveMode == 'voice_chat')
                  _voiceChatPreview(user)
                else if (_liveMode == 'obs')
                  _obsPreview(user)
                else
                  _previewBackground(user),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.black.withAlpha(120), Colors.transparent, Colors.black.withAlpha(200)],
                      stops: const [0, 0.35, 1],
                    ),
                  ),
                ),
                SafeArea(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        child: Row(
                          children: [
                            LiveGlassIconButton(icon: CupertinoIcons.xmark, onPressed: () => Navigator.pop(context)),
                            const Spacer(),
                            if (_liveMode == 'camera')
                              LiveGlassIconButton(
                                icon: CupertinoIcons.camera_rotate,
                                onPressed: _flipCamera,
                                tooltip: tr('Cambiar cámara'),
                              ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      _bottomPanel(user),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _streamUnavailable() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(CupertinoIcons.dot_radiowaves_left_right, size: 40, color: Tx.muted),
          const SizedBox(height: 16),
          Text(tr('Trevix Stream no está disponible'), style: Tx.display(20), textAlign: TextAlign.center),
          const SizedBox(height: 10),
          Text(
            tr('El administrador debe activar LiveKit en el panel (URL + credenciales) y marcar «Transmisiones en vivo».'),
            style: Tx.body(14, color: Tx.muted, height: 1.35),
            textAlign: TextAlign.center,
          ),
        ]),
      ),
    );
  }

  Widget _bottomPanel(User? user) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(Tx.radiusXl)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Tx.surface1.withAlpha(238),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(Tx.radiusXl)),
            border: Border(top: BorderSide(color: Tx.borderStrong)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(color: Tx.subtle.withAlpha(90), borderRadius: BorderRadius.circular(4)),
                ),
                const SizedBox(height: 14),
                _modeSelector(),
                const SizedBox(height: 14),
                _titleRow(user),
                const SizedBox(height: 12),
                _toolRow(),
                const SizedBox(height: 14),
                LiveStartButton(label: tr('Iniciar LIVE'), loading: _starting, onPressed: _starting ? null : _start),
                SizedBox(height: MediaQuery.paddingOf(context).bottom),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _toolRow() {
    final tools = [
      (CupertinoIcons.settings, tr('Ajustes'), _openDetails),
      (CupertinoIcons.photo, tr('Portada'), _pickCover),
      (CupertinoIcons.square_arrow_up, tr('Compartir'), () => toast(context, tr('Activa el LIVE para compartir.'))),
    ];
    return Row(
      children: [
        for (var i = 0; i < tools.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          _ToolIcon(icon: tools[i].$1, label: tools[i].$2, onTap: tools[i].$3),
        ],
      ],
    );
  }

  Widget _titleRow(User? user) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Tx.surface3,
        borderRadius: BorderRadius.circular(Tx.radiusMd),
        border: Border.all(color: Tx.border),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
        child: Row(
          children: [
            if (user != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: NetImage(user.avatarUrl, width: 42, height: 42, fit: BoxFit.cover),
              )
            else
              const SizedBox(width: 42, height: 42),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _title,
                style: Tx.body(15.5, weight: FontWeight.w700),
                decoration: fieldDecoration(tr('Título del LIVE')).copyWith(
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
                maxLines: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeSelector() {
    final modes = _enabledLiveModes();
    if (modes.isEmpty) return const SizedBox.shrink();
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Tx.surface3.withAlpha(200),
        borderRadius: BorderRadius.circular(Tx.radiusLg),
        border: Border.all(color: Tx.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          children: [
            for (final m in modes)
              Expanded(
                child: _LiveModePill(
                  icon: m.icon,
                  label: m.label,
                  selected: _liveMode == m.id,
                  onTap: () {
                    if (_liveMode == m.id) return;
                    setState(() => _liveMode = m.id);
                    _syncCamera();
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _sheetField(TextEditingController ctrl, String label, {String? hint, int maxLines = 1, String? prefix}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: TextField(
        controller: ctrl,
        maxLines: maxLines,
        style: Tx.body(15),
        decoration: fieldDecoration(hint ?? label, label: label).copyWith(prefixText: prefix, prefixStyle: Tx.body(15, color: Tx.muted)),
      ),
    );
  }
}

class _LiveModePill extends StatelessWidget {
  const _LiveModePill({required this.icon, required this.label, required this.selected, required this.onTap});

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        gradient: selected ? Tx.brandSoft : null,
        color: selected ? null : Colors.transparent,
        borderRadius: BorderRadius.circular(Tx.radiusMd),
        border: selected ? Border.all(color: Tx.alpha(Tx.purple500, .45)) : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(Tx.radiusMd),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: selected ? Tx.purple500 : Tx.muted),
                const SizedBox(height: 4),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Tx.body(11.5, weight: selected ? FontWeight.w700 : FontWeight.w500, color: selected ? Tx.text : Tx.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ToolIcon extends StatelessWidget {
  const _ToolIcon({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: Tx.surface3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Tx.radiusMd), side: BorderSide(color: Tx.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            child: Column(
              children: [
                Icon(icon, color: Tx.text, size: 22),
                const SizedBox(height: 5),
                Text(label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: Tx.body(10.5, color: Tx.muted)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}