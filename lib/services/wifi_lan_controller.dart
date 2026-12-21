import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kyy_sosial/models/peer_models.dart';
import 'package:kyy_sosial/services/local_storage.dart';
import 'package:kyy_sosial/services/media_and_call_bridge.dart';
import 'package:kyy_sosial/services/wifi_lan_transport.dart';

class WifiLanController extends ChangeNotifier {
  final WifiLanTransport _transport;
  final LocalStorage? _storage;
  final NotificationBridge? _notifications;
  final PermissionBridge? _permissions;
  StreamSubscription<LanTransportEvent>? _sub;

  bool _isScanning = false;
  bool _hasScannedOnce = false;
  String _deviceId = 'kyy-device';
  String _deviceName = 'KYY-Device';
  LocalPeer? _connectedPeer;
  List<LocalPeer> _peers = const [];
  List<ChatMessage> _messages = [];
  String? _lastError;

  WifiLanController(
    this._transport, {
    LocalStorage? storage,
    NotificationBridge? notifications,
    PermissionBridge? permissions,
    String deviceId = 'kyy-device',
    String deviceName = 'KYY-Device',
  })  : _storage = storage,
        _notifications = notifications,
        _permissions = permissions,
        _deviceId = deviceId,
        _deviceName = deviceName {
    _peers = _transport.discoveredPeers;
    _connectedPeer = _transport.connectedPeer;
    _sub = _transport.events.listen(_onEvent);
    unawaited(hydrate());
  }

  bool get isScanning => _isScanning;
  bool get hasScannedOnce => _hasScannedOnce;
  LocalPeer? get connectedPeer => _connectedPeer;
  List<LocalPeer> get peers => List.unmodifiable(_peers);
  List<ChatMessage> get messages => List.unmodifiable(_messages);
  String? get lastError => _lastError;

  void updateLocalIdentity({
    required String deviceId,
    required String deviceName,
  }) {
    _deviceId = deviceId;
    _deviceName = deviceName;
  }

  Future<void> hydrate() async {
    final saved = await _storage?.loadMessages();
    if (saved == null || saved.isEmpty) return;
    _messages = List<ChatMessage>.from(saved);
    notifyListeners();
  }

  void _onEvent(LanTransportEvent event) {
    switch (event) {
      case LanPeersUpdated(:final peers):
        _peers = peers;
      case ConnectionRequestReceived(:final request):
        unawaited(
          _notifications?.showIncomingRequest(
            peerName: request.peer.name,
            hostIp: request.peer.hostIp,
          ),
        );
      case LanConnectionChanged(:final peer, :final reason):
        _connectedPeer = peer;
        if (peer != null) {
          _messages.add(
            ChatMessage(
              id: 'sys-${_messages.length + 1}',
              sender: 'LAN',
              text: 'Terhubung ke ${peer.name} (${peer.hostIp})',
              isOutgoing: false,
            ),
          );
          unawaited(_storage?.saveMessages(_messages));
        } else if (reason != null) {
          _messages.add(
            ChatMessage(
              id: 'sys-${_messages.length + 1}',
              sender: 'LAN',
              text: 'Koneksi terputus: $reason',
              isOutgoing: false,
            ),
          );
          unawaited(_storage?.saveMessages(_messages));
        }
      case LanMessageReceived(:final message):
        _messages.add(message);
        unawaited(_storage?.saveMessages(_messages));
        unawaited(
          _notifications?.showIncomingMessage(
            sender: message.sender,
            preview: message.attachmentName ?? message.text,
          ),
        );
      case LanTransportError(:final code, :final message):
        _lastError = '$code: $message';
    }
    notifyListeners();
  }

  Future<void> scanPeers() async {
    _isScanning = true;
    _hasScannedOnce = true;
    _lastError = null;
    notifyListeners();
    try {
      await _permissions?.requestLanPermissions();
      await _transport.startDiscovery(
        serviceType: '_kyysosial._tcp.',
        port: 53318,
        deviceId: _deviceId,
        deviceName: _deviceName,
      );
    } finally {
      _isScanning = false;
      notifyListeners();
    }
  }

  Future<void> requestConnection(String peerId) =>
      _transport.connectToPeer(peerId);

  Future<void> acceptRequest(String peerId) =>
      _transport.acceptIncomingRequest(peerId);

  Future<void> declineRequest(String peerId) =>
      _transport.declineIncomingRequest(peerId);

  Future<void> disconnect() =>
      _transport.disconnect(reason: 'Diputus pengguna');

  Future<void> sendMessage(
    String text, {
    String? attachmentName,
    MessageKind kind = MessageKind.text,
  }) async {
    final peer = _connectedPeer;
    final trimmed = text.trim();
    if (peer == null || (trimmed.isEmpty && attachmentName == null)) return;

    _messages.add(
      ChatMessage(
        id: 'msg-${_messages.length + 1}',
        sender: 'Saya',
        text: trimmed.isEmpty ? (attachmentName ?? 'Mengirim berkas') : trimmed,
        attachmentName: attachmentName,
        kind: kind,
        isOutgoing: true,
      ),
    );
    notifyListeners();
    unawaited(_storage?.saveMessages(_messages));
    await _transport.sendMessage(trimmed, attachmentName: attachmentName);
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    unawaited(_transport.dispose());
    super.dispose();
  }
}
