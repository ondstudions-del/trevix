/// Presencia en chats directos: manda el estado del servidor, que ya aplica privacidad y la ventana de presencia.
class ChatPresence {
  ChatPresence._();

  /// Cada cuánto la app avisa que sigue abierta.
  static const heartbeat = Duration(seconds: 15);

  static bool resolveOnline({
    required bool isGroup,
    required bool available,
    required bool serverOnline,
  }) =>
      !isGroup && available && serverOnline;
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