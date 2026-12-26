import 'dart:async';

import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Brillo suave que recorre un bloque (skeleton / shimmer TREVIX).
class TxShimmer extends StatefulWidget {
  const TxShimmer({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<TxShimmer> createState() => _TxShimmerState();
}

class _TxShimmerState extends State<TxShimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) {
        final t = _c.value;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment(-1.2 + t * 2.4, 0),
            end: Alignment(-0.2 + t * 2.4, 0),
            colors: [
              Tx.alpha(Tx.surface3, .55),
              Tx.alpha(Tx.surface4, .95),
              Tx.alpha(Tx.purple500, .22),
              Tx.alpha(Tx.surface4, .95),
              Tx.alpha(Tx.surface3, .55),
            ],
            stops: const [0.0, 0.35, 0.5, 0.65, 1.0],
          ).createShader(bounds),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

class _Bone extends StatelessWidget {
  const _Bone({this.width, this.height = 12, this.radius = 8});

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(color: Tx.surface3, borderRadius: BorderRadius.circular(radius)),
    );
  }
}

/// Fila de publicación en carga (feed, perfil, comunidad).
class PostSkeleton extends StatelessWidget {
  const PostSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return TxShimmer(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _Bone(width: 36, height: 36, radius: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _Bone(width: MediaQuery.sizeOf(context).width * .42, height: 12),
                const SizedBox(height: 10),
                const _Bone(width: double.infinity, height: 11),
                const SizedBox(height: 7),
                _Bone(width: MediaQuery.sizeOf(context).width * .58, height: 11),
                const SizedBox(height: 12),
                AspectRatio(
                  aspectRatio: 1.15,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: Tx.surface3, borderRadius: BorderRadius.circular(16)),
                  ),
                ),
                const SizedBox(height: 12),
                const Row(children: [
                  _Bone(width: 22, height: 22, radius: 11),
                  SizedBox(width: 18),
                  _Bone(width: 22, height: 22, radius: 11),
                  SizedBox(width: 18),
                  _Bone(width: 22, height: 22, radius: 11),
                ]),
              ]),
            ),
          ]),
          const SizedBox(height: 14),
          Divider(height: 1, color: Tx.border),
        ]),
      ),
    );
  }
}

class PostSkeletonList extends StatelessWidget {
  const PostSkeletonList({super.key, this.count = 3, this.padding = 8});

  final int count;
  final double padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: padding),
      child: Column(children: [for (var i = 0; i < count; i++) const PostSkeleton()]),
    );
  }
}

/// Fila de chat en la bandeja.
class ChatRowSkeleton extends StatelessWidget {
  const ChatRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return TxShimmer(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          const _Bone(width: 56, height: 56, radius: 28),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: _Bone(width: MediaQuery.sizeOf(context).width * .4, height: 13)),
                const SizedBox(width: 12),
                const _Bone(width: 36, height: 10),
              ]),
              const SizedBox(height: 10),
              _Bone(width: MediaQuery.sizeOf(context).width * .55, height: 11),
            ]),
          ),
        ]),
      ),
    );
  }
}

class ChatSkeletonList extends StatelessWidget {
  const ChatSkeletonList({super.key, this.count = 8});

  final int count;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      itemCount: count,
      itemBuilder: (_, __) => const ChatRowSkeleton(),
    );
  }
}

/// Fila de notificación.
class NotificationRowSkeleton extends StatelessWidget {
  const NotificationRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return TxShimmer(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          const _Bone(width: 48, height: 48, radius: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _Bone(width: MediaQuery.sizeOf(context).width * .72, height: 12),
              const SizedBox(height: 8),
              const _Bone(width: 72, height: 10),
            ]),
          ),
          const SizedBox(width: 10),
          const _Bone(width: 44, height: 44, radius: 10),
        ]),
      ),
    );
  }
}

class NotificationSkeletonList extends StatelessWidget {
  const NotificationSkeletonList({super.key, this.count = 8, this.padding = 8});

  final int count;
  final double padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: padding),
      child: Column(children: [for (var i = 0; i < count; i++) const NotificationRowSkeleton()]),
    );
  }
}

/// Skeleton del arranque: el feed y «De tus comunidades» lo muestran solo los primeros 3 s tras abrir la app.
final ValueNotifier<bool> launchSkeleton = ValueNotifier(true);
bool _launchSkeletonStarted = false;

void startLaunchSkeleton() {
  if (_launchSkeletonStarted) return;
  _launchSkeletonStarted = true;
  Timer(const Duration(seconds: 3), () => launchSkeleton.value = false);
}

/// Carrusel «De tus comunidades» en carga.
class CommunityRailSkeleton extends StatelessWidget {
  const CommunityRailSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    Widget card() => Container(
          width: 268,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Tx.surface1,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Tx.border),
          ),
          child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              _Bone(width: 34, height: 34, radius: 10),
              SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _Bone(width: 120, height: 12),
                  SizedBox(height: 6),
                  _Bone(width: 64, height: 9),
                ]),
              ),
            ]),
            SizedBox(height: 14),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _Bone(width: 72, height: 72, radius: 12),
              SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _Bone(width: 110, height: 11),
                  SizedBox(height: 10),
                  _Bone(width: double.infinity, height: 10),
                  SizedBox(height: 6),
                  _Bone(width: 120, height: 10),
                ]),
              ),
            ]),
            Spacer(),
            Row(children: [
              _Bone(width: 40, height: 12),
              SizedBox(width: 12),
              _Bone(width: 40, height: 12),
              Spacer(),
              _Bone(width: 50, height: 12),
            ]),
          ]),
        );

    return TxShimmer(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: Row(children: [
            _Bone(width: 32, height: 32, radius: 10),
            SizedBox(width: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _Bone(width: 150, height: 13),
              SizedBox(height: 6),
              _Bone(width: 210, height: 10),
            ]),
          ]),
        ),
        SizedBox(
          height: 228,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
            itemCount: 3,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, __) => card(),
          ),
        ),
      ]),
    );
  }
}

/// Persona en carga dentro de una fila horizontal (bajo el buscador de chats).
class PersonBubbleSkeleton extends StatelessWidget {
  const PersonBubbleSkeleton({super.key, this.avatar = 58, this.width = 82});

  final double avatar;
  final double width;

  @override
  Widget build(BuildContext context) {
    return TxShimmer(
      child: SizedBox(
        width: width,
        child: Column(children: [
          _Bone(width: avatar, height: avatar, radius: avatar / 2),
          const SizedBox(height: 9),
          const _Bone(width: 46, height: 9),
        ]),
      ),
    );
  }
}
