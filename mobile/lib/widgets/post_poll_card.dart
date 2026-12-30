import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/appearance.dart';
import '../core/format.dart';
import '../core/haptics.dart';
import '../core/i18n.dart';
import '../core/theme.dart';
import '../models/models.dart';
import 'emoji_text.dart';

/// Encuesta de una publicación: opciones en tarjeta y resultados animados.
class PostPollCard extends StatefulWidget {
  const PostPollCard({super.key, required this.poll, required this.onVote, this.voting = false});

  final PostPoll poll;
  final ValueChanged<PollOption> onVote;
  final bool voting;

  @override
  State<PostPollCard> createState() => _PostPollCardState();
}

class _PostPollCardState extends State<PostPollCard> with SingleTickerProviderStateMixin {
  late final AnimationController _fill = AnimationController(vsync: this, duration: const Duration(milliseconds: 720));
  int? _pending;
  bool _started = false;

  bool get _still => Appearance.instance.reduceMotion || MediaQuery.disableAnimationsOf(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.poll.showResults) _reveal();
  }

  @override
  void didUpdateWidget(PostPollCard old) {
    super.didUpdateWidget(old);
    if (widget.poll.showResults && !old.poll.showResults) _reveal();
    if (!widget.voting) _pending = null;
  }

  void _reveal() {
    if (_still) {
      _fill.value = 1;
    } else {
      _fill.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _fill.dispose();
    super.dispose();
  }

  void _tap(PollOption option) {
    if (widget.voting) return;
    TxHaptic.light();
    setState(() => _pending = option.id);
    widget.onVote(option);
  }

  String _when(PostPoll poll) {
    final left = poll.endsAt?.difference(DateTime.now());
    if (poll.ended || left == null || left.isNegative) return tr('Encuesta terminada');
    if (left.inHours < 1) return tr('Quedan {n} min', {'n': '${math.max(1, left.inMinutes)}'});
    if (left.inDays < 1) return tr('Quedan {n} h', {'n': '${left.inHours}'});
    return left.inDays == 1 ? tr('Queda {n} día', {'n': '1'}) : tr('Quedan {n} días', {'n': '${left.inDays}'});
  }

  @override
  Widget build(BuildContext context) {
    final poll = widget.poll;
    final results = poll.showResults || poll.ended;
    final top = poll.options.fold<int>(0, (m, o) => math.max(m, o.votes ?? 0));
    final leaders = poll.options.where((o) => top > 0 && o.votes == top).length;
    final votes = poll.total == 1 ? tr('{n} voto', {'n': '1'}) : tr('{n} votos', {'n': compact(poll.total)});
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < poll.options.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _PollChoice(
            option: poll.options[i],
            results: results,
            chosen: results ? poll.viewerVote == poll.options[i].id : _pending == poll.options[i].id,
            winner: results && leaders == 1 && poll.options[i].votes == top,
            pending: widget.voting && _pending == poll.options[i].id,
            fill: _fill,
            index: i,
            still: _still,
            onTap: results || widget.voting ? null : () => _tap(poll.options[i]),
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 2, 2, 0),
        child: Row(children: [
          Icon(CupertinoIcons.chart_bar_alt_fill, size: 13, color: Tx.subtle),
          const SizedBox(width: 6),
          Text(votes, style: Tx.body(12.5, weight: FontWeight.w600, color: Tx.muted)),
          const Spacer(),
          Icon(poll.ended ? CupertinoIcons.flag_fill : CupertinoIcons.clock, size: 13, color: Tx.subtle),
          const SizedBox(width: 5),
          Flexible(child: Text(_when(poll), maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12.5, color: Tx.subtle))),
        ]),
      ),
    ]);
  }
}

class _PollChoice extends StatefulWidget {
  const _PollChoice({
    required this.option,
    required this.results,
    required this.chosen,
    required this.winner,
    required this.pending,
    required this.fill,
    required this.index,
    required this.still,
    required this.onTap,
  });

  final PollOption option;
  final bool results;
  final bool chosen;
  final bool winner;
  final bool pending;
  final Animation<double> fill;
  final int index;
  final bool still;
  final VoidCallback? onTap;

  @override
  State<_PollChoice> createState() => _PollChoiceState();
}

class _PollChoiceState extends State<_PollChoice> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final radius = BorderRadius.circular(Tx.radiusMd);
    final percent = (w.option.percent ?? 0).clamp(0, 100);
    final strong = w.chosen || w.winner;
    final start = math.min(.3, w.index * .08);
    final curve = Interval(start, math.min(1, start + .75), curve: Curves.easeOutCubic);
    final quick = w.still ? Duration.zero : const Duration(milliseconds: 160);

    final content = AnimatedBuilder(
      animation: w.fill,
      builder: (context, _) {
        final t = w.results ? curve.transform(w.fill.value) : 0.0;
        return Stack(children: [
          if (w.results)
            Positioned.fill(
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: percent / 100 * t,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: strong ? Tx.brand : null,
                    color: strong ? null : Tx.alpha(Tx.accentSoft, Tx.isDark ? .22 : .16),
                  ),
                  child: strong ? ColoredBox(color: Tx.alpha(Tx.surface2, Tx.isDark ? .45 : .62)) : null,
                ),
              ),
            ),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(children: [
                if (!w.results || w.chosen) ...[
                  _indicator(),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: TxEmojiText(
                    w.option.label,
                    style: Tx.body(14.5, weight: strong ? FontWeight.w700 : FontWeight.w500),
                  ),
                ),
                if (w.winner) ...[
                  const SizedBox(width: 6),
                  ShaderMask(
                    shaderCallback: Tx.brandText.createShader,
                    child: const Icon(CupertinoIcons.star_fill, size: 14, color: Colors.white),
                  ),
                ],
                if (w.results) ...[
                  const SizedBox(width: 8),
                  Text('${(percent * t).round()}%', style: Tx.display(15).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                ],
              ]),
            ),
          ),
        ]);
      },
    );

    final card = ClipRRect(
      borderRadius: radius,
      child: ColoredBox(color: _down ? Tx.surface3 : Tx.surface2, child: content),
    );

    return Semantics(
      button: w.onTap != null,
      selected: w.chosen,
      label: w.results ? '${w.option.label}, $percent%' : w.option.label,
      excludeSemantics: true,
      onTap: w.onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: w.onTap,
        onTapDown: w.onTap == null ? null : (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        child: AnimatedScale(
          scale: _down && !w.still ? .97 : 1,
          duration: quick,
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: quick,
            padding: const EdgeInsets.all(1.2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Tx.radiusMd + 1.2),
              gradient: strong || _down ? Tx.brand : null,
              color: strong || _down ? null : Tx.borderStrong,
            ),
            child: card,
          ),
        ),
      ),
    );
  }

  Widget _indicator() {
    final w = widget;
    if (w.pending) return const SizedBox(width: 20, height: 20, child: CupertinoActivityIndicator(radius: 8));
    return AnimatedContainer(
      duration: w.still ? Duration.zero : const Duration(milliseconds: 180),
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: w.chosen ? Tx.brand : null,
        border: w.chosen ? null : Border.all(color: _down ? Tx.accent : Tx.subtle, width: 1.6),
      ),
      child: w.chosen ? const Icon(CupertinoIcons.checkmark_alt, size: 13, color: Colors.white) : null,
    );
  }
}
