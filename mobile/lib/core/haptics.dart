import 'package:flutter/services.dart';

/// Vibración corta de TREVIX. No se dispara en bucle: cada gesto llama una vez.
abstract final class TxHaptic {
  static void tap() => HapticFeedback.selectionClick();

  static void light() => HapticFeedback.lightImpact();

  static void like() => HapticFeedback.lightImpact();

  static void comment() => HapticFeedback.selectionClick();

  static void message() => HapticFeedback.lightImpact();

  static void story() => HapticFeedback.selectionClick();

  static void music() => HapticFeedback.selectionClick();

  static void loaded() => HapticFeedback.selectionClick();
}
