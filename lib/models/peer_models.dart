enum PeerRequestState { idle, outgoingPending, incoming, connected }
enum MessageKind { text, audio, video, file }
enum CallKind { voice, video }
enum CallPhase { idle, ringingIncoming, callingOutgoing, active }
enum CallDirection { incoming, outgoing, missed }

class LocalPeer {
  final String id;
  final String name;
  final String hostIp;
  final int port;
  final int signalDbm;
  final PeerRequestState state;

  const LocalPeer({
    required this.id,
    required this.name,
    required this.hostIp,
    this.port = 53318,
    required this.signalDbm,
    this.state = PeerRequestState.idle,
  });

  LocalPeer copyWith({
    String? hostIp,
    int? port,
    int? signalDbm,
    PeerRequestState? state,
  }) {
    return LocalPeer(
      id: id,
      name: name,
      hostIp: hostIp ?? this.hostIp,
      port: port ?? this.port,
      signalDbm: signalDbm ?? this.signalDbm,
      state: state ?? this.state,
    );
  }
}

class ConnectionRequest {
  final String requestId;
  final LocalPeer peer;
  final bool isIncoming;

  const ConnectionRequest({
    required this.requestId,
    required this.peer,
    required this.isIncoming,
  });
}

class ChatMessage {
  final String id;
  final String sender;
  final String text;
  final String? attachmentName;
  final MessageKind kind;
  final bool isOutgoing;

  const ChatMessage({
    required this.id,
    required this.sender,
    required this.text,
    this.attachmentName,
    this.kind = MessageKind.text,
    required this.isOutgoing,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'sender': sender,
        'text': text,
        'attachmentName': attachmentName,
        'kind': kind.name,
        'isOutgoing': isOutgoing,
      };

  static ChatMessage fromJson(Map<String, dynamic> json) {
    final kindName = json['kind'] as String? ?? MessageKind.text.name;
    return ChatMessage(
      id: (json['id'] as String?) ?? 'msg-0',
      sender: (json['sender'] as String?) ?? 'Peer',
      text: (json['text'] as String?) ?? '',
      attachmentName: json['attachmentName'] as String?,
      kind: MessageKind.values.firstWhere(
        (e) => e.name == kindName,
        orElse: () => MessageKind.text,
      ),
      isOutgoing: (json['isOutgoing'] as bool?) ?? false,
    );
  }
}

class ProfileData {
  final String displayName;
  final String handle;
  final String bio;
  final String? avatarLabel;

  const ProfileData({
    required this.displayName,
    required this.handle,
    required this.bio,
    this.avatarLabel,
  });

  ProfileData copyWith({
    String? displayName,
    String? handle,
    String? bio,
    String? avatarLabel,
    bool clearAvatar = false,
  }) {
    return ProfileData(
      displayName: displayName ?? this.displayName,
      handle: handle ?? this.handle,
      bio: bio ?? this.bio,
      avatarLabel: clearAvatar ? null : (avatarLabel ?? this.avatarLabel),
    );
  }

  Map<String, dynamic> toJson() => {
        'displayName': displayName,
        'handle': handle,
        'bio': bio,
        'avatarLabel': avatarLabel,
      };

  static ProfileData fromJson(Map<String, dynamic> json, ProfileData fallback) {
    return ProfileData(
      displayName: (json['displayName'] as String?) ?? fallback.displayName,
      handle: (json['handle'] as String?) ?? fallback.handle,
      bio: (json['bio'] as String?) ?? fallback.bio,
      avatarLabel: json['avatarLabel'] as String?,
    );
  }
}

class CallSession {
  final CallKind kind;
  final CallPhase phase;
  final LocalPeer peer;
  final bool muted;
  final bool speakerOn;
  final Duration elapsed;

  const CallSession({
    required this.kind,
    required this.phase,
    required this.peer,
    this.muted = false,
    this.speakerOn = true,
    this.elapsed = Duration.zero,
  });

  CallSession copyWith({
    CallPhase? phase,
    bool? muted,
    bool? speakerOn,
    Duration? elapsed,
  }) {
    return CallSession(
      kind: kind,
      phase: phase ?? this.phase,
      peer: peer,
      muted: muted ?? this.muted,
      speakerOn: speakerOn ?? this.speakerOn,
      elapsed: elapsed ?? this.elapsed,
    );
  }
}

class CallLogEntry {
  final String id;
  final LocalPeer peer;
  final CallKind kind;
  final CallDirection direction;
  final Duration duration;
  final DateTime timestamp;

  const CallLogEntry({
    required this.id,
    required this.peer,
    required this.kind,
    required this.direction,
    required this.duration,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'peerId': peer.id,
        'peerName': peer.name,
        'hostIp': peer.hostIp,
        'port': peer.port,
        'signalDbm': peer.signalDbm,
        'kind': kind.name,
        'direction': direction.name,
        'durationMs': duration.inMilliseconds,
        'timestamp': timestamp.toIso8601String(),
      };

  static CallLogEntry fromJson(Map<String, dynamic> json) {
    final kindName = json['kind'] as String? ?? CallKind.voice.name;
    final dirName = json['direction'] as String? ?? CallDirection.incoming.name;
    return CallLogEntry(
      id: (json['id'] as String?) ?? 'call-0',
      peer: LocalPeer(
        id: (json['peerId'] as String?) ?? 'peer-0',
        name: (json['peerName'] as String?) ?? 'Peer',
        hostIp: (json['hostIp'] as String?) ?? '',
        port: (json['port'] as int?) ?? 53318,
        signalDbm: (json['signalDbm'] as int?) ?? -55,
      ),
      kind: CallKind.values.firstWhere(
        (e) => e.name == kindName,
        orElse: () => CallKind.voice,
      ),
      direction: CallDirection.values.firstWhere(
        (e) => e.name == dirName,
        orElse: () => CallDirection.incoming,
      ),
      duration: Duration(milliseconds: (json['durationMs'] as int?) ?? 0),
      timestamp: DateTime.tryParse((json['timestamp'] as String?) ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}
