import 'package:flutter/cupertino.dart';

import '../core/chat_presence.dart';
import '../core/theme.dart';

/// Icono compacto «enviado / entregado / leído» (estilo mensajería iOS).
class MessageReceiptIcon extends StatelessWidget {
  const MessageReceiptIcon({
    super.key,
    required this.receipt,
    this.size = 14,
    this.color,
    this.muted,
  });

  final OutgoingReceipt receipt;
  final double size;
  final Color? color;
  final Color? muted;

  @override
  Widget build(BuildContext context) {
    if (receipt == OutgoingReceipt.none) return const SizedBox.shrink();
    final fg = color ?? Tx.subtle;
    final dim = muted ?? fg.withAlpha(170);
    switch (receipt) {
      case OutgoingReceipt.sent:
        return Icon(CupertinoIcons.checkmark_alt, size: size, color: dim);
      case OutgoingReceipt.delivered:
        return Icon(CupertinoIcons.checkmark_alt_circle, size: size, color: fg);
      case OutgoingReceipt.read:
        return Icon(CupertinoIcons.checkmark_seal_fill, size: size, color: Tx.accent);
      case OutgoingReceipt.none:
        return const SizedBox.shrink();
    }
  }
}