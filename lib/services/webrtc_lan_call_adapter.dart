import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:kyy_sosial/models/peer_models.dart';
import 'package:kyy_sosial/services/lan_protocol.dart';
import 'package:kyy_sosial/services/media_and_call_bridge.dart';
import 'package:kyy_sosial/services/socket_lan_transport.dart';

class WebRtcLanCallAdapter implements LanCallAdapter {
  final SocketLanTransport _transport;
  final StreamController<CallSession?> _controller =
      StreamController<CallSession?>.broadcast();

  RTCPeerConnection? _pc;
  MediaStream? _localStream;
  CallSession? _current;
  Timer? _callTimer;
  final List<RTCIceCandidate> _pendingCandidates = <RTCIceCandidate>[];
  bool _remoteDescriptionSet = false;

  WebRtcLanCallAdapter(this._transport) {
    _transport.onCallSignaling = handleSignaling;
  }

  @override
  Stream<CallSession?> get callStream => _controller.stream;

  Future<void> _ensurePeerConnection(LocalPeer peer, CallKind kind) async {
    if (_pc != null) return;

    final pc = await createPeerConnection({
      'iceServers': >[],
    });

    _localStream = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': kind == CallKind.video
          ? {'facingMode': 'user', 'width': 640, 'height': 480}
          : false,
    });

    for (final track in _localStream!.getTracks()) {
      await pc.addTrack(track, _localStream!);
    }

    pc.onIceCandidate = (RTCIceCandidate candidate) {
      unawaited(
        _transport.sendEnvelope(
          LanEnvelope(
            type: LanMessageType.callIce,
            payload: {
              'candidate': candidate.candidate,
              'sdpMid': candidate.sdpMid,
              'sdpMLineIndex': candidate.sdpMLineIndex,
            },
          ),
        ),
      );
    };

    _pc = pc;
  }

  @override
  Future<void> startCall(LocalPeer peer, CallKind kind) async {
    await _ensurePeerConnection(peer, kind);
    _current = CallSession(
      kind: kind,
      phase: CallPhase.callingOutgoing,
      peer: peer,
    );
    _controller.add(_current);

    final offer = await _pc!.createOffer();
    await _pc!.setLocalDescription(offer);
    await _transport.sendEnvelope(
      LanEnvelope(
        type: LanMessageType.callOffer,
        payload: {'sdp': offer.sdp, 'type': offer.type, 'kind': kind.name},
      ),
    );
  }

  @override
  Future<void> acceptCall() async {
    final current = _current;
    if (current == null || _pc == null) return;

    final answer = await _pc!.createAnswer();
    await _pc!.setLocalDescription(answer);
    await _transport.sendEnvelope(
      LanEnvelope(
        type: LanMessageType.callAnswer,
        payload: {'sdp': answer.sdp, 'type': answer.type},
      ),
    );
    _activateSession();
  }

  void _activateSession() {
    final current = _current;
    if (current == null) return;
    _current = current.copyWith(phase: CallPhase.active);
    _controller.add(_current);
    _callTimer?.cancel();
    _callTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final active = _current;
      if (active == null || active.phase != CallPhase.active) return;
      _current = active.copyWith(
        elapsed: active.elapsed + const Duration(seconds: 1),
      );
      _controller.add(_current);
    });
  }

  Future<void> handleSignaling(LanEnvelope env) async {
    final peer = _transport.connectedPeer;
    if (peer == null) return;

    switch (env.type) {
      case LanMessageType.callOffer:
        final kindName = env.payload['kind'] as String? ?? CallKind.voice.name;
        final kind = CallKind.values.firstWhere(
          (e) => e.name == kindName,
          orElse: () => CallKind.voice,
        );
        await _ensurePeerConnection(peer, kind);
        final desc = RTCSessionDescription(
          env.payload['sdp'] as String? ?? '',
          env.payload['type'] as String? ?? 'offer',
        );
        await _pc!.setRemoteDescription(desc);
        _remoteDescriptionSet = true;
        await _flushPendingCandidates();
        _current = CallSession(
          kind: kind,
          phase: CallPhase.ringingIncoming,
          peer: peer,
        );
        _controller.add(_current);

      case LanMessageType.callAnswer:
        if (_pc == null) return;
        final desc = RTCSessionDescription(
          env.payload['sdp'] as String? ?? '',
          env.payload['type'] as String? ?? 'answer',
        );
        await _pc!.setRemoteDescription(desc);
        _remoteDescriptionSet = true;
        await _flushPendingCandidates();
        _activateSession();

      case LanMessageType.callIce:
        final candidate = RTCIceCandidate(
          env.payload['candidate'] as String?,
          env.payload['sdpMid'] as String?,
          env.payload['sdpMLineIndex'] as int?,
        );
        if (_remoteDescriptionSet && _pc != null) {
          await _pc!.addCandidate(candidate);
        } else {
          _pendingCandidates.add(candidate);
        }

      case LanMessageType.callEnd:
        await rejectOrEndCall();
    }
  }

  Future<void> _flushPendingCandidates() async {
    if (_pc == null) return;
    for (final c in _pendingCandidates) {
      await _pc!.addCandidate(c);
    }
    _pendingCandidates.clear();
  }

  @override
  Future<void> rejectOrEndCall() async {
    await _transport.sendEnvelope(
      const LanEnvelope(type: LanMessageType.callEnd, payload: {}),
    );
    _callTimer?.cancel();
    _remoteDescriptionSet = false;
    _pendingCandidates.clear();
    for (final track
        in _localStream?.getTracks() ?? const <MediaStreamTrack>[]) {
      await track.stop();
    }
    await _localStream?.dispose();
    _localStream = null;
    await _pc?.close();
    _pc = null;
    _current = null;
    _controller.add(null);
  }

  @override
  Future<void> toggleMute() async {
    final current = _current;
    if (current == null) return;
    final nextMuted = !current.muted;
    for (final track
        in _localStream?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      track.enabled = !nextMuted;
    }
    _current = current.copyWith(muted: nextMuted);
    _controller.add(_current);
  }

  @override
  Future<void> toggleSpeaker() async {
    final current = _current;
    if (current == null) return;
    final nextSpeaker = !current.speakerOn;
    await Helper.setSpeakerphoneOn(nextSpeaker);
    _current = current.copyWith(speakerOn: nextSpeaker);
    _controller.add(_current);
  }
}
