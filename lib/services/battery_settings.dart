import 'package:flutter/services.dart';

/// Battery optimisation, the Play-policy-safe way.
///
/// Klaro does not declare REQUEST_IGNORE_BATTERY_OPTIMIZATIONS: Google Play
/// only allows it for a few app types, and an expense tracker is not one.
/// Instead it reads the current state (no permission needed) and, if the
/// phone may stop Klaro in the background, opens the battery settings so the
/// user can choose. Implemented in MainActivity.kt.
class BatterySettings {
  BatterySettings._();

  static const _channel = MethodChannel('klaro/battery');

  /// True when the phone lets Klaro run in the background unrestricted.
  /// False if that can't be determined (it is only a hint, never a blocker).
  static Future<bool> isIgnoringOptimizations() async {
    try {
      return await _channel.invokeMethod<bool>('isIgnoring') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Opens the phone's battery-optimisation list. Returns false if no
  /// settings screen could be opened.
  static Future<bool> openSettings() async {
    try {
      return await _channel.invokeMethod<bool>('openSettings') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
