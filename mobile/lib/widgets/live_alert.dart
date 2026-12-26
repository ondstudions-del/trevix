import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/events.dart';
import '../core/i18n.dart';
import '../core/nav.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../screens/home/home_shell.dart';
import '../screens/messages/inbox_screen.dart';

enum _AlertKind { chat, activity }

/// Aviso flotante inteligente (chats / actividad) sin molestar si ya estás en esa sección.
class LiveAlertHost extends StatefulWidget {
  const LiveAlertHost({super.key, required this.child, required this.tab});

  final Widget child;
  final int tab;

  @override
  State<LiveAlertHost> createState() => _LiveAlertHostState();
}

class _LiveAlertHostState extends State<LiveAlertHost> with SingleTickerProviderStateMixin {
  String? _title;
  String? _body;
  _AlertKind _kind = _AlertKind.activity;
  VoidCallback? _onTap;
  Timer? _hide;
  DateTime? _lastShow;
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
  int _lastMessages = -1;
  int _lastActivity = -1;

  @override
  void initState() {
    super.initState();
    chatPulse.addListener(_onChatPulse);
    activityPulse.addListener(_onActivityPulse);
    final counts = context.read<AppState>().me?.counts;
    if (counts != null) {
      _lastMessages = counts.messages;
      _lastActivity = counts.notifications + counts.followRequests;
    }
  }

  @override
  void dispose() {
    chatPulse.removeListener(_onChatPulse);
    activityPulse.removeListener(_onActivityPulse);
    _hide?.cancel();
    _c.dispose();
    super.dispose();
  }

  void _onChatPulse() {
    if (!mounted) return;
    final counts = context.read<AppState>().me?.counts;
    if (counts == null) return;
    if (_lastMessages < 0) {
      _lastMessages = counts.messages;
      return;
    }
    if (counts.messages <= _lastMessages) {
      _lastMessages = counts.messages;
      return;
    }
    final delta = counts.messages - _lastMessages;
    _lastMessages = counts.messages;
    if (messagesSurfaceDepth.value > 0) return;
    _show(
      kind: _AlertKind.chat,
      title: delta == 1 ? tr('Mensaje nuevo') : tr('Mensajes nuevos'),
      body: counts.messages == 1
          ? tr('Tienes 1 conversación sin leer')
          : tr('Tienes {n} conversaciones sin leer', {'n': counts.messages}),
      onTap: () {
        final nav = context;
        push(nav, const InboxScreen());
      },
    );
  }

  void _onActivityPulse() {
    if (!mounted || widget.tab == 3) return;
    final counts = context.read<AppState>().me?.counts;
    if (counts == null) return;
    final pending = counts.notifications + counts.followRequests;
    if (_lastActivity < 0) {
      _lastActivity = pending;
      return;
    }
    if (pending <= _lastActivity) {
      _lastActivity = pending;
      return;
    }
    final grew = pending - _lastActivity;
    _lastActivity = pending;
    final requests = counts.followRequests;
    final title = requests > 0 && grew == requests
        ? tr('Solicitud de seguimiento')
        : (grew == 1 ? tr('Actividad nueva') : tr('Actividad nueva'));
    final body = requests > 0 && counts.notifications == 0
        ? (requests == 1 ? tr('Tienes 1 solicitud pendiente') : tr('Tienes {n} solicitudes pendientes', {'n': requests}))
        : (pending == 1 ? tr('Tienes 1 notificación') : tr('Tienes {n} notificaciones', {'n': pending}));
    _show(
      kind: _AlertKind.activity,
      title: title,
      body: body,
      onTap: () => homeTabRequest.value = 3,
    );
  }

  void _show({required _AlertKind kind, required String title, required String body, required VoidCallback onTap}) {
    final now = DateTime.now();
    if (_lastShow != null && now.difference(_lastShow!) < const Duration(milliseconds: 900) && _kind == kind) {
      // Agrupa avisos rápidos del mismo tipo: solo actualiza el texto.
      setState(() {
        _title = title;
        _body = body;
        _onTap = onTap;
      });
      _hide?.cancel();
      _hide = Timer(const Duration(milliseconds: 3200), _dismiss);
      return;
    }
    _lastShow = now;
    HapticFeedback.selectionClick();
    _hide?.cancel();
    setState(() {
      _kind = kind;
      _title = title;
      _body = body;
      _onTap = onTap;
    });
    _c.forward(from: 0);
    _hide = Timer(const Duration(milliseconds: 3200), _dismiss);
  }

  void _dismiss() {
    if (!mounted) return;
    _c.reverse().then((_) {
      if (mounted) setState(() => _title = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isChat = _kind == _AlertKind.chat;
    return Stack(children: [
      widget.child,
      if (_title != null)
        Positioned(
          top: MediaQuery.paddingOf(context).top + 8,
          left: 14,
          right: 14,
          child: FadeTransition(
            opacity: _c,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, -.35), end: Offset.zero).animate(CurvedAnimation(parent: _c, curve: Curves.easeOutCubic)),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () {
                    _onTap?.call();
                    _hide?.cancel();
                    _c.reverse();
                    setState(() => _title = null);
                  },
                  child: Ink(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    decoration: BoxDecoration(
                      color: Tx.alpha(Tx.surface2, .94),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Tx.borderStrong),
                      boxShadow: [BoxShadow(color: Tx.alpha(Colors.black, .28), blurRadius: 22, offset: const Offset(0, 10))],
                    ),
                    child: Row(children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          gradient: isChat ? Tx.brand : Tx.brandSoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          isChat ? CupertinoIcons.chat_bubble_fill : CupertinoIcons.bell_fill,
                          size: 18,
                          color: isChat ? Colors.white : Tx.accent,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(_title!, style: Tx.body(14, weight: FontWeight.w700)),
                          Text(_body ?? '', style: Tx.body(12.5, color: Tx.muted)),
                        ]),
                      ),
                      Icon(CupertinoIcons.chevron_right, size: 16, color: Tx.subtle),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
    ]);
  }
}
