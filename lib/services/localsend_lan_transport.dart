import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:kyy_sosial/models/peer_models.dart';
import 'package:kyy_sosial/services/wifi_lan_transport.dart';

class LocalSendLanTransport implements WifiLanTransport {
  static const int defaultDiscoveryPort = 53317;
  static const int defaultHttpPort = 53318;
  static const String multicastGroup = '224.0.0.167';

  final int discoveryPort;
  final int httpPort;
  final String? pinCode;
  final bool autoAcceptTrusted;

  final StreamController<LanTransportEvent> _events =
      StreamController<LanTransportEvent>.broadcast();

  final Map<String, LocalPeer> _peersById = <String, LocalPeer>{};
  final Set<String> _trustedPeerIds = <String>{};

  RawDatagramSocket? _udpSocket;
  HttpServer? _httpServer;
  Timer? _announceTimer;
  HttpClient? _httpClient;

  LanTransportState _state = LanTransportState.idle;
  LocalPeer? _connectedPeer;
  String? _activeSessionId;
  String _deviceId = 'kyy-${Random().nextInt(999999)}';
  String _deviceName = Platform.isIOS ? 'KYY-iOS' : 'KYY-Android';
  String _localIp = '0.0.0.0';
  bool _disposed = false;

  LocalSendLanTransport({
    this.discoveryPort = defaultDiscoveryPort,
    this.httpPort = defaultHttpPort,
    this.pinCode,
    this.autoAcceptTrusted = false,
  });

  @override
  LanTransportState get state => _state;

  @override
  LocalPeer? get connectedPeer => _connectedPeer;

  @override
  List<LocalPeer> get discoveredPeers => List.unmodifiable(_peersById.values);

  @override
  Stream<LanTransportEvent> get events => _events.stream;

  void _emitEvent(LanTransportEvent event) {
    if (_disposed || _events.isClosed) return;
    _events.add(event);
  }

  @override
  Future<void> startDiscovery({
    required String serviceType,
    required int port,
    String? deviceId,
    String? deviceName,
  }) async {
    if (_disposed) return;

    if (deviceId != null && deviceId.trim().isNotEmpty) {
      _deviceId = deviceId.trim();
    }
    if (deviceName != null && deviceName.trim().isNotEmpty) {
      _deviceName = deviceName.trim();
    }

    _localIp = await _detectLocalIpv4() ?? '127.0.0.1';
    _state = LanTransportState.scanning;

    try {
      await _startHttpServer();
    } catch (e) {
      _emitEvent(LanTransportError('HTTP_BIND', e.toString()));
    }

    try {
      await _startUdpMulticast();
    } catch (e) {
      _emitEvent(LanTransportError('UDP_BIND', e.toString()));
    }

    await _broadcastAnnounce();
    unawaited(_scanSubnetFallback());

    _announceTimer?.cancel();
    _announceTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      unawaited(_broadcastAnnounce());
    });

    _emitPeers();
  }

  @override
  Future<void> stopDiscovery() async {
    _announceTimer?.cancel();
    _announceTimer = null;
    _udpSocket?.close();
    _udpSocket = null;
    if (_connectedPeer == null) {
      await _httpServer?.close(force: true);
      _httpServer = null;
      _state = LanTransportState.idle;
    }
  }

  Future<void> _startHttpServer() async {
    if (_httpServer != null) return;
    final server = await HttpServer.bind(
      InternetAddress.anyIPv4,
      httpPort,
      shared: true,
    );
    _httpServer = server;

    unawaited(() async {
      try {
        await for (final request in server) {
          unawaited(_handleHttpRequest(request));
        }
      } catch (_) {}
    }());
  }

  Future<void> _handleHttpRequest(HttpRequest request) async {
    final path = request.uri.path;
    try {
      if (request.method == 'GET' && path == '/api/localsend/v2/info') {
        await _writeJson(request, 200, {
          'alias': _deviceName,
          'deviceId': _deviceId,
          'port': httpPort,
          'protocol': 'http',
          'pinRequired': (pinCode ?? '').isNotEmpty,
        });
        return;
      }

      if (request.method == 'POST' && path == '/api/localsend/v2/register') {
        final body = await _readJsonBody(request);
        final peer = _peerFromPayload(
          body,
          request.connectionInfo?.remoteAddress.address,
        );
        if (peer != null && peer.id != _deviceId) {
          _upsertPeer(peer);
          _emitPeers();
        }
        await _writeJson(request, 200, {
          'alias': _deviceName,
          'deviceId': _deviceId,
          'port': httpPort,
        });
        return;
      }

      if (request.method == 'POST' && path == '/api/kyysosial/v1/handshake') {
        final body = await _readJsonBody(request);
        final providedPin = (body['pin'] as String?) ?? '';
        if ((pinCode ?? '').isNotEmpty && providedPin != pinCode) {
          await _writeJson(request, 401, {'error': 'INVALID_PIN'});
          return;
        }

        final peer = _peerFromPayload(
          body,
          request.connectionInfo?.remoteAddress.address,
        );
        final requestId = (body['requestId'] as String?) ??
            'req-${DateTime.now().millisecondsSinceEpoch}';
        if (peer == null) {
          await _writeJson(request, 400, {'error': 'INVALID_PEER'});
          return;
        }

        _upsertPeer(peer.copyWith(state: PeerRequestState.incoming));
        _emitPeers();

        if (autoAcceptTrusted && _trustedPeerIds.contains(peer.id)) {
          await acceptIncomingRequest(peer.id);
          await _writeJson(request, 200, {
            'status': 'accepted',
            'sessionId': _activeSessionId,
          });
          return;
        }

        _emitEvent(
          ConnectionRequestReceived(
            ConnectionRequest(
              requestId: requestId,
              peer: peer,
              isIncoming: true,
            ),
          ),
        );
        await _writeJson(request, 200, {
          'status': 'pending',
          'requestId': requestId,
        });
        return;
      }

      if (request.method == 'POST' && path == '/api/kyysosial/v1/message') {
        final body = await _readJsonBody(request);
        final sender =
            (body['sender'] as String?) ?? _connectedPeer?.name ?? 'Peer LAN';
        final text = (body['text'] as String?) ?? '';
        final attachmentName = body['attachmentName'] as String?;
        final kindName = (body['kind'] as String?) ?? MessageKind.text.name;
        final kind = MessageKind.values.firstWhere(
          (e) => e.name == kindName,
          orElse: () => MessageKind.text,
        );

        _emitEvent(
          LanMessageReceived(
            ChatMessage(
              id: 'rx-${DateTime.now().microsecondsSinceEpoch}',
              sender: sender,
              text: text,
              attachmentName: attachmentName,
              kind: kind,
              isOutgoing: false,
            ),
          ),
        );
        await _writeJson(request, 200, {'ok': true});
        return;
      }

      if (request.method == 'POST' && path == '/api/kyysosial/v1/disconnect') {
        final body = await _readJsonBody(request);
        final reason = (body['reason'] as String?) ?? 'Terputus dari peer';
        await _clearConnection(reason: reason, notifyRemote: false);
        await _writeJson(request, 200, {'ok': true});
        return;
      }

      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
    } catch (e) {
      try {
        request.response.statusCode = HttpStatus.internalServerError;
        await request.response.close();
      } catch (_) {}
      _emitEvent(LanTransportError('HTTP_SERVER', e.toString()));
    }
  }

  Future<void> _startUdpMulticast() async {
    if (_udpSocket != null) return;
    final socket = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      discoveryPort,
      reuseAddress: true,
      reusePort: !Platform.isWindows,
    );
    socket.broadcastEnabled = true;
    socket.multicastLoopback = false;

    try {
      socket.joinMulticast(InternetAddress(multicastGroup));
    } catch (_) {
      // Fallback ke broadcast & subnet scan jika multicast diblokir.
    }

    socket.listen((event) {
      if (event != RawSocketEvent.read || _disposed) return;
      final datagram = socket.receive();
      if (datagram == null) return;
      try {
        final decoded = jsonDecode(utf8.decode(datagram.data));
        if (decoded is! Map<String, dynamic>) return;
        final peer = _peerFromPayload(decoded, datagram.address.address);
        if (peer == null || peer.id == _deviceId) return;
        _upsertPeer(peer);
        _emitPeers();
      } catch (_) {}
    });

    _udpSocket = socket;
  }

  Future<void> _broadcastAnnounce() async {
    final socket = _udpSocket;
    if (socket == null || _disposed) return;
    final payload = utf8.encode(
      jsonEncode({
        'deviceId': _deviceId,
        'alias': _deviceName,
        'ip': _localIp,
        'port': httpPort,
        'protocol': 'http',
      }),
    );

    try {
      socket.send(payload, InternetAddress(multicastGroup), discoveryPort);
    } catch (_) {}

    final broadcastIp = _subnetBroadcast(_localIp);
    if (broadcastIp != null) {
      try {
        socket.send(payload, InternetAddress(broadcastIp), discoveryPort);
      } catch (_) {}
    }
  }

  Future<void> _scanSubnetFallback() async {
    final parts = _localIp.split('.');
    if (parts.length != 4) return;
    final prefix = '${parts[0]}.${parts[1]}.${parts[2]}';
    final selfLast = int.tryParse(parts[3]) ?? -1;

    final client = _ensureHttpClient();
    const batchSize = 32;

    for (var start = 1; start < 255; start += batchSize) {
      if (_disposed || _state == LanTransportState.idle) break;
      final futures = <Future<void>>[];
      final end = min(254, start + batchSize - 1);

      for (var host = start; host <= end; host++) {
        if (host == selfLast) continue;
        final ip = '$prefix.$host';
        futures.add(_probePeerInfo(client, ip));
      }
      await Future.wait(futures);
    }
  }

  Future<void> _probePeerInfo(HttpClient client, String ip) async {
    try {
      final req = await client
          .getUrl(Uri.parse('http://$ip:$httpPort/api/localsend/v2/info'))
          .timeout(const Duration(milliseconds: 350));
      final res = await req.close().timeout(const Duration(milliseconds: 350));
      if (res.statusCode != 200) return;
      final raw = await res.transform(utf8.decoder).join();
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      final peer = _peerFromPayload(decoded, ip);
      if (peer == null || peer.id == _deviceId) return;
      _upsertPeer(peer);
      _emitPeers();
    } catch (_) {}
  }

  @override
  Future<void> connectToPeer(String peerId, {String? pin}) async {
    final peer = _peersById[peerId];
    if (peer == null || _disposed) return;

    _upsertPeer(peer.copyWith(state: PeerRequestState.outgoingPending));
    _emitPeers();

    try {
      final client = _ensureHttpClient();
      final req = await client
          .postUrl(
            Uri.parse(
              'http://${peer.hostIp}:${peer.port}/api/kyysosial/v1/handshake',
            ),
          )
          .timeout(const Duration(seconds: 4));
      req.headers.contentType = ContentType.json;
      req.write(
        jsonEncode({
          'requestId': 'req-${DateTime.now().millisecondsSinceEpoch}',
          'deviceId': _deviceId,
          'alias': _deviceName,
          'ip': _localIp,
          'port': httpPort,
          'pin': pin ?? pinCode ?? '',
        }),
      );
      final res = await req.close().timeout(const Duration(seconds: 4));
      final raw = await res.transform(utf8.decoder).join();
      if (res.statusCode == 401) {
        _upsertPeer(peer.copyWith(state: PeerRequestState.idle));
        _emitPeers();
        _emitEvent(
          const LanTransportError('PIN_REQUIRED', 'PIN LAN tidak sesuai'),
        );
        return;
      }
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(raw);
        if (decoded is Map && decoded['status'] == 'accepted') {
          _trustedPeerIds.add(peer.id);
          _connectedPeer = peer.copyWith(state: PeerRequestState.connected);
          _activeSessionId =
              decoded['sessionId'] as String? ?? 'sess-${peer.id}';
          _state = LanTransportState.connected;
          _upsertPeer(_connectedPeer!);
          _emitPeers();
          _emitEvent(LanConnectionChanged(_connectedPeer));
        }
      }
    } catch (e) {
      _upsertPeer(peer.copyWith(state: PeerRequestState.idle));
      _emitPeers();
      _emitEvent(LanTransportError('HANDSHAKE_ERR', e.toString()));
    }
  }

  @override
  Future<void> acceptIncomingRequest(String peerId) async {
    final peer = _peersById[peerId];
    if (peer == null || _disposed) return;

    _trustedPeerIds.add(peerId);
    _activeSessionId = 'sess-${DateTime.now().millisecondsSinceEpoch}';
    _connectedPeer = peer.copyWith(state: PeerRequestState.connected);
    _state = LanTransportState.connected;

    for (final key in _peersById.keys.toList()) {
      final current = _peersById[key]!;
      _peersById[key] = current.copyWith(
        state: key == peerId ? PeerRequestState.connected : PeerRequestState.idle,
      );
    }

    _emitPeers();
    _emitEvent(LanConnectionChanged(_connectedPeer));
  }

  @override
  Future<void> declineIncomingRequest(String peerId) async {
    final peer = _peersById[peerId];
    if (peer != null) {
      _upsertPeer(peer.copyWith(state: PeerRequestState.idle));
      _emitPeers();
    }
    if (_connectedPeer?.id == peerId) {
      await disconnect(reason: 'Permintaan ditolak');
    }
  }

  @override
  Future<void> disconnect({String? reason}) async {
    await _clearConnection(
      reason: reason ?? 'Diputus pengguna',
      notifyRemote: true,
    );
  }

  Future<void> _clearConnection({
    required String reason,
    required bool notifyRemote,
  }) async {
    final prev = _connectedPeer;
    if (notifyRemote && prev != null) {
      try {
        final client = _ensureHttpClient();
        final req = await client
            .postUrl(
              Uri.parse(
                'http://${prev.hostIp}:${prev.port}/api/kyysosial/v1/disconnect',
              ),
            )
            .timeout(const Duration(seconds: 2));
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode({'deviceId': _deviceId, 'reason': reason}));
        final res = await req.close().timeout(const Duration(seconds: 2));
        await res.drain<void>();
      } catch (_) {}
    }

    _connectedPeer = null;
    _activeSessionId = null;
    _state =
        _udpSocket != null ? LanTransportState.scanning : LanTransportState.idle;

    for (final key in _peersById.keys.toList()) {
      _peersById[key] = _peersById[key]!.copyWith(state: PeerRequestState.idle);
    }

    _emitPeers();
    if (prev != null) {
      _emitEvent(LanConnectionChanged(null, reason: reason));
    }
  }

  @override
  Future<void> sendMessage(String text, {String? attachmentName}) async {
    final peer = _connectedPeer;
    if (peer == null || _disposed) return;

    try {
      final client = _ensureHttpClient();
      final req = await client
          .postUrl(
            Uri.parse(
              'http://${peer.hostIp}:${peer.port}/api/kyysosial/v1/message',
            ),
          )
          .timeout(const Duration(seconds: 5));
      req.headers.contentType = ContentType.json;
      req.write(
        jsonEncode({
          'sessionId': _activeSessionId,
          'sender': _deviceName,
          'text': text,
          'attachmentName': attachmentName,
          'kind': attachmentName != null
              ? MessageKind.file.name
              : MessageKind.text.name,
        }),
      );
      final res = await req.close().timeout(const Duration(seconds: 5));
      await res.drain<void>();
    } catch (e) {
      _emitEvent(LanTransportError('SEND_ERR', e.toString()));
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _clearConnection(reason: 'Aplikasi ditutup', notifyRemote: false);
    await stopDiscovery();
    _httpClient?.close(force: true);
    _httpClient = null;
    if (!_events.isClosed) {
      await _events.close();
    }
  }

  HttpClient _ensureHttpClient() {
    final existing = _httpClient;
    if (existing != null) return existing;
    final client = HttpClient()
      ..connectionTimeout = const Duration(milliseconds: 600);
    _httpClient = client;
    return client;
  }

  LocalPeer? _peerFromPayload(Map<dynamic, dynamic> map, String? fallbackIp) {
    final id = (map['deviceId'] as String?) ?? (map['id'] as String?) ?? '';
    final alias =
        (map['alias'] as String?) ?? (map['name'] as String?) ?? 'Perangkat LAN';
    final ip =
        (map['ip'] as String?) ?? (map['hostIp'] as String?) ?? fallbackIp ?? '';
    final port = (map['port'] as int?) ?? httpPort;
    if (ip.isEmpty) return null;

    return LocalPeer(
      id: id.isEmpty ? '$ip:$port' : id,
      name: alias,
      hostIp: ip,
      port: port,
      signalDbm: (map['signalDbm'] as int?) ?? -50,
    );
  }

  void _upsertPeer(LocalPeer peer) {
    final existing = _peersById[peer.id];
    final nextState = _connectedPeer?.id == peer.id
        ? PeerRequestState.connected
        : (existing?.state ?? peer.state);
    _peersById[peer.id] = peer.copyWith(state: nextState);
  }

  void _emitPeers() {
    _emitEvent(
      LanPeersUpdated(List<LocalPeer>.unmodifiable(_peersById.values)),
    );
  }

  Future> _readJsonBody(HttpRequest request) async {
    final raw = await utf8.decoder.bind(request).join();
    if (raw.trim().isEmpty) return <String, dynamic>{};
    final decoded = jsonDecode(raw);
    return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
  }

  Future<void> _writeJson(
    HttpRequest request,
    int status,
    Map<String, dynamic> data,
  ) async {
    request.response.statusCode = status;
    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode(data));
    await request.response.close();
  }

  Future<String?> _detectLocalIpv4() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        if (!addr.isLoopback) return addr.address;
      }
    }
    return null;
  }

  String? _subnetBroadcast(String ip) {
    final parts = ip.split('.');
    if (parts.length != 4) return null;
    return '${parts[0]}.${parts[1]}.${parts[2]}.255';
  }
}
