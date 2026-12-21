import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:kyy_sosial/models/peer_models.dart';
import 'package:kyy_sosial/services/lan_protocol.dart';
import 'package:kyy_sosial/services/wifi_lan_transport.dart';

abstract interface class NativeServiceBrowserBridge {
  Future<void> startBrowse({required String serviceType, required int port});
  Future<void> stopBrowse();
  Stream<List<LocalPeer>> get peersStream;
}

typedef SignalingCallback = Future<void> Function(LanEnvelope envelope);

class SocketLanTransport implements WifiLanTransport {
  final NativeServiceBrowserBridge? _nsdBridge;
  final String localDeviceId;
  final String localDeviceName;
  final int localPort;

  final StreamController<LanTransportEvent> _events =
      StreamController<LanTransportEvent>.broadcast();

  final Set<String> _localIps = <String>{};
  LanTransportState _state = LanTransportState.idle;
  LocalPeer? _connectedPeer;
  List<LocalPeer> _peers = const [];

  ServerSocket? _serverSocket;
  Socket? _activeSocket;
  StreamSubscription<List<LocalPeer>>? _nsdSub;
  SignalingCallback? onCallSignaling;

  SocketLanTransport({
    NativeServiceBrowserBridge? nsdBridge,
    required this.localDeviceId,
    this.localDeviceName = 'KYY-Device',
    this.localPort = 45454,
  }) : _nsdBridge = nsdBridge;

  @override
  LanTransportState get state => _state;

  @override
  LocalPeer? get connectedPeer => _connectedPeer;

  @override
  List<LocalPeer> get discoveredPeers => List.unmodifiable(_peers);

  @override
  Stream<LanTransportEvent> get events => _events.stream;

  Future<void> _refreshLocalIps() async {
    _localIps.clear();
    final interfaces =
        await NetworkInterface.list(type: InternetAddressType.IPv4);
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        if (!addr.isLoopback) _localIps.add(addr.address);
      }
    }
  }

  bool _isSelfPeer(LocalPeer peer) {
    if (peer.id == localDeviceId) return true;
    if (peer.hostIp.isNotEmpty && _localIps.contains(peer.hostIp)) return true;
    return false;
  }

  @override
  Future<void> startDiscovery({
    required String serviceType,
    required int port,
  }) async {
    _state = LanTransportState.scanning;
    await _refreshLocalIps();
    try {
      _serverSocket ??= await ServerSocket.bind(
        InternetAddress.anyIPv4,
        port,
        shared: true,
      );
      _serverSocket!.listen(_attachSocket);

      if (_nsdBridge != null) {
        _nsdSub ??= _nsdBridge.peersStream.listen((peers) {
          _peers = peers.where((p) => !_isSelfPeer(p)).toList();
          _events.add(LanPeersUpdated(_peers));
        });
        await _nsdBridge.startBrowse(serviceType: serviceType, port: port);
      }
    } on SocketException catch (e) {
      _state = LanTransportState.error;
      _events.add(LanTransportError('SOCKET_BIND_FAILED', e.message));
    }
  }

  void _attachSocket(Socket socket) {
    final remoteIp = socket.remoteAddress.address;
    socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
      (line) {
        final env = LanEnvelope.tryDecode(line);
        if (env == null) return;
        unawaited(_handleEnvelope(socket, remoteIp, env));
      },
      onDone: () {
        if (_activeSocket == socket) {
          unawaited(disconnect(reason: 'Socket ditutup peer'));
        }
      },
      onError: (Object err) =>
          _events.add(LanTransportError('SOCKET_IO', err.toString())),
    );
  }

  Future<void> _handleEnvelope(
    Socket socket,
    String remoteIp,
    LanEnvelope env,
  ) async {
    switch (env.type) {
      case LanMessageType.connectRequest:
        final fromId = env.payload['deviceId'] as String?;
        if (fromId == localDeviceId || _localIps.contains(remoteIp)) {
          await socket.close();
          return;
        }
        final peerName = (env.payload['name'] as String?) ?? 'Peer-$remoteIp';
        final port = (env.payload['port'] as int?) ?? localPort;
        final reqId = (env.payload['requestId'] as String?) ?? 'req-$remoteIp';
        final peer = LocalPeer(
          id: fromId ?? 'lan-$remoteIp',
          name: peerName,
          hostIp: remoteIp,
          port: port,
          signalDbm: -50,
          state: PeerRequestState.incoming,
        );
        _activeSocket = socket;
        _peers = [peer, ..._peers.where((p) => p.hostIp != remoteIp)];
        _events.add(LanPeersUpdated(_peers));
        _events.add(
          ConnectionRequestReceived(
            ConnectionRequest(requestId: reqId, peer: peer, isIncoming: true),
          ),
        );

      case LanMessageType.connectAccept:
        final existing = _peers.where((p) => p.hostIp == remoteIp).firstOrNull;
        final peer = (existing ??
                LocalPeer(
                  id: (env.payload['deviceId'] as String?) ?? 'lan-$remoteIp',
                  name: (env.payload['name'] as String?) ?? 'Peer-$remoteIp',
                  hostIp: remoteIp,
                  port: localPort,
                  signalDbm: -50,
                ))
            .copyWith(state: PeerRequestState.connected);
        _activeSocket = socket;
        _connectedPeer = peer;
        _state = LanTransportState.connected;
        _peers = _peers
            .map((p) => p.hostIp == remoteIp
                ? peer
                : p.copyWith(state: PeerRequestState.idle))
            .toList();
        _events.add(LanPeersUpdated(_peers));
        _events.add(LanConnectionChanged(_connectedPeer));

      case LanMessageType.connectDecline:
        await socket.close();
        _activeSocket = null;
        _peers = _peers
            .map((p) => p.hostIp == remoteIp
                ? p.copyWith(state: PeerRequestState.idle)
                : p)
            .toList();
        _events.add(LanPeersUpdated(_peers));
        _events.add(
          const LanTransportError('DECLINED', 'Permintaan koneksi ditolak peer'),
        );

      case LanMessageType.disconnect:
        await disconnect(reason: 'Diputus peer');

      case LanMessageType.chat:
        final msg = ChatMessage(
          id: (env.payload['id'] as String?) ??
              'rx-${DateTime.now().millisecondsSinceEpoch}',
          sender: (env.payload['sender'] as String?) ?? 'Peer',
          text: (env.payload['text'] as String?) ?? '',
          attachmentName: env.payload['attachmentName'] as String?,
          isOutgoing: false,
        );
        _events.add(LanMessageReceived(msg));

      case LanMessageType.callOffer:
      case LanMessageType.callAnswer:
      case LanMessageType.callIce:
      case LanMessageType.callEnd:
        await onCallSignaling?.call(env);
    }
  }

  Future<void> sendEnvelope(LanEnvelope env) async {
    final socket = _activeSocket;
    if (socket == null) return;
    socket.writeln(env.encode());
    await socket.flush();
  }

  @override
  Future<void> connectToPeer(String peerId) async {
    await _refreshLocalIps();
    final peer = _peers.where((p) => p.id == peerId).firstOrNull;
    if (peer == null || peer.hostIp.isEmpty || _isSelfPeer(peer)) {
      _events.add(
        const LanTransportError(
          'INVALID_PEER',
          'Peer tidak valid atau merupakan perangkat sendiri',
        ),
      );
      return;
    }
    try {
      final socket = await Socket.connect(
        peer.hostIp,
        peer.port,
        timeout: const Duration(seconds: 5),
      );
      _activeSocket = socket;
      _attachSocket(socket);
      _peers = _peers
          .map((p) => p.id == peerId
              ? p.copyWith(state: PeerRequestState.outgoingPending)
              : p)
          .toList();
      _events.add(LanPeersUpdated(_peers));
      await sendEnvelope(
        LanEnvelope(
          type: LanMessageType.connectRequest,
          payload: {
            'requestId': 'req-${DateTime.now().millisecondsSinceEpoch}',
            'deviceId': localDeviceId,
            'name': localDeviceName,
            'port': localPort,
          },
        ),
      );
    } on SocketException catch (e) {
      _state = LanTransportState.error;
      _events.add(LanTransportError('CONNECT_FAILED', e.message));
    }
  }

  @override
  Future<void> acceptIncomingRequest(String peerId) async {
    final peer = _peers.where((p) => p.id == peerId).firstOrNull;
    if (peer == null) return;
    await sendEnvelope(
      LanEnvelope(
        type: LanMessageType.connectAccept,
        payload: {'deviceId': localDeviceId, 'name': localDeviceName},
      ),
    );
    _connectedPeer = peer.copyWith(state: PeerRequestState.connected);
    _state = LanTransportState.connected;
    _peers = _peers
        .map((p) => p.id == peerId
            ? p.copyWith(state: PeerRequestState.connected)
            : p.copyWith(state: PeerRequestState.idle))
        .toList();
    _events.add(LanPeersUpdated(_peers));
    _events.add(LanConnectionChanged(_connectedPeer));
  }

  @override
  Future<void> declineIncomingRequest(String peerId) async {
    await sendEnvelope(
      const LanEnvelope(type: LanMessageType.connectDecline, payload: {}),
    );
    await _activeSocket?.close();
    _activeSocket = null;
    _peers = _peers
        .map((p) => p.id == peerId ? p.copyWith(state: PeerRequestState.idle) : p)
        .toList();
    _events.add(LanPeersUpdated(_peers));
  }

  @override
  Future<void> disconnect({String? reason}) async {
    await sendEnvelope(
      const LanEnvelope(type: LanMessageType.disconnect, payload: {}),
    );
    await _activeSocket?.close();
    _activeSocket = null;
    final prev = _connectedPeer;
    _connectedPeer = null;
    _peers = _peers.map((p) => p.copyWith(state: PeerRequestState.idle)).toList();
    _state = _peers.isEmpty ? LanTransportState.idle : LanTransportState.scanning;
    _events.add(LanPeersUpdated(_peers));
    if (prev != null) {
      _events.add(LanConnectionChanged(null, reason: reason));
    }
  }

  @override
  Future<void> sendMessage(String text, {String? attachmentName}) async {
    if (_activeSocket == null || _connectedPeer == null) return;
    await sendEnvelope(
      LanEnvelope(
        type: LanMessageType.chat,
        payload: {
          'id': 'tx-${DateTime.now().millisecondsSinceEpoch}',
          'sender': localDeviceName,
          'text': text,
          'attachmentName': attachmentName,
        },
      ),
    );
  }

  @override
  Future<void> stopDiscovery() async {
    await _nsdSub?.cancel();
    _nsdSub = null;
    await _nsdBridge?.stopBrowse();
    await _serverSocket?.close();
    _serverSocket = null;
    if (_state == LanTransportState.scanning) _state = LanTransportState.idle;
  }

  @override
  Future<void> dispose() async {
    await disconnect(reason: 'Dispose');
    await stopDiscovery();
    await _events.close();
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
