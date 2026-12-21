import 'dart:async';

import 'package:kyy_sosial/models/peer_models.dart';

enum LanTransportState { idle, scanning, connected }

sealed class LanTransportEvent {
  const LanTransportEvent();
}

class LanPeersUpdated extends LanTransportEvent {
  final List<LocalPeer> peers;
  const LanPeersUpdated(this.peers);
}

class ConnectionRequestReceived extends LanTransportEvent {
  final ConnectionRequest request;
  const ConnectionRequestReceived(this.request);
}

class LanConnectionChanged extends LanTransportEvent {
  final LocalPeer? peer;
  final String? reason;
  const LanConnectionChanged(this.peer, {this.reason});
}

class LanMessageReceived extends LanTransportEvent {
  final ChatMessage message;
  const LanMessageReceived(this.message);
}

class LanTransportError extends LanTransportEvent {
  final String code;
  final String message;
  const LanTransportError(this.code, this.message);
}

abstract interface class WifiLanTransport {
  LanTransportState get state;
  LocalPeer? get connectedPeer;
  List<LocalPeer> get discoveredPeers;
  Stream<LanTransportEvent> get events;

  Future<void> startDiscovery({
    required String serviceType,
    required int port,
    String? deviceId,
    String? deviceName,
  });

  Future<void> stopDiscovery();
  Future<void> connectToPeer(String peerId);
  Future<void> acceptIncomingRequest(String peerId);
  Future<void> declineIncomingRequest(String peerId);
  Future<void> disconnect({String? reason});
  Future<void> sendMessage(String text, {String? attachmentName});
  Future<void> dispose();
}
