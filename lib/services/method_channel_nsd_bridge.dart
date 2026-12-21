import 'dart:async';

import 'package:flutter/services.dart';
import 'package:kyy_sosial/models/peer_models.dart';
import 'package:kyy_sosial/services/socket_lan_transport.dart';

class MethodChannelNativeServiceBrowserBridge
    implements NativeServiceBrowserBridge {
  static const MethodChannel _methodChannel =
      MethodChannel('kyy_sosial/lan_nsd');
  static const EventChannel _eventChannel =
      EventChannel('kyy_sosial/lan_nsd_events');

  final StreamController<List<LocalPeer>> _peersController =
      StreamController<List<LocalPeer>>.broadcast();

  StreamSubscription<dynamic>? _nativeSub;

  @override
  Stream<List<LocalPeer>> get peersStream => _peersController.stream;

  @override
  Future<void> startBrowse({
    required String serviceType,
    required int port,
    String deviceId = '',
    String deviceName = 'KYY-Device',
  }) async {
    _nativeSub ??= _eventChannel.receiveBroadcastStream().listen(
      (dynamic event) {
        if (event is! List<dynamic>) return;
        final parsed = <LocalPeer>[];
        for (final item in event) {
          if (item is! Map<dynamic, dynamic>) continue;
          final hostIp = (item['hostIp'] as String?) ?? '';
          if (hostIp.isEmpty) continue;
          parsed.add(
            LocalPeer(
              id: (item['id'] as String?) ?? 'nsd-$hostIp',
              name: (item['name'] as String?) ?? 'Peer-$hostIp',
              hostIp: hostIp,
              port: (item['port'] as int?) ?? port,
              signalDbm: (item['signalDbm'] as int?) ?? -55,
              state: PeerRequestState.idle,
            ),
          );
        }
        _peersController.add(parsed);
      },
      onError: (Object error, StackTrace stackTrace) {
        _peersController.addError(error, stackTrace);
      },
    );

    await _methodChannel.invokeMethod<void>('startDiscoveryAndAdvertise', {
      'serviceType': serviceType,
      'port': port,
      'deviceId': deviceId,
      'deviceName': deviceName,
    });
  }

  @override
  Future<void> stopBrowse() async {
    try {
      await _methodChannel.invokeMethod<void>('stopDiscoveryAndAdvertise');
    } finally {
      await _nativeSub?.cancel();
      _nativeSub = null;
    }
  }
}
