import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/nav.dart';
import '../core/routes.dart';
import '../core/theme.dart';
import '../core/trevix_links.dart';
import '../models/models.dart';
import 'common.dart';

/// Tarjeta de un grupo cuando una publicación incluye su enlace de invitación.
class GroupInviteCard extends StatefulWidget {
  const GroupInviteCard({super.key, required this.code, this.padding = EdgeInsets.zero, this.interactive = true, this.compact = false, this.fallback});

  /// Variante pequeña para dentro de una burbuja de chat.
  final bool compact;

  /// Se muestra si el grupo no existe o no se pudo cargar.
  final Widget? fallback;

  final String code;
  final EdgeInsets padding;

  /// false en el editor: solo se muestra la vista previa.
  final bool interactive;

  static final _pattern = RegExp(r'''(?<![a-z0-9./@-])(?:https?://)?[a-z0-9.-]+/g\.php\?c=([a-z0-9]{16})(?![a-z0-9])''', caseSensitive: false);
  static final Map<String, Json> _cache = {};
  static final Map<String, Future<Json?>> _loading = {};
  static final Set<String> _missing = {};
  static final ValueNotifier<int> _changes = ValueNotifier(0);
  static String? _owner;

  /// Código del primer enlace de grupo de TREVIX que aparezca en el texto.
  static String? extractCode(String text) {
    if (!text.contains('g.php')) return null;
    for (final m in _pattern.allMatches(text)) {
      var raw = m.group(0)!;
      if (!raw.contains('://')) raw = 'https://$raw';
      final uri = Uri.tryParse(raw);
      if (uri != null && uri.path == '/g.php' && isTrevixSiteHost(uri.host)) return m.group(1)!.toLowerCase();
    }
    return null;
  }

  /// true si el texto es solo el enlace de invitación.
  static bool isOnlyLink(String text) {
    final t = text.trim();
    if (extractCode(t) == null) return false;
    final m = _pattern.firstMatch(t);
    return m != null && m.start == 0 && m.end == t.length;
  }

  static void _scope() {
    if (_owner == api.token) return;
    _owner = api.token;
    _cache.clear();
    _loading.clear();
    _missing.clear();
  }

  static Future<Json?> load(String code) {
    _scope();
    final cached = _cache[code];
    if (cached != null) return Future.value(cached);
    if (_missing.contains(code)) return Future.value(null);
    return _loading[code] ??= () async {
      final owner = _owner;
      try {
        final data = (await api.get('invites/$code')).map;
        if (owner == _owner && asInt(data['id']) > 0) _cache[code] = data;
        return _cache[code];
      } on ApiException catch (e) {
        if (e.status == 404 && owner == _owner) _missing.add(code);
        return null;
      } catch (_) {
        return null;
      } finally {
        _loading.remove(code);
      }
    }();
  }

  /// Para las pruebas de vista previa.
  @visibleForTesting
  static void seed(String code, Json data) {
    _scope();
    _cache[code] = data;
  }

  @override
  State<GroupInviteCard> createState() => _GroupInviteCardState();
}

class _GroupInviteCardState extends State<GroupInviteCard> {
  bool _joining = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    GroupInviteCard._changes.addListener(_refresh);
    _fetch();
  }

  @override
  void didUpdateWidget(covariant GroupInviteCard old) {
    super.didUpdateWidget(old);
    if (old.code != widget.code) _fetch();
  }

  @override
  void dispose() {
    GroupInviteCard._changes.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _fetch() {
    GroupInviteCard._scope();
    if (GroupInviteCard._cache.containsKey(widget.code)) {
      _loading = false;
      return;
    }
    _loading = !GroupInviteCard._missing.contains(widget.code);
    unawaited(GroupInviteCard.load(widget.code).then((_) {
      _loading = false;
      _refresh();
    }));
  }

  Widget _compact(Json g) {
    final cover = asStrOrNull(g['cover_url']);
    final avatar = asStrOrNull(g['avatar_url']);
    final state = asStr(g['state'], 'none');
    final isPublic = g['visibility'] == 'public';
    const coverHeight = 74.0;
    const avatarSize = 46.0;
    return Container(
      width: 248,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Tx.surface1,
        borderRadius: BorderRadius.circular(Tx.radiusMd),
        border: Border.all(color: Tx.border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          height: coverHeight + avatarSize / 2 + 3,
          child: Stack(children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: coverHeight,
              child: cover != null
                  ? NetImage(cover)
                  : DecoratedBox(
                      decoration: BoxDecoration(gradient: Tx.brand),
                      child: Align(
                        alignment: const Alignment(.85, 0),
                        child: Icon(CupertinoIcons.person_3_fill, size: 44, color: Colors.white.withAlpha(70)),
                      ),
                    ),
            ),
            Positioned(
              left: 10,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(color: Tx.surface1, shape: BoxShape.circle),
                child: ClipOval(
                  child: avatar != null
                      ? NetImage(avatar, width: avatarSize, height: avatarSize)
                      : Container(
                          width: avatarSize,
                          height: avatarSize,
                          decoration: BoxDecoration(gradient: Tx.brand),
                          child: const Icon(CupertinoIcons.person_3_fill, color: Colors.white, size: 22),
                        ),
                ),
              ),
            ),
            Positioned(
              left: 10 + avatarSize + 14,
              right: 10,
              top: coverHeight + 6,
              child: Row(children: [
                Icon(isPublic ? CupertinoIcons.globe : CupertinoIcons.lock_fill, size: 12, color: Tx.muted),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(plural(asInt(g['members_count']), 'miembro', 'miembros'),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12, weight: FontWeight.w600, color: Tx.muted)),
                ),
              ]),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text(asStr(g['title']), maxLines: 2, overflow: TextOverflow.ellipsis, style: Tx.display(15.5)),
            const SizedBox(height: 2),
            Text(tr('Invitación a un grupo'), style: Tx.body(11.5, color: Tx.subtle)),
            const SizedBox(height: 10),
            if (state == 'member')
              SoftButton(label: tr('Abrir'), icon: CupertinoIcons.chat_bubble_2_fill, expand: true, height: 38, onPressed: () => _join(g))
            else if (state == 'requested')
              SoftButton(label: tr('Solicitud enviada'), icon: CupertinoIcons.clock, expand: true, height: 38, onPressed: () => _join(g))
            else
              GradientButton(label: tr('Unirse'), icon: CupertinoIcons.person_add_solid, height: 38, loading: _joining, onPressed: () => _join(g)),
          ]),
        ),
      ]),
    );
  }

  Future<void> _join(Json g) async {
    if (_joining) return;
    if (g['state'] == 'member') {
      openChat(context, asInt(g['id']));
      return;
    }
    if (g['state'] == 'requested') {
      toast(context, tr('Pediste unirte. Un administrador revisará tu solicitud.'));
      return;
    }
    setState(() => _joining = true);
    try {
      final code = widget.code;
      final data = (await api.post('invites/$code/join')).map;
      final state = asStr(data['state'], 'none');
      GroupInviteCard._cache[code] = {
        ...g,
        'state': state,
        if (state == 'member') 'members_count': asInt(g['members_count']) + 1,
      };
      GroupInviteCard._changes.value++;
      if (!mounted) return;
      toast(context, asStr(data['message'], tr('Listo.')));
      if (state == 'member') openChat(context, asInt(data['conversation_id'], asInt(g['id'])));
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _joining = false);
  }

  @override
  Widget build(BuildContext context) {
    final g = GroupInviteCard._cache[widget.code];
    if (g == null) {
      if (widget.compact && _loading) {
        return Container(
          width: 248,
          height: 196,
          decoration: BoxDecoration(color: Tx.surface1, borderRadius: BorderRadius.circular(Tx.radiusMd)),
          child: const Center(child: CupertinoActivityIndicator()),
        );
      }
      return widget.fallback ?? const SizedBox.shrink();
    }
    if (widget.compact) {
      final small = _compact(g);
      return Padding(
        padding: widget.padding,
        child: widget.interactive
            ? GestureDetector(onTap: () => openGroupInvite(context, widget.code), child: small)
            : IgnorePointer(child: small),
      );
    }
    final cover = asStrOrNull(g['cover_url']);
    final avatar = asStrOrNull(g['avatar_url']);
    final state = asStr(g['state'], 'none');
    final description = asStr(g['description']);
    final isPublic = g['visibility'] == 'public';
    final surface = Tx.surface2;
    const avatarSize = 58.0;
    const coverHeight = 112.0;

    final card = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(Tx.radiusLg),
        border: Border.all(color: Tx.border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: coverHeight + avatarSize / 2 + 4,
          child: Stack(children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: coverHeight,
              child: cover != null
                  ? NetImage(cover, fit: BoxFit.cover)
                  : DecoratedBox(
                      decoration: BoxDecoration(gradient: Tx.brand),
                      child: Align(
                        alignment: const Alignment(.85, -.1),
                        child: Icon(CupertinoIcons.person_3_fill, size: 64, color: Colors.white.withAlpha(70)),
                      ),
                    ),
            ),
            Positioned(
              top: 10,
              right: 10,
              child: TxDark.scope(
                context,
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: Colors.black.withAlpha(140), borderRadius: BorderRadius.circular(12)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(isPublic ? CupertinoIcons.globe : CupertinoIcons.lock_fill, size: 12, color: Colors.white),
                    const SizedBox(width: 5),
                    Text(isPublic ? tr('Grupo público') : tr('Grupo privado'), style: TxDark.body(11.5, weight: FontWeight.w600, color: Colors.white)),
                  ]),
                ),
              ),
            ),
            Positioned(
              left: 12,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(color: surface, shape: BoxShape.circle),
                child: ClipOval(
                  child: avatar != null
                      ? NetImage(avatar, width: avatarSize, height: avatarSize, fit: BoxFit.cover)
                      : Container(
                          width: avatarSize,
                          height: avatarSize,
                          decoration: BoxDecoration(gradient: Tx.brand),
                          child: const Icon(CupertinoIcons.person_3_fill, color: Colors.white, size: 28),
                        ),
                ),
              ),
            ),
            Positioned(
              left: 12 + avatarSize + 16,
              right: 12,
              top: coverHeight + 7,
              child: Row(children: [
                Icon(CupertinoIcons.person_2_fill, size: 15, color: Tx.muted),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(plural(asInt(g['members_count']), 'miembro', 'miembros'),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(13, weight: FontWeight.w600, color: Tx.muted)),
                ),
              ]),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(asStr(g['title']), maxLines: 2, overflow: TextOverflow.ellipsis, style: Tx.display(17, weight: FontWeight.w700)),
            if (description.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(description, maxLines: 2, overflow: TextOverflow.ellipsis, style: Tx.body(13, color: Tx.muted, height: 1.35)),
            ],
            const SizedBox(height: 12),
            if (state == 'member')
              SoftButton(label: tr('Abrir el grupo'), icon: CupertinoIcons.chat_bubble_2_fill, expand: true, height: 44, onPressed: () => _join(g))
            else if (state == 'requested')
              SoftButton(label: tr('Solicitud enviada'), icon: CupertinoIcons.clock, expand: true, height: 44, onPressed: () => _join(g))
            else
              GradientButton(label: tr('Unirse al grupo'), icon: CupertinoIcons.person_add_solid, height: 44, loading: _joining, onPressed: () => _join(g)),
          ]),
        ),
      ]),
    );
    return Padding(
      padding: widget.padding,
      child: widget.interactive
          ? GestureDetector(onTap: () => openGroupInvite(context, widget.code), child: card)
          : IgnorePointer(child: card),
    );
  }
}
