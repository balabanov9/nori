import 'package:flutter/foundation.dart';

/// Automatic December-only festive mode for Nori.
/// Activates on December 1 and turns off automatically on January 1.
class FestiveSeason {
  FestiveSeason._();

  @visibleForTesting
  static bool? debugOverride;

  static bool isDecember([DateTime? now]) {
    if (debugOverride != null) return debugOverride!;
    return (now ?? DateTime.now()).month == DateTime.december;
  }
}
