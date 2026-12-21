import 'dart:async';

import 'package:kyy_sosial/models/peer_models.dart';

abstract interface class MediaPickerAdapter {
  Future<String?> pickProfileImagePath();
  Future<({String path, MessageKind kind})?> pickChatMedia();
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

abstract interface class MediaSaverAdapter {
  Future<String?> saveAttachment({
    required String fileName,
    required String sourcePath,
  });
}
