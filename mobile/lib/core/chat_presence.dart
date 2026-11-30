/// Presencia en chats directos: el servidor marca «en línea» en una ventana corta;
/// el cliente solo confía si [lastSeenAt] encaja con esa ventana (evita activos falsos tras un poll).
class ChatPresence {
  ChatPresence._();

  static const onlineWindow = Duration(seconds: 75);

  static bool looksOnline({required bool isGroup, required bool available, DateTime? lastSeenAt}) {
    if (isGroup || !available || lastSeenAt == null) return false;
    final seen = lastSeenAt.toUtc();
    return DateTime.now().toUtc().difference(seen) <= onlineWindow;
  }

  /// El servidor ya aplica privacidad y ventana de presencia; si marca en línea, confiar.
  /// Sin bandera del servidor, inferir solo con [lastSeenAt] reciente.
  static bool resolveOnline({
    required bool isGroup,
    required bool available,
    required bool serverOnline,
    DateTime? lastSeenAt,
  }) {
    if (isGroup || !available) return false;
    if (serverOnline) return true;
    return looksOnline(isGroup: isGroup, available: available, lastSeenAt: lastSeenAt);
  }
}

/// Estado de confirmación del último mensaje propio en chats 1:1.
enum OutgoingReceipt { none, sent, delivered, read }

OutgoingReceipt outgoingReceiptFor({
  required bool isGroup,
  required bool lastMessageMine,
  required int lastMessageId,
  required int partnerLastReadId,
  required int partnerLastDeliveredId,
}) {
  if (isGroup || !lastMessageMine || lastMessageId <= 0) return OutgoingReceipt.none;
  if (partnerLastReadId >= lastMessageId) return OutgoingReceipt.read;
  if (partnerLastDeliveredId >= lastMessageId) return OutgoingReceipt.delivered;
  return OutgoingReceipt.sent;
}