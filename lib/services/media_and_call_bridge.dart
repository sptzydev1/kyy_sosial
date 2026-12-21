import 'dart:async';

import 'package:kyy_sosial/models/peer_models.dart';

abstract interface class PermissionBridge {
  Future<void> requestLanPermissions();
}

abstract interface class NotificationBridge {
  Future<void> showIncomingRequest({
    required String peerName,
    required String hostIp,
  });
  Future<void> showIncomingMessage({
    required String sender,
    required String preview,
  });
}

abstract interface class MediaPickerAdapter {
  Future<String?> pickProfileImagePath();
  Future<({String path, String name, MessageKind kind})?> pickChatFileOrMedia();
}

abstract interface class VoiceRecorderAdapter {
  Future<void> startRecording();
  Future<({String path, Duration duration})?> stopRecording();
}

abstract interface class LanCallAdapter {
  Stream<CallSession?> get callStream;
  Future<void> startCall(LocalPeer peer, CallKind kind);
  Future<void> acceptCall();
  Future<void> rejectOrEndCall();
  Future<void> toggleMute();
  Future<void> toggleSpeaker();
}
