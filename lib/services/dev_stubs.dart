import 'dart:async';

import 'package:kyy_sosial/models/peer_models.dart';
import 'package:kyy_sosial/services/media_and_call_bridge.dart';
import 'package:kyy_sosial/services/wifi_lan_transport.dart';

class StubWifiLanTransport implements WifiLanTransport {
  final StreamController<LanTransportEvent> _events =
      StreamController<LanTransportEvent>.broadcast();

  LanTransportState _state = LanTransportState.idle;
  LocalPeer? _connectedPeer;
  List<LocalPeer> _peers = const [
    LocalPeer(
      id: 'peer-1',
      name: 'Rara-iPhone',
      hostIp: '192.168.1.24',
      signalDbm: -48,
      state: PeerRequestState.incoming,
    ),
    LocalPeer(
      id: 'peer-2',
      name: 'Studio-Pad',
      hostIp: '192.168.1.41',
      signalDbm: -61,
      state: PeerRequestState.idle,
    ),
  ];

  @override
  LanTransportState get state => _state;

  @override
  LocalPeer? get connectedPeer => _connectedPeer;

  @override
  List<LocalPeer> get discoveredPeers => List.unmodifiable(_peers);

  @override
  Stream<LanTransportEvent> get events => _events.stream;

  @override
  Future<void> startDiscovery({
    required String serviceType,
    required int port,
  }) async {
    _state = LanTransportState.scanning;
    _events.add(LanPeersUpdated(_peers));
  }

  @override
  Future<void> stopDiscovery() async {
    if (_state == LanTransportState.scanning) {
      _state = LanTransportState.idle;
    }
  }

  @override
  Future<void> connectToPeer(String peerId) async {
    LocalPeer? target;
    for (final p in _peers) {
      if (p.id == peerId) {
        target = p;
        break;
      }
    }
    if (target == null) return;

    _peers = _peers
        .map(
          (p) => p.id == peerId
              ? p.copyWith(state: PeerRequestState.outgoingPending)
              : p,
        )
        .toList();
    _events.add(LanPeersUpdated(_peers));
    _events.add(
      ConnectionRequestReceived(
        ConnectionRequest(
          requestId: 'req-$peerId',
          peer: target.copyWith(state: PeerRequestState.incoming),
          isIncoming: true,
        ),
      ),
    );
  }

  @override
  Future<void> acceptIncomingRequest(String peerId) async {
    LocalPeer? target;
    for (final p in _peers) {
      if (p.id == peerId) {
        target = p;
        break;
      }
    }
    if (target == null) return;

    _connectedPeer = target.copyWith(state: PeerRequestState.connected);
    _peers = _peers
        .map(
          (p) => p.id == peerId
              ? p.copyWith(state: PeerRequestState.connected)
              : p.copyWith(state: PeerRequestState.idle),
        )
        .toList();
    _state = LanTransportState.connected;
    _events.add(LanPeersUpdated(_peers));
    _events.add(LanConnectionChanged(_connectedPeer));
  }

  @override
  Future<void> declineIncomingRequest(String peerId) async {
    _peers = _peers
        .map(
          (p) => p.id == peerId ? p.copyWith(state: PeerRequestState.idle) : p,
        )
        .toList();
    if (_connectedPeer?.id == peerId) {
      await disconnect(reason: 'Permintaan ditolak');
      return;
    }
    _events.add(LanPeersUpdated(_peers));
  }

  @override
  Future<void> disconnect({String? reason}) async {
    final prev = _connectedPeer;
    _connectedPeer = null;
    _peers = _peers.map((p) => p.copyWith(state: PeerRequestState.idle)).toList();
    _state = LanTransportState.idle;
    _events.add(LanPeersUpdated(_peers));
    if (prev != null) {
      _events.add(LanConnectionChanged(null, reason: reason));
    }
  }

  @override
  Future<void> sendMessage(String text, {String? attachmentName}) async {}

  @override
  Future<void> dispose() async {
    await _events.close();
  }
}

class StubMediaPicker implements MediaPickerAdapter {
  @override
  Future<String?> pickProfileImagePath() async => '/tmp/kyy_avatar.png';

  @override
  Future<({String path, MessageKind kind})?> pickChatMedia() async =>
      (path: '/tmp/kyy_clip.mp4', kind: MessageKind.video);
}

class StubVoiceRecorder implements VoiceRecorderAdapter {
  @override
  Future<void> startRecording() async {}

  @override
  Future<({String path, Duration duration})?> stopRecording() async =>
      (path: '/tmp/kyy_voice.m4a', duration: const Duration(seconds: 4));
}

class StubLanCallAdapter implements LanCallAdapter {
  final StreamController<CallSession?> _controller =
      StreamController<CallSession?>.broadcast();
  CallSession? _current;

  @override
  Stream<CallSession?> get callStream => _controller.stream;

  @override
  Future<void> startCall(LocalPeer peer, CallKind kind) async {
    _current = CallSession(kind: kind, phase: CallPhase.active, peer: peer);
    _controller.add(_current);
  }

  @override
  Future<void> acceptCall() async {
    if (_current == null) return;
    _current = _current!.copyWith(phase: CallPhase.active);
    _controller.add(_current);
  }

  @override
  Future<void> rejectOrEndCall() async {
    _current = null;
    _controller.add(null);
  }

  @override
  Future<void> toggleMute() async {
    if (_current == null) return;
    _current = _current!.copyWith(muted: !_current!.muted);
    _controller.add(_current);
  }

  @override
  Future<void> toggleSpeaker() async {
    if (_current == null) return;
    _current = _current!.copyWith(speakerOn: !_current!.speakerOn);
    _controller.add(_current);
  }
}
