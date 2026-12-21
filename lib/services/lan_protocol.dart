import 'dart:convert';

abstract final class LanMessageType {
  static const connectRequest = 'connect_request';
  static const connectAccept = 'connect_accept';
  static const connectDecline = 'connect_decline';
  static const disconnect = 'disconnect';
  static const chat = 'chat';
  static const callOffer = 'call_offer';
  static const callAnswer = 'call_answer';
  static const callIce = 'call_ice';
  static const callEnd = 'call_end';
}

class LanEnvelope {
  final String type;
  final Map<String, dynamic> payload;

  const LanEnvelope({required this.type, required this.payload});

  String encode() => jsonEncode({'type': type, 'payload': payload});

  static LanEnvelope? tryDecode(String line) {
    try {
      final raw = jsonDecode(line);
      if (raw is! Map<String, dynamic>) return null;
      final type = raw['type'] as String?;
      final payload = raw['payload'];
      if (type == null || payload is! Map<String, dynamic>) return null;
      return LanEnvelope(type: type, payload: payload);
    } on FormatException {
      return null;
    }
  }
}
