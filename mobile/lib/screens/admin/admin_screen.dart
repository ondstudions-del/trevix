import 'package:flutter/cupertino.dart';
import '../../widgets/tx_refresh.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/audio.dart';
import '../../core/catalog.dart';
import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/paged.dart';
import '../../core/routes.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/paged_view.dart';
import '../../widgets/song_chip.dart';
import 'admin_song_staff_sheet.dart';
import 'report_detail_screen.dart';

const reportTypes = {
  'post': 'Publicación',
  'comment': 'Comentario',
  'user': 'Cuenta',
  'community': 'Comunidad',
  'message': 'Mensaje',
  'story': 'Historia',
};

IconData reportTypeIcon(String type) => switch (type) {
      'post' => CupertinoIcons.square_grid_2x2,
      'comment' => CupertinoIcons.chat_bubble,
      'user' => CupertinoIcons.person,
      'community' => CupertinoIcons.person_3,
      'message' => CupertinoIcons.envelope,
      'story' => CupertinoIcons.circle_grid_hex,
      _ => CupertinoIcons.flag,
    };

/// Panel de moderación para el equipo (resumen, reportes y revisión de música).
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key, this.initialTab = 'summary', this.initialMusicStatus = 'untitled'});

  final String initialTab;
  /// Pestaña «Música»: `untitled`, `pending`, `published`, etc.
  final String initialMusicStatus;

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  late String _tab;
  late String _musicStatus;

  @override
  void initState() {
    super.initState();
    const allowed = {'summary', 'reports', 'music', 'oauth', 'verification'};
    _tab = allowed.contains(widget.initialTab) ? widget.initialTab : 'summary';
    const musicTabs = {'untitled', 'pending', 'published', 'rejected', 'withdrawn', 'removed'};
    _musicStatus = musicTabs.contains(widget.initialMusicStatus) ? widget.initialMusicStatus : 'untitled';
  }

  @override
  void dispose() {
    if (songPlayer.currentKey?.startsWith('review:') ?? false) songPlayer.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.read<AppState>().me?.isAdmin ?? false;
    final tabs = ['summary', 'reports', 'music', 'oauth', if (admin) 'verification'];
    return Scaffold(
      appBar: GlassBar(
        title: tr('Moderación'),
        actions: [
          IconButton(
            tooltip: tr('Panel web'),
            onPressed: () => openInApp(context, AppConfig.web('admin/')),
            icon: Icon(CupertinoIcons.globe, color: Tx.text),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(50),
          child: SizedBox(
            height: 50,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
              children: [
                PillChip(label: tr('Resumen'), icon: CupertinoIcons.chart_bar_alt_fill, selected: _tab == 'summary', onTap: () => setState(() => _tab = 'summary')),
                const SizedBox(width: 8),
                PillChip(label: tr('Reportes'), icon: CupertinoIcons.flag_fill, selected: _tab == 'reports', onTap: () => setState(() => _tab = 'reports')),
                const SizedBox(width: 8),
                PillChip(label: tr('Música'), icon: CupertinoIcons.music_note_2, selected: _tab == 'music', onTap: () => setState(() => _tab = 'music')),
                const SizedBox(width: 8),
                PillChip(label: tr('Apps'), icon: CupertinoIcons.app_badge_fill, selected: _tab == 'oauth', onTap: () => setState(() => _tab = 'oauth')),
                if (admin) ...[
                  const SizedBox(width: 8),
                  PillChip(
                    label: tr('Verificado'),
                    icon: CupertinoIcons.checkmark_seal_fill,
                    selected: _tab == 'verification',
                    onTap: () => setState(() => _tab = 'verification'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      body: IndexedStack(
        index: tabs.indexOf(_tab).clamp(0, tabs.length - 1),
        children: [
          _Summary(onOpen: (tab, {String? musicStatus}) => setState(() {
                _tab = tab;
                if (musicStatus != null) _musicStatus = musicStatus;
              })),
          const _Reports(),
          _MusicReview(key: ValueKey('music-$_musicStatus'), initialStatus: _musicStatus),
          const _OauthAppsReview(),
          if (admin) const _VerificationReview(),
        ],
      ),
    );
  }
}

class _Summary extends StatefulWidget {
  const _Summary({required this.onOpen});

  final void Function(String tab, {String? musicStatus}) onOpen;

  @override
  State<_Summary> createState() => _SummaryState();
}

class _SummaryState extends State<_Summary> {
  Json? _data;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('admin/dashboard');
      if (mounted) {
        setState(() {
          _data = res.map;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null) return _error != null ? ErrorState(error: _error!, onRetry: _load) : const Loading();
    final stats = asMap(data['stats']);
    final reports = asList(data['reports'], (j) => j);
    final audit = data['audit'] is List ? asList(data['audit'], (j) => j) : null;
    final cards = [
      ('Cuentas', 'users', CupertinoIcons.person_2_fill, Tx.accentSoft),
      ('Activas (7 días)', 'active_users', CupertinoIcons.bolt_fill, Tx.success),
      ('Publicaciones', 'posts', CupertinoIcons.square_grid_2x2_fill, Tx.blue400),
      ('Comunidades', 'communities', CupertinoIcons.person_3_fill, Tx.cyan),
      ('Reportes abiertos', 'open_reports', CupertinoIcons.flag_fill, Tx.danger),
      ('Reportes hoy', 'reports_today', CupertinoIcons.clock_fill, Tx.warning),
      ('Canciones en revisión', 'pending_songs', CupertinoIcons.music_note_2, Tx.pink),
      ('Sin título en biblioteca', 'untitled_songs', CupertinoIcons.waveform_circle, Tx.warning),
      ('Canciones publicadas', 'published_songs', CupertinoIcons.music_albums_fill, Tx.accent),
      ('Cuentas suspendidas', 'suspended_users', CupertinoIcons.person_crop_circle_badge_xmark, Tx.muted),
      ('Publicaciones ocultas', 'hidden_posts', CupertinoIcons.eye_slash_fill, Tx.muted),
      if (data['pending_verifications'] != null) ('Verificados por revisar', 'pending_verifications', CupertinoIcons.checkmark_seal_fill, Tx.blue400),
    ];
    final values = {...stats, 'pending_verifications': data['pending_verifications']};
    return TxRefresh(
      onRefresh: _load,
      color: Tx.accentSoft,
      child: ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 60), children: [
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.65,
          children: [
            for (final c in cards)
              GestureDetector(
                onTap: c.$2 == 'open_reports' || c.$2 == 'reports_today'
                    ? () => widget.onOpen('reports')
                    : c.$2 == 'pending_songs'
                        ? () => widget.onOpen('music', musicStatus: 'pending')
                        : c.$2 == 'untitled_songs'
                            ? () => widget.onOpen('music', musicStatus: 'untitled')
                            : c.$2 == 'pending_verifications'
                            ? () => widget.onOpen('verification')
                            : null,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: Tx.surface1, borderRadius: BorderRadius.circular(18), border: Border.all(color: Tx.border)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Icon(c.$3, color: c.$4, size: 20),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(compact(asInt(values[c.$2])), style: Tx.display(22)),
                      Text(tr(c.$1), maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12, color: Tx.muted)),
                    ]),
                  ]),
                ),
              ),
          ],
        ),
        SectionTitle(tr('Últimos reportes'), padding: const EdgeInsets.fromLTRB(4, 24, 4, 10),
            trailing: TextButton(onPressed: () => widget.onOpen('reports'), child: Text(tr('Ver todos'), style: Tx.body(13.5, color: Tx.accent)))),
        if (reports.isEmpty)
          Panel(child: Text(tr('No hay reportes abiertos. ¡Todo en orden!'), style: Tx.body(14, color: Tx.muted)))
        else
          for (final r in reports) ReportTargetTile(target: r, onChanged: _load),
        if (audit != null) ...[
          SectionTitle(tr('Auditoría reciente'), padding: const EdgeInsets.fromLTRB(4, 24, 4, 10)),
          Container(
            decoration: BoxDecoration(color: Tx.surface1, borderRadius: BorderRadius.circular(18), border: Border.all(color: Tx.border)),
            child: Column(children: [
              for (final a in audit)
                ListTile(
                  dense: true,
                  leading: Icon(CupertinoIcons.doc_text_search, color: Tx.subtle, size: 20),
                  title: Text(asStr(a['label'], asStr(a['action'])), maxLines: 2, overflow: TextOverflow.ellipsis, style: Tx.body(13.5)),
                  subtitle: Text(
                    [if (asStrOrNull(a['admin_username']) != null) '@${a['admin_username']}', timeAgo(asDate(a['created_at']))].join(' · '),
                    style: Tx.body(12, color: Tx.subtle),
                  ),
                ),
            ]),
          ),
        ],
      ]),
    );
  }
}

/// Fila de un objetivo reportado (agrupa todos sus reportes).
class ReportTargetTile extends StatelessWidget {
  const ReportTargetTile({super.key, required this.target, required this.onChanged});

  final Json target;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final type = asStr(target['type']);
    final id = asInt(target['id']);
    final preview = asMapOrNull(target['preview']);
    final rawReasons = target['reasons'];
    final reasons = (rawReasons is List ? rawReasons : const []).map((e) => reportReasons['$e'] != null ? tr(reportReasons['$e']!) : '$e').toList();
    final media = preview == null ? null : asStrOrNull(preview['media']);
    final count = asInt(target['reports_count']);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Tx.surface1,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: asBool(target['reviewing']) ? Tx.alpha(Tx.warning, .5) : Tx.border),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () async {
            await push(context, ReportDetailScreen(type: type, id: id));
            onChanged();
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: Tx.alpha(Tx.danger, .14), borderRadius: BorderRadius.circular(12)),
                child: Icon(reportTypeIcon(type), color: Tx.danger, size: 19),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(reportTypes[type] != null ? tr(reportTypes[type]!) : type, style: Tx.body(12, weight: FontWeight.w700, color: Tx.danger)),
                    const SizedBox(width: 6),
                    Text('· ${count == 1 ? tr('1 reporte') : tr('{n} reportes', {'n': compact(count)})}', style: Tx.body(12, color: Tx.muted)),
                    if (asBool(target['reviewing'])) ...[
                      const SizedBox(width: 6),
                      Text('· ${tr('En revisión')}', style: Tx.body(12, weight: FontWeight.w600, color: Tx.warning)),
                    ],
                  ]),
                  const SizedBox(height: 3),
                  Text(preview == null ? tr('Ya no existe') : asStr(preview['title']), maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(14.5, weight: FontWeight.w600)),
                  if (preview != null && asStr(preview['excerpt']).trim().isNotEmpty)
                    Text(asStr(preview['excerpt']).trim(), maxLines: 2, overflow: TextOverflow.ellipsis, style: Tx.body(13, color: Tx.muted)),
                  const SizedBox(height: 4),
                  Text('${reasons.join(', ')} · ${timeAgo(asDate(target['last_reported_at']))}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12, color: Tx.subtle)),
                ]),
              ),
              if (media != null && media.startsWith('http')) ...[
                const SizedBox(width: 10),
                NetImage(media, width: 52, height: 52, radius: 10),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

class _Reports extends StatefulWidget {
  const _Reports();

  @override
  State<_Reports> createState() => _ReportsState();
}

class _ReportsState extends State<_Reports> {
  String _status = 'open';
  String? _type;
  Map<String, int> _openByType = {};
  late Paged<Json> _list = _make();

  Paged<Json> _make() => Paged<Json>('admin/reports', (j) => j, query: {'status': _status, if (_type != null) 'type': _type}, onMeta: (meta) {
        final counts = asMap(meta['open_by_type']).map((k, v) => MapEntry(k, asInt(v)));
        Future.microtask(() {
          if (mounted) setState(() => _openByType = counts);
        });
      });

  void _reload() {
    final old = _list;
    setState(() => _list = _make());
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PagedView<Json>(
      paged: _list,
      header: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: CupertinoSlidingSegmentedControl<String>(
              groupValue: _status,
              backgroundColor: Tx.surface3,
              thumbColor: Tx.purple700,
              children: {
                for (final e in const {'open': 'Abiertos', 'resolved': 'Resueltos', 'dismissed': 'Descartados'}.entries)
                  e.key: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(tr(e.value), style: Tx.body(13, weight: FontWeight.w600))),
              },
              onValueChanged: (v) {
                if (v == null || v == _status) return;
                _status = v;
                _reload();
              },
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: PillChip(label: tr('Todo'), selected: _type == null, onTap: () {
                    _type = null;
                    _reload();
                  }),
                ),
                for (final e in reportTypes.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: PillChip(
                      label: (_openByType[e.key] ?? 0) > 0 ? '${tr(e.value)} (${_openByType[e.key]})' : tr(e.value),
                      selected: _type == e.key,
                      onTap: () {
                        _type = e.key;
                        _reload();
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 8)),
      ],
      empty: EmptyState(
        icon: CupertinoIcons.checkmark_shield,
        title: _status == 'open' ? tr('Sin reportes abiertos') : tr('Nada por aquí'),
        message: _status == 'open' ? tr('Cuando alguien reporte contenido aparecerá aquí.') : null,
      ),
      itemBuilder: (context, t, _) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: ReportTargetTile(target: t, onChanged: () => _list.refresh()),
      ),
    );
  }
}

class _MusicReview extends StatefulWidget {
  const _MusicReview({super.key, this.initialStatus = 'untitled'});

  final String initialStatus;

  @override
  State<_MusicReview> createState() => _MusicReviewState();
}

class _MusicReviewState extends State<_MusicReview> {
  late String _status;
  Map<String, int> _counts = {};
  final Set<int> _busy = {};
  late Paged<Json> _list;

  static const _statuses = {
    'untitled': 'Sonidos sin título',
    'pending': 'En revisión',
    'published': 'Publicadas',
    'rejected': 'Rechazadas',
    'withdrawn': 'Retiradas',
    'removed': 'Por moderación',
  };

  @override
  void initState() {
    super.initState();
    const allowed = {'untitled', 'pending', 'published', 'rejected', 'withdrawn', 'removed'};
    _status = allowed.contains(widget.initialStatus) ? widget.initialStatus : 'untitled';
    _list = _make();
  }

  Paged<Json> _make() => Paged<Json>('admin/music', (j) => j, query: {'status': _status}, onMeta: (meta) {
        final counts = asMap(meta['counts']).map((k, v) => MapEntry(k, asInt(v)));
        Future.microtask(() {
          if (mounted) setState(() => _counts = counts);
        });
      });

  void _switch(String status) {
    if (status == _status) return;
    final old = _list;
    setState(() {
      _status = status;
      _list = _make();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  Future<void> _act(Json s, String action) async {
    final id = asInt(s['id']);
    final title = asStr(s['title']);
    final body = <String, dynamic>{};
    if (action == 'reject') {
      final reason = await prompt(
        context,
        tr('Rechazar «{title}»', {'title': title}),
        hint: tr('Motivo (lo verá el artista)'),
        action: tr('Rechazar'),
        maxLength: 255,
      );
      if (reason == null) return;
      body['reason'] = reason;
    } else if (action == 'remove') {
      final source = asStr(s['source']);
      final needsReason = source == 'trevix';
      if (needsReason) {
        final reason = await prompt(
          context,
          tr('Retirar «{title}» de la biblioteca', {'title': title}),
          message: tr('Seguirá sonando en reels donde ya se usa. El artista verá el motivo.'),
          hint: tr('Motivo (mín. 5 caracteres, lo verá el artista)'),
          action: tr('Retirar'),
          maxLength: 255,
          multiline: true,
        );
        if (reason == null || reason.trim().length < 5) {
          if (reason != null && mounted) {
            toast(context, tr('Escribe el motivo (al menos 5 caracteres).'), error: true);
          }
          return;
        }
        body['reason'] = reason.trim();
      } else {
        final ok = await showCupertinoDialog<bool>(
          context: context,
          builder: (ctx) => CupertinoAlertDialog(
            title: Text(tr('Quitar de la biblioteca')),
            content: Text(
              tr('Es un sonido de reel: no avisamos al autor. Seguirá disponible en los videos donde ya se use.'),
              style: Tx.body(14),
            ),
            actions: [
              CupertinoDialogAction(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancelar'))),
              CupertinoDialogAction(isDestructiveAction: true, isDefaultAction: true, onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Retirar'))),
            ],
          ),
        );
        if (ok != true || !mounted) return;
      }
    } else {
      final note = await prompt(
        context,
        action == 'approve' ? tr('Aprobar «{title}»', {'title': title}) : tr('Restaurar «{title}»', {'title': title}),
        hint: tr('Nota para el artista (opcional)'),
        action: action == 'approve' ? tr('Aprobar') : tr('Restaurar'),
        maxLength: 255,
        required: false,
      );
      if (note == null) return;
      if (note.isNotEmpty) body['note'] = note;
    }
    if (!mounted) return;
    setState(() => _busy.add(id));
    try {
      final res = await api.post('admin/music/$id/$action', body);
      if (!mounted) return;
      toast(context, '${res.map['message'] ?? tr('Listo.')}');
      songPlayer.stop('review:$id');
      _list.remove((x) => asInt(x['id']) == id);
      setState(() {
        _counts[_status] = ((_counts[_status] ?? 1) - 1).clamp(0, 1 << 30);
      });
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _busy.remove(id));
  }

  Future<void> _editSongStaff(Json s, {required bool untitledOnly}) async {
    final id = asInt(s['id']);
    final saved = await showAdminSongStaffSheet(context, song: s);
    if (saved != true || !mounted) return;
    songPlayer.stop('review:$id');
    if (untitledOnly) {
      _list.remove((x) => asInt(x['id']) == id);
      setState(() {
        _counts['untitled'] = ((_counts['untitled'] ?? 1) - 1).clamp(0, 1 << 30);
      });
    } else {
      _list.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PagedView<Json>(
      paged: _list,
      header: [
        SliverToBoxAdapter(
          child: SizedBox(
            height: 54,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
              children: [
                for (final e in _statuses.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: PillChip(
                      label: (_counts[e.key] ?? 0) > 0 ? '${tr(e.value)} (${_counts[e.key]})' : tr(e.value),
                      selected: _status == e.key,
                      onTap: () => _switch(e.key),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 6)),
      ],
      empty: EmptyState(
        icon: CupertinoIcons.music_note_list,
        title: _status == 'pending'
            ? tr('No hay canciones por revisar')
            : _status == 'untitled'
                ? tr('No hay sonidos sin título')
                : tr('Sin canciones'),
      ),
      itemBuilder: (context, s, _) {
        final id = asInt(s['id']);
        final song = Song(
          id: id,
          title: asStr(s['title']),
          featuring: asStrOrNull(s['featuring']),
          genreLabel: tr(songGenres[asStr(s['genre'])] ?? ''),
          isExplicit: asBool(s['is_explicit']),
          duration: asInt(s['duration_seconds']),
          audioUrl: asStr(s['audio_path']),
          coverUrl: asStrOrNull(s['cover_path']),
          source: asStr(s['source'], 'trevix'),
        );
        final status = _status == 'untitled' ? 'untitled' : asStr(s['status']);
        final note = asStrOrNull(s['review_note']);
        return Container(
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Tx.surface1, borderRadius: BorderRadius.circular(18), border: Border.all(color: Tx.border)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              SongCover(url: song.coverUrl, size: 56, radius: 14),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(child: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(15, weight: FontWeight.w600))),
                    if (song.isExplicit) ...[const SizedBox(width: 6), const ExplicitTag()],
                  ]),
                  GestureDetector(
                    onTap: () => openProfile(context, asStr(s['username'])),
                    child: Text(
                      '@${s['username']}${song.featuring != null && song.featuring!.isNotEmpty ? ' · feat. ${song.featuring}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Tx.body(13, color: Tx.accent),
                    ),
                  ),
                  Text('${song.genreLabel} · ${compact(asInt(s['uses_count']))} ${tr('usos')} · ${clock(song.duration)} · ${timeAgo(asDate(s['created_at']))}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12, color: Tx.subtle)),
                ]),
              ),
              if (song.audioUrl.startsWith('http')) PlayButton(playKey: 'review:$id', song: song, size: 40),
            ]),
            if (note != null && note.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('${tr('Nota: {note}', {'note': note.trim()})}${s['reviewer_username'] != null ? ' (@${s['reviewer_username']})' : ''}',
                    style: Tx.body(12.5, color: Tx.muted)),
              ),
            const SizedBox(height: 10),
            if (_busy.contains(id))
              const Center(child: CupertinoActivityIndicator())
            else
              Row(children: [
                if (status == 'untitled') ...[
                  Expanded(
                    child: GradientButton(
                      label: tr('Poner título y portada'),
                      icon: CupertinoIcons.pencil_circle,
                      height: 40,
                      onPressed: () => _editSongStaff(s, untitledOnly: true),
                    ),
                  ),
                ],
                if (status == 'published' && asStr(s['source']) != 'audius' && asStr(s['source']) != 'freetouse') ...[
                  Expanded(
                    child: SoftButton(
                      label: tr('Editar datos'),
                      icon: CupertinoIcons.pencil,
                      onPressed: () => _editSongStaff(s, untitledOnly: false),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                if (status == 'pending') ...[
                  Expanded(child: SoftButton(label: tr('Rechazar'), icon: CupertinoIcons.xmark, color: Tx.danger, onPressed: () => _act(s, 'reject'))),
                  const SizedBox(width: 10),
                  Expanded(child: GradientButton(label: tr('Aprobar'), icon: CupertinoIcons.checkmark_alt, height: 40, onPressed: () => _act(s, 'approve'))),
                ],
                if (status == 'published' || status == 'withdrawn')
                  Expanded(
                    child: SoftButton(
                      label: tr('Quitar de la biblioteca'),
                      icon: CupertinoIcons.eye_slash,
                      color: Tx.danger,
                      onPressed: () => _act(s, 'remove'),
                    ),
                  ),
                if (status == 'removed')
                  Expanded(child: SoftButton(label: tr('Restaurar'), icon: CupertinoIcons.arrow_uturn_left, onPressed: () => _act(s, 'restore'))),
              ]),
          ]),
        );
      },
    );
  }
}

/// Apps OAuth pendientes de desarrolladores (moderadores y administradores).
class _OauthAppsReview extends StatefulWidget {
  const _OauthAppsReview();

  @override
  State<_OauthAppsReview> createState() => _OauthAppsReviewState();
}

class _OauthAppsReviewState extends State<_OauthAppsReview> {
  String _status = 'pending';
  final Set<int> _busy = {};
  late Paged<Json> _list = _make();

  static const _statuses = {
    'pending': 'En revisión',
    'approved': 'Aprobadas',
    'rejected': 'Rechazadas',
  };

  Paged<Json> _make() => Paged<Json>('admin/oauth/apps', (j) => j, query: {'status': _status});

  void _switch(String status) {
    if (status == _status) return;
    final old = _list;
    setState(() {
      _status = status;
      _list = _make();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  Future<void> _act(Json app, bool approve) async {
    final id = asInt(app['id']);
    final name = '${app['name'] ?? ''}';
    final note = await prompt(
      context,
      approve ? tr('Aprobar «{name}»', {'name': name}) : tr('Rechazar «{name}»', {'name': name}),
      hint: approve ? tr('Nota (opcional)') : tr('Motivo (opcional)'),
      action: approve ? tr('Aprobar') : tr('Rechazar'),
      maxLength: 500,
    );
    if (note == null) return;
    if (!mounted) return;
    setState(() => _busy.add(id));
    try {
      final res = await api.post('admin/oauth/apps/$id/${approve ? 'approve' : 'reject'}', {
        if (note.isNotEmpty) 'note': note,
      });
      if (!mounted) return;
      toast(context, '${res.map['message'] ?? tr('Listo.')}');
      _list.remove((x) => asInt(x['id']) == id);
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _busy.remove(id));
  }

  @override
  Widget build(BuildContext context) {
    return PagedView<Json>(
      paged: _list,
      header: [
        SliverToBoxAdapter(
          child: SizedBox(
            height: 54,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
              children: [
                for (final e in _statuses.entries) ...[
                  if (e.key != _statuses.keys.first) const SizedBox(width: 8),
                  PillChip(label: tr(e.value), selected: _status == e.key, onTap: () => _switch(e.key)),
                ],
              ],
            ),
          ),
        ),
      ],
      empty: EmptyState(
        icon: CupertinoIcons.app_badge,
        title: _status == 'pending' ? tr('No hay apps por revisar') : tr('Sin apps'),
        message: _status == 'pending'
            ? tr('Cuando un desarrollador solicite una app, aparecerá aquí.')
            : tr('No hay apps en este estado.'),
      ),
      itemBuilder: (context, app, i) {
        final id = asInt(app['id']);
        final busy = _busy.contains(id);
        final platform = '${app['platform'] ?? ''}';
        final owner = asMap(app['owner']);
        final pending = '${app['status'] ?? ''}' == 'pending';
        final logins = asInt(app['logins_count']);
        return Container(
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Tx.surface1, borderRadius: BorderRadius.circular(16), border: Border.all(color: Tx.border)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (app['icon_url'] != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network('${app['icon_url']}', width: 44, height: 44, fit: BoxFit.cover),
                )
              else
                Icon(CupertinoIcons.app, color: Tx.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${app['name'] ?? ''}', style: Tx.body(16, weight: FontWeight.w700)),
                  Text(platform == 'web' ? '${app['website_url'] ?? ''}' : '${app['package_name'] ?? ''}', style: Tx.body(13, color: Tx.muted)),
                ]),
              ),
            ]),
            const SizedBox(height: 8),
            Text('${app['description'] ?? ''}', style: Tx.body(14, color: Tx.muted)),
            if (owner.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('@${owner['username'] ?? ''} · ${owner['display_name'] ?? ''}', style: Tx.body(13, color: Tx.subtle)),
            ],
            const SizedBox(height: 8),
            Text(tr('{n} usuarios han iniciado sesión', {'n': logins}), style: Tx.body(13, weight: FontWeight.w700, color: Tx.accent)),
            if (pending) ...[
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: SoftButton(
                    label: tr('Aprobar'),
                    loading: busy,
                    color: Tx.success,
                    onPressed: busy ? null : () => _act(app, true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SoftButton(
                    label: tr('Rechazar'),
                    loading: busy,
                    color: Tx.danger,
                    onPressed: busy ? null : () => _act(app, false),
                  ),
                ),
              ]),
            ],
          ]),
        );
      },
    );
  }
}

/// Solicitudes de verificado (solo administradores): datos al pedirlo y requisitos de ahora mismo.
class _VerificationReview extends StatefulWidget {
  const _VerificationReview();

  @override
  State<_VerificationReview> createState() => _VerificationReviewState();
}

class _VerificationReviewState extends State<_VerificationReview> {
  String _kind = 'users';
  String _status = 'pending';
  Map<String, int> _counts = {};
  Map<String, int> _entityPending = {};
  final Set<int> _busy = {};
  late Paged<Json> _list = _make();

  static const _statuses = {
    'pending': 'Pendientes',
    'approved': 'Aprobadas',
    'rejected': 'Rechazadas',
    'cancelled': 'Canceladas',
  };

  bool get _entities => _kind == 'entities';

  Paged<Json> _make() => Paged<Json>(_entities ? 'admin/entity-verification' : 'admin/verification', (j) => j, query: {'status': _status}, onMeta: (meta) {
        final counts = asMap(meta['counts']).map((k, v) => MapEntry(k, asInt(v)));
        Future.microtask(() {
          if (mounted) setState(() => _counts = counts);
        });
      });

  @override
  void initState() {
    super.initState();
    _loadEntityPending();
  }

  Future<void> _loadEntityPending() async {
    try {
      final res = await api.get('admin/entity-verification', {'status': 'pending', 'per_page': '1'});
      final counts = asMap(res.meta['counts']).map((k, v) => MapEntry(k, asInt(v)));
      if (mounted) setState(() => _entityPending = counts);
    } catch (_) {}
  }

  void _switch(String status, {String? kind}) {
    if (status == _status && (kind == null || kind == _kind)) return;
    final old = _list;
    setState(() {
      _status = status;
      if (kind != null) {
        _kind = kind;
        _counts = {};
      }
      _list = _make();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  Future<void> _actEntity(Json r, bool approve) async {
    final id = asInt(r['id']);
    final isGroup = asStr(r['subject_type']) == 'group';
    final name = asStr(isGroup ? r['group_title'] : r['community_name']);
    final text = await prompt(
      context,
      approve ? tr('Verificar «{name}»', {'name': name}) : tr('Rechazar «{name}»', {'name': name}),
      hint: approve ? tr('Nota interna (opcional)') : tr('Motivo (lo verá el administrador)'),
      action: approve ? tr('Verificar') : tr('Rechazar'),
      maxLength: 255,
      required: !approve,
    );
    if (text == null || !mounted) return;
    setState(() => _busy.add(id));
    try {
      final res = await api.post('admin/entity-verification/$id/${approve ? 'approve' : 'reject'}', {
        if (approve && text.isNotEmpty) 'note': text,
        if (!approve) 'reason': text,
      });
      if (!mounted) return;
      toast(context, '${res.map['message'] ?? tr('Listo.')}');
      _list.remove((x) => asInt(x['id']) == id);
      setState(() {
        _counts['pending'] = ((_counts['pending'] ?? 1) - 1).clamp(0, 1 << 30);
        _entityPending['pending'] = ((_entityPending['pending'] ?? 1) - 1).clamp(0, 1 << 30);
      });
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _busy.remove(id));
  }

  void _openEntity(Json r) {
    if (asStr(r['subject_type']) == 'group') {
      final code = asStr(r['group_invite_code']);
      if (code.isNotEmpty) openGroupInvite(context, code);
    } else {
      final slug = asStr(r['community_slug']);
      if (slug.isNotEmpty) openCommunity(context, slug);
    }
  }

  Widget _entityItem(Json r) {
    final id = asInt(r['id']);
    final isGroup = asStr(r['subject_type']) == 'group';
    final name = asStr(isGroup ? r['group_title'] : r['community_name'], isGroup ? tr('Grupo eliminado') : tr('Comunidad eliminada'));
    final avatar = asStrOrNull(isGroup ? r['group_avatar'] : r['community_avatar']);
    final members = asInt(isGroup ? r['group_members'] : r['community_members']);
    final description = asStrOrNull(isGroup ? r['group_description'] : r['community_description']);
    final already = asBool(isGroup ? r['group_verified'] : r['community_verified']);
    final requester = User.fromJson({
      'id': r['requester_id'],
      'username': r['requester_username'],
      'display_name': r['requester_name'],
      'avatar_url': r['requester_avatar'],
    });
    final note = asStrOrNull(r['note']);
    final decision = asStrOrNull(r['decision_note']);
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Tx.surface1, borderRadius: BorderRadius.circular(18), border: Border.all(color: Tx.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _openEntity(r),
          child: Row(children: [
            SizedBox(
              width: 52,
              height: 52,
              child: Stack(clipBehavior: Clip.none, children: [
                (avatar ?? '').isNotEmpty
                    ? NetImage(avatar, width: 52, height: 52, radius: isGroup ? 26 : Tx.radiusMd)
                    : Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          gradient: Tx.brand,
                          borderRadius: BorderRadius.circular(isGroup ? 26 : Tx.radiusMd),
                        ),
                        child: Icon(isGroup ? CupertinoIcons.chat_bubble_2_fill : CupertinoIcons.person_3_fill, color: Colors.white, size: 24),
                      ),
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(color: Tx.surface1, shape: BoxShape.circle),
                    child: Icon(isGroup ? CupertinoIcons.chat_bubble_2_fill : CupertinoIcons.person_3_fill, size: 13, color: Tx.accent),
                  ),
                ),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(15, weight: FontWeight.w700))),
                  if (already) ...[
                    const SizedBox(width: 4),
                    Icon(CupertinoIcons.checkmark_seal_fill, size: 15, color: Tx.blue400),
                  ],
                ]),
                Text(
                  '${isGroup ? tr('Grupo') : tr('Comunidad')} · ${plural(members, 'miembro', 'miembros')}',
                  style: Tx.body(12.5, color: Tx.accent),
                ),
                Text(timeAgo(asDate(r['created_at'])), style: Tx.body(12, color: Tx.subtle)),
              ]),
            ),
            Icon(CupertinoIcons.chevron_forward, size: 16, color: Tx.subtle),
          ]),
        ),
        if (description != null && description.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(description.trim(), maxLines: 3, overflow: TextOverflow.ellipsis, style: Tx.body(13, color: Tx.muted, height: 1.35)),
          ),
        const SizedBox(height: 10),
        GestureDetector(
          onTap: () => openProfile(context, requester.username),
          child: Row(children: [
            Avatar(user: requester, size: 24),
            const SizedBox(width: 8),
            Expanded(
              child: Text(tr('Lo pidió @{user}', {'user': requester.username}),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12.5, color: Tx.muted)),
            ),
          ]),
        ),
        if (note != null && note.trim().isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text(note.trim(), style: Tx.body(13.5, height: 1.35))),
        if (decision != null && decision.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('${tr('Nota: {note}', {'note': decision.trim()})}${r['reviewer_username'] != null ? ' (@${r['reviewer_username']})' : ''}',
                style: Tx.body(12.5, color: Tx.muted)),
          ),
        if (_status == 'pending') ...[
          const SizedBox(height: 10),
          if (_busy.contains(id))
            const Center(child: CupertinoActivityIndicator())
          else
            Row(children: [
              Expanded(child: SoftButton(label: tr('Rechazar'), icon: CupertinoIcons.xmark, color: Tx.danger, onPressed: () => _actEntity(r, false))),
              const SizedBox(width: 10),
              Expanded(child: GradientButton(label: tr('Verificar'), icon: CupertinoIcons.checkmark_seal_fill, height: 40, onPressed: () => _actEntity(r, true))),
            ]),
        ],
      ]),
    );
  }

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  Future<void> _act(Json r, bool approve) async {
    final id = asInt(r['id']);
    final who = '@${r['username']}';
    final text = await prompt(
      context,
      approve ? tr('Verificar a {user}', {'user': who}) : tr('Rechazar a {user}', {'user': who}),
      hint: approve ? tr('Nota interna (opcional)') : tr('Motivo (lo verá la persona)'),
      action: approve ? tr('Verificar') : tr('Rechazar'),
      maxLength: 255,
      required: !approve,
    );
    if (text == null) return;
    if (!mounted) return;
    setState(() => _busy.add(id));
    try {
      final res = await api.post('admin/verification/$id/${approve ? 'approve' : 'reject'}', {
        if (approve && text.isNotEmpty) 'note': text,
        if (!approve) 'reason': text,
      });
      if (!mounted) return;
      toast(context, '${res.map['message'] ?? tr('Listo.')}');
      _list.remove((x) => asInt(x['id']) == id);
      setState(() => _counts['pending'] = ((_counts['pending'] ?? 1) - 1).clamp(0, 1 << 30));
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _busy.remove(id));
  }

  @override
  Widget build(BuildContext context) {
    final entityPending = _entityPending['pending'] ?? 0;
    return PagedView<Json>(
      paged: _list,
      header: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: SizedBox(
              width: double.infinity,
              child: CupertinoSlidingSegmentedControl<String>(
                groupValue: _kind,
                onValueChanged: (v) {
                  if (v != null) _switch('pending', kind: v);
                },
                children: {
                  'users': Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(tr('Perfiles'), style: Tx.body(13.5, weight: FontWeight.w600)),
                  ),
                  'entities': Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      entityPending > 0 ? '${tr('Grupos y comunidades')} ($entityPending)' : tr('Grupos y comunidades'),
                      style: Tx.body(13.5, weight: FontWeight.w600),
                    ),
                  ),
                },
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 54,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
              children: [
                for (final e in _statuses.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: PillChip(
                      label: (_counts[e.key] ?? 0) > 0 ? '${tr(e.value)} (${_counts[e.key]})' : tr(e.value),
                      selected: _status == e.key,
                      onTap: () => _switch(e.key),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 6)),
      ],
      empty: EmptyState(
        icon: CupertinoIcons.checkmark_seal,
        title: _status == 'pending' ? tr('No hay solicitudes por revisar') : tr('Sin solicitudes'),
      ),
      itemBuilder: (context, r, _) {
        if (_entities) return _entityItem(r);
        final id = asInt(r['id']);
        final user = User.fromJson({...r, 'id': r['user_id'], 'avatar_url': r['avatar_path']});
        final checks = r['checks_now'] is List ? asList(r['checks_now'], (j) => j) : const <Json>[];
        final note = asStrOrNull(r['note']);
        final decision = asStrOrNull(r['decision_note']);
        final warnings = asInt(r['recent_warnings']);
        return Container(
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Tx.surface1, borderRadius: BorderRadius.circular(18), border: Border.all(color: Tx.border)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Avatar(user: user, size: 44, onTap: () => openProfile(context, user.username)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(asStr(r['full_name']), maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(15, weight: FontWeight.w600)),
                  GestureDetector(
                    onTap: () => openProfile(context, user.username),
                    child: Text('@${user.username} · ${asStr(r['category_label'])}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(13, color: Tx.accent)),
                  ),
                  Text(timeAgo(asDate(r['created_at'])), style: Tx.body(12, color: Tx.subtle)),
                ]),
              ),
            ]),
            if (note != null && note.trim().isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 8), child: Text(note.trim(), style: Tx.body(13.5, height: 1.35))),
            const SizedBox(height: 8),
            Text(
              '${tr('Al pedirlo: {followers} seguidores · {likes} «Me gusta» de media en {posts} publicaciones', {'followers': compact(asInt(r['followers_count'])), 'likes': asInt(r['avg_likes']), 'posts': asInt(r['posts_counted'])})}'
              '${warnings > 0 ? ' · ${plural(warnings, 'advertencia reciente', 'advertencias recientes')}' : ''}',
              style: Tx.body(12.5, color: warnings > 0 ? Tx.warning : Tx.muted),
            ),
            if (checks.isNotEmpty) ...[
              const SizedBox(height: 6),
              for (final c in checks)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Row(children: [
                    Icon(asBool(c['ok']) ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.xmark_circle_fill,
                        size: 15, color: asBool(c['ok']) ? Tx.success : Tx.danger),
                    const SizedBox(width: 6),
                    Expanded(child: Text(tr('Ahora: {detail}', {'detail': asStr(c['detail'])}), style: Tx.body(12.5, color: Tx.muted))),
                  ]),
                ),
            ],
            if (decision != null && decision.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('${tr('Nota: {note}', {'note': decision.trim()})}${r['reviewer_username'] != null ? ' (@${r['reviewer_username']})' : ''}',
                    style: Tx.body(12.5, color: Tx.muted)),
              ),
            if (_status == 'pending') ...[
              const SizedBox(height: 10),
              if (_busy.contains(id))
                const Center(child: CupertinoActivityIndicator())
              else
                Row(children: [
                  Expanded(child: SoftButton(label: tr('Rechazar'), icon: CupertinoIcons.xmark, color: Tx.danger, onPressed: () => _act(r, false))),
                  const SizedBox(width: 10),
                  Expanded(child: GradientButton(label: tr('Verificar'), icon: CupertinoIcons.checkmark_seal_fill, height: 40, onPressed: () => _act(r, true))),
                ]),
            ],
          ]),
        );
      },
    );
  }
}
