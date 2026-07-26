/// MediaPermissions — requests the runtime permissions needed to scan the
/// device's local music library.
///
/// Design rationale:
/// - Android 13+ (API 33) split the old blanket READ_EXTERNAL_STORAGE grant
///   into scoped media permissions (READ_MEDIA_AUDIO, READ_MEDIA_IMAGES).
///   permission_handler's `Permission.audio` / `Permission.photos` map to
///   the correct underlying platform permission for whatever API level the
///   device is running, falling back to `Permission.storage` on Android 12
///   and below automatically.
/// - This app previously declared storage permissions in the manifest but
///   never actually requested them at runtime and never called any
///   Android-side indexer, so the library stayed empty and no system
///   permission dialog ever appeared.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

/// Result of a permission check/request.
enum MediaPermissionResult {
  granted,
  denied,
  permanentlyDenied,
  notApplicable, // e.g. desktop platforms that don't need this
}

class MediaPermissions {
  /// Whether this platform needs a runtime permission prompt at all.
  static bool get platformRequiresPermission {
    if (kIsWeb) return false;
    return Platform.isAndroid || Platform.isIOS;
  }

  /// Check current status without prompting the user.
  static Future<MediaPermissionResult> currentStatus() async {
    if (!platformRequiresPermission) return MediaPermissionResult.notApplicable;

    final audioStatus = await Permission.audio.status;
    if (audioStatus.isGranted) return MediaPermissionResult.granted;
    if (audioStatus.isPermanentlyDenied) return MediaPermissionResult.permanentlyDenied;
    return MediaPermissionResult.denied;
  }

  /// Prompt the user for audio-library access (and, best-effort, image
  /// access so embedded/folder cover art can be resolved). Returns the
  /// resulting status.
  static Future<MediaPermissionResult> request() async {
    if (!platformRequiresPermission) return MediaPermissionResult.notApplicable;

    final statuses = await [
      Permission.audio,
      Permission.photos,
    ].request();

    final audioStatus = statuses[Permission.audio] ?? PermissionStatus.denied;

    if (audioStatus.isGranted) return MediaPermissionResult.granted;
    if (audioStatus.isPermanentlyDenied) return MediaPermissionResult.permanentlyDenied;
    return MediaPermissionResult.denied;
  }

  /// Open the app's system settings page, used after a permanent denial.
  static Future<void> openSettings() => openAppSettings();
}
