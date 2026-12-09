import 'package:flutter/foundation.dart';

/// Application logging that stays quiet in release builds.
void appLog(String message, {int? wrapWidth}) {
  if (!kDebugMode) return;
  debugPrint(message, wrapWidth: wrapWidth);
}
