import 'package:flutter/cupertino.dart';

import '../core/chat_presence.dart';
import '../core/theme.dart';
import '../models/models.dart';
import 'common.dart';

/// Indicador junto al último mensaje propio en la bandeja: enviado/entregado o foto de quien leyó (1:1).
class MessageReceiptIcon extends StatelessWidget {
  const MessageReceiptIcon({
    super.key,
    required this.receipt,
    this.partner,
    this.size = 14,
    this.color,
    this.muted,
  });

  final OutgoingReceipt receipt;
  final User? partner;
  final double size;
  final Color? color;
  final Color? muted;

  @override
  Widget build(BuildContext context) {
    if (receipt == OutgoingReceipt.none) return const SizedBox.shrink();
    if (receipt == OutgoingReceipt.read && partner != null) {
      return Avatar(user: partner!, size: size.clamp(14, 18));
    }
    final fg = color ?? Tx.subtle;
    final dim = muted ?? fg.withAlpha(170);
    switch (receipt) {
      case OutgoingReceipt.sent:
        return Icon(CupertinoIcons.checkmark_alt, size: size, color: dim);
      case OutgoingReceipt.delivered:
        return Icon(CupertinoIcons.checkmark_alt_circle, size: size, color: fg);
      case OutgoingReceipt.read:
        return Icon(CupertinoIcons.checkmark_alt_circle, size: size, color: fg);
      case OutgoingReceipt.none:
        return const SizedBox.shrink();
    }
  }
}