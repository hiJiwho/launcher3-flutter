import 'dart:io' show Platform, Process;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/launcher_item.dart';

/// Platform abstraction communicating with Android Java [LauncherBridge]
/// for app discovery/launch and OS URL handlers across Android/macOS/Windows.
class PlatformLauncherService {
  PlatformLauncherService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('com.launcher3.flutter/bridge');

  final MethodChannel _channel;

  bool get isAndroidPlatform => !kIsWeb && Platform.isAndroid;

  /// Fetches installed launchable apps on Android or returns curated
  /// starter web/desktop shortcuts on macOS and Windows.
  Future<List<LauncherItem>> getInstalledApps() async {
    if (isAndroidPlatform) {
      try {
        final rawApps = await _channel.invokeListMethod<dynamic>('getInstalledApps');
        if (rawApps != null && rawApps.isNotEmpty) {
          var tempId = -1000;
          return rawApps.map((entry) {
            final map = Map<String, dynamic>.from(entry as Map);
            final packageName = (map['packageName'] ?? '') as String;
            final title = (map['title'] ?? packageName) as String;
            final iconBase64 = map['iconBase64'] as String?;
            return LauncherItem(
              id: tempId--,
              title: title,
              itemType: AospFavorites.itemTypeApplication,
              packageName: packageName,
              iconBase64: iconBase64,
              iconData: Icons.android,
            );
          }).toList();
        }
      } on PlatformException {
        // Fallback below.
      } on MissingPluginException {
        // Expected in widget tests without Android host.
      }
    }

    return defaultStarterApps();
  }

  /// Launches a [LauncherItem] (Android native app or website URL).
  Future<bool> launchItem(LauncherItem item) async {
    if (item.url != null && item.url!.isNotEmpty) {
      return openUrl(item.url!);
    }

    if (isAndroidPlatform &&
        item.packageName != null &&
        item.packageName!.isNotEmpty) {
      try {
        final launched = await _channel.invokeMethod<bool>(
          'launchApp',
          {'packageName': item.packageName},
        );
        return launched ?? false;
      } on PlatformException {
        return false;
      } on MissingPluginException {
        return false;
      }
    }

    return false;
  }

  /// Opens a website URL using Android Intent or macOS/Windows shell openers.
  Future<bool> openUrl(String url) async {
    final normalized = normalizeUrl(url);
    if (normalized.isEmpty) {
      return false;
    }

    if (isAndroidPlatform) {
      try {
        final opened = await _channel.invokeMethod<bool>(
          'openUrl',
          {'url': normalized},
        );
        return opened ?? false;
      } on PlatformException {
        return false;
      } on MissingPluginException {
        return false;
      }
    }

    try {
      if (!kIsWeb && Platform.isMacOS) {
        final result = await Process.run('open', [normalized]);
        return result.exitCode == 0;
      }
      if (!kIsWeb && Platform.isWindows) {
        final result = await Process.run('cmd', ['/c', 'start', '', normalized]);
        return result.exitCode == 0;
      }
      if (!kIsWeb && Platform.isLinux) {
        final result = await Process.run('xdg-open', [normalized]);
        return result.exitCode == 0;
      }
    } catch (_) {
      return false;
    }
    return false;
  }

  static String normalizeUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    return 'https://$trimmed';
  }

  static List<LauncherItem> defaultStarterApps() {
    return const [
      LauncherItem(
        id: -1,
        title: 'Google',
        itemType: AospFavorites.itemTypeDeepShortcut,
        url: 'https://www.google.com',
        iconData: Icons.search,
        colorValue: 0xFF4285F4,
      ),
      LauncherItem(
        id: -2,
        title: 'YouTube',
        itemType: AospFavorites.itemTypeDeepShortcut,
        url: 'https://www.youtube.com',
        iconData: Icons.play_circle_fill,
        colorValue: 0xFFFF0000,
      ),
      LauncherItem(
        id: -3,
        title: 'GitHub',
        itemType: AospFavorites.itemTypeDeepShortcut,
        url: 'https://github.com',
        iconData: Icons.code,
        colorValue: 0xFF6E5494,
      ),
      LauncherItem(
        id: -4,
        title: 'Calendar',
        itemType: AospFavorites.itemTypeDeepShortcut,
        url: 'https://calendar.google.com',
        iconData: Icons.calendar_today,
        colorValue: 0xFF0F9D58,
      ),
      LauncherItem(
        id: -5,
        title: 'Gmail',
        itemType: AospFavorites.itemTypeDeepShortcut,
        url: 'https://mail.google.com',
        iconData: Icons.mail,
        colorValue: 0xFFEA4335,
      ),
      LauncherItem(
        id: -6,
        title: 'Maps',
        itemType: AospFavorites.itemTypeDeepShortcut,
        url: 'https://maps.google.com',
        iconData: Icons.map,
        colorValue: 0xFF34A853,
      ),
    ];
  }
}
