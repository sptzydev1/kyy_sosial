import 'package:kyy_sosial/models/peer_models.dart';

abstract interface class LocalStorage {
  Future<ProfileData?> loadProfile();
  Future<void> saveProfile(ProfileData profile);

  Future<List<ChatMessage>> loadMessages();
  Future<void> saveMessages(List<ChatMessage> messages);

  Future<List<CallLogEntry>> loadCallLogs();
  Future<void> saveCallLogs(List<CallLogEntry> logs);
}

class InMemoryLocalStorage implements LocalStorage {
  ProfileData? _profile;
  List<ChatMessage> _messages = const [];
  List<CallLogEntry> _callLogs = const [];

  @override
  Future<ProfileData?> loadProfile() async => _profile;

  @override
  Future<void> saveProfile(ProfileData profile) async {
    _profile = profile;
  }

  @override
  Future<List<ChatMessage>> loadMessages() async => List.unmodifiable(_messages);

  @override
  Future<void> saveMessages(List<ChatMessage> messages) async {
    _messages = List<ChatMessage>.from(messages);
  }

  @override
  Future<List<CallLogEntry>> loadCallLogs() async => List.unmodifiable(_callLogs);

  @override
  Future<void> saveCallLogs(List<CallLogEntry> logs) async {
    _callLogs = List<CallLogEntry>.from(logs);
  }
}
