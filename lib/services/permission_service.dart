import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:kyy_sosial/services/media_and_call_bridge.dart';
import 'package:permission_handler/permission_handler.dart';

class AppPermissionService implements PermissionBridge {
  @override
  Future<void> requestLanPermissions() async {
    if (kIsWeb) return;

    final permissions = <Permission>[
      Permission.notification,
      Permission.microphone,
      Permission.camera,
    ];

    if (Platform.isAndroid) {
      permissions.addAll([
        Permission.nearbyWifiDevices,
        Permission.photos,
        Permission.videos,
        Permission.audio,
        Permission.storage,
      ]);
    } else if (Platform.isIOS) {
      permissions.addAll([
        Permission.photos,
        Permission.localNetwork,
      ]);
    }

    await permissions.request();
  }

  Future<bool> ensureMediaAndFileAccess() async {
    if (kIsWeb) return true;
    final targets = Platform.isAndroid
        ? <Permission>[
            Permission.photos,
            Permission.videos,
            Permission.audio,
            Permission.storage,
          ]
        : <Permission>[
            Permission.photos,
          ];

    final statuses = await targets.request();
    return statuses.values.any(
      (s) => s.isGranted || s.isLimited || s.isProvisional,
    );
  }
}
