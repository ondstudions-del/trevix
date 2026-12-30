import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/events.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/emoji_text.dart';

/// Avisa a la sección «Programadas» de que hay una publicación nueva.
final scheduledPostsChanged = ValueNotifier<int>(0);

const scheduleMinLead = Duration(minutes: 5);
const scheduleMaxLead = Duration(days: 90);

/// Valor que espera el servidor: segundos Unix, sin ambigüedad de zona horaria.
String scheduleValue(DateTime at) => '${at.millisecondsSinceEpoch ~/ 1000}';

/// «Hoy a las 3:45 p. m.», «Mañana a las…» o «12 mar a las…».
String scheduleLabel(DateTime at, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final days = (DateTime(at.year, at.month, at.day).difference(DateTime(today.year, today.month, today.day)).inHours / 24).round();
  final time = chatClock12(at);
  if (days == 0) return tr('Hoy a las {time}', {'time': time});
  if (days == 1) return tr('Mañana a las {time}', {'time': time});
  return tr('{day} a las {time}', {'day': shortDay(at), 'time': time});
}

/// Selector de fecha y hora para programar una publicación.
Future<DateTime?> pickSchedule(BuildContext context, {DateTime? initial}) {
  return showModalBottomSheet<DateTime>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => SchedulePicker(initial: initial),
  );
}

class SchedulePicker extends StatefulWidget {
  const SchedulePicker({super.key, this.initial});

  final DateTime? initial;

  @override
  State<SchedulePicker> createState() => _SchedulePickerState();
}

class _SchedulePickerState extends State<SchedulePicker> {
  late final DateTime _now = DateTime.now();
  late final DateTime _min = _ceil(_now.add(scheduleMinLead + const Duration(minutes: 1)));
  late final DateTime _max = _now.add(scheduleMaxLead - const Duration(minutes: 5));
  late DateTime _at = _clamp(widget.initial ?? _now.add(const Duration(hours: 1)));
  int _generation = 0;

  static DateTime _ceil(DateTime d) {
    final base = DateTime(d.year, d.month, d.day, d.hour, d.minute);
    final rest = base.minute % 5;
    final up = rest == 0 && d == base ? 0 : 5 - rest;
    return base.add(Duration(minutes: up));
  }

  DateTime _clamp(DateTime d) {
    final v = _ceil(d);
    if (v.isBefore(_min)) return _min;
    if (v.isAfter(_max)) return DateTime(_max.year, _max.month, _max.day, _max.hour, _max.minute - _max.minute % 5);
    return v;
  }

  void _jump(DateTime d) => setState(() {
        _at = _clamp(d);
        _generation++;
      });

  @override
  Widget build(BuildContext context) {
    final tomorrow = DateTime(_now.year, _now.month, _now.day + 1, 9);
    final presets = [
      (tr('En 1 hora'), _now.add(const Duration(hours: 1))),
      (tr('En 3 horas'), _now.add(const Duration(hours: 3))),
      (tr('Mañana 9:00'), tomorrow),
      (tr('En una semana'), _now.add(const Duration(days: 7))),
    ];
    return SheetFrame(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 14),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Programar publicación'), style: Tx.display(19)),
          const SizedBox(height: 6),
          Text(
            tr('Se publicará sola a la hora que elijas, aunque no tengas internet.'),
            style: Tx.body(13.5, color: Tx.muted),
          ),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (label, at) in presets)
              PillChip(label: label, selected: _at == _clamp(at), onTap: () => _jump(at)),
          ]),
          const SizedBox(height: 8),
          SizedBox(
            height: 200,
            child: CupertinoTheme(
              data: CupertinoThemeData(
                brightness: Tx.palette.brightness,
                textTheme: CupertinoTextThemeData(dateTimePickerTextStyle: Tx.body(19)),
              ),
              child: CupertinoDatePicker(
                key: ValueKey(_generation),
                mode: CupertinoDatePickerMode.dateAndTime,
                minuteInterval: 5,
                initialDateTime: _at,
                minimumDate: _min,
                maximumDate: _max,
                onDateTimeChanged: (v) => setState(() => _at = v),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(scheduleLabel(_at), textAlign: TextAlign.center, style: Tx.body(14, weight: FontWeight.w600, color: Tx.accent)),
          const SizedBox(height: 10),
          GradientButton(
            label: tr('Programar'),
            icon: CupertinoIcons.calendar_badge_plus,
            onPressed: () => Navigator.pop(context, _at),
          ),
        ]),
      ),
    );
  }
}

class ScheduledPost {
  ScheduledPost({required this.post, this.at, this.failed});

  factory ScheduledPost.fromJson(Json j) => ScheduledPost(
        post: Post.fromJson(asMap(j['post'])),
        at: asDate(j['scheduled_at']),
        failed: asStrOrNull(j['failed']),
      );

  final Post post;
  final DateTime? at;
  final String? failed;
}

/// Sección «Programadas» de Perfil › Borradores.
class ScheduledPostsSection extends StatefulWidget {
  const ScheduledPostsSection({super.key, this.onCount});

  final ValueChanged<int>? onCount;

  @override
  State<ScheduledPostsSection> createState() => _ScheduledPostsSectionState();
}

class _ScheduledPostsSectionState extends State<ScheduledPostsSection> {
  List<ScheduledPost> _items = const [];
  int? _busy;

  @override
  void initState() {
    super.initState();
    scheduledPostsChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    scheduledPostsChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('posts/scheduled');
      if (!mounted) return;
      setState(() => _items = res.list.map(ScheduledPost.fromJson).toList());
      widget.onCount?.call(_items.length);
    } catch (_) {}
  }

  Future<void> _run(ScheduledPost item, Future<void> Function() action) async {
    if (_busy != null) return;
    setState(() => _busy = item.post.id);
    try {
      await action();
    } catch (e) {
      if (mounted) toastError(context, e);
    } finally {
      if (mounted) setState(() => _busy = null);
      await _load();
    }
  }

  Future<void> _reschedule(ScheduledPost item) async {
    final at = await pickSchedule(context, initial: item.at);
    if (at == null || !mounted) return;
    await _run(item, () async {
      await api.patch('posts/scheduled/${item.post.id}', {'scheduled_at': scheduleValue(at)});
      if (mounted) toast(context, tr('Fecha actualizada.'));
    });
  }

  Future<void> _publish(ScheduledPost item) async {
    if (!await confirm(context, tr('Publicar ahora'), tr('La publicación saldrá en este momento.'), action: tr('Publicar'))) return;
    if (!mounted) return;
    await _run(item, () async {
      final res = await api.post('posts/scheduled/${item.post.id}/publish');
      postCreated.value = Post.fromJson(res.map);
      if (mounted) toast(context, tr('Publicación publicada.'));
    });
  }

  Future<void> _delete(ScheduledPost item) async {
    if (!await confirm(context, tr('Eliminar publicación programada'), tr('No se publicará y se borrará su contenido.'),
        action: tr('Eliminar'), destructive: true)) {
      return;
    }
    if (!mounted) return;
    await _run(item, () async {
      await api.delete('posts/scheduled/${item.post.id}');
      if (mounted) toast(context, tr('Publicación programada eliminada.'));
    });
  }

  void _menu(ScheduledPost item) => actionSheet(context, [
        SheetAction(tr('Cambiar fecha'), CupertinoIcons.calendar, () => _reschedule(item)),
        SheetAction(tr('Publicar ahora'), CupertinoIcons.paperplane, () => _publish(item)),
        SheetAction(tr('Eliminar'), CupertinoIcons.trash, () => _delete(item), destructive: true),
      ]);

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Row(children: [
            Icon(CupertinoIcons.calendar, size: 17, color: Tx.accent),
            const SizedBox(width: 8),
            Text(tr('Programadas'), style: Tx.display(16)),
            const SizedBox(width: 6),
            Text('${_items.length}', style: Tx.body(13, color: Tx.subtle)),
          ]),
        ),
        for (final item in _items) _tile(item),
      ]),
    );
  }

  Widget _tile(ScheduledPost item) {
    final post = item.post;
    final media = post.media.isEmpty ? null : post.media.first;
    final thumb = media == null ? post.song?.coverUrl : (media.isVideo ? media.posterUrl : media.url);
    final body = post.body.trim();
    final title = body.isNotEmpty
        ? body
        : (post.song?.title ?? (post.hasVideo ? tr('Reel') : tr('Publicación')));
    final failed = item.failed;
    final at = item.at;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Tx.surface2,
        borderRadius: BorderRadius.circular(Tx.radiusMd),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _busy == null ? () => _menu(item) : null,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(children: [
              if (thumb != null)
                NetImage(thumb, width: 52, height: 52, radius: Tx.radiusSm)
              else
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(gradient: Tx.brandSoft, borderRadius: BorderRadius.circular(Tx.radiusSm)),
                  child: Icon(post.poll != null ? CupertinoIcons.chart_bar_alt_fill : CupertinoIcons.text_alignleft, size: 20, color: Tx.accent),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  TxEmojiText(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Tx.body(14.5, weight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(
                    failed != null || at == null ? (failed ?? tr('No se pudo publicar.')) : scheduleLabel(at),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Tx.body(12.5, color: failed != null || at == null ? Tx.danger : Tx.accent, weight: FontWeight.w500),
                  ),
                ]),
              ),
              const SizedBox(width: 8),
              if (_busy == post.id)
                const CupertinoActivityIndicator()
              else
                Icon(CupertinoIcons.ellipsis, size: 18, color: Tx.muted),
            ]),
          ),
        ),
      ),
    );
  }
}
