import 'dart:convert';
import 'dart:io';

import 'package:kyy_sosial/models/peer_models.dart';
import 'package:kyy_sosial/services/local_storage.dart';

typedef DirectoryProvider = Future<Directory> Function();

class JsonFileStorage implements LocalStorage {
  final DirectoryProvider _directoryProvider;
  final ProfileData _defaultProfile;

  JsonFileStorage({
    required DirectoryProvider directoryProvider,
    ProfileData defaultProfile = const ProfileData(
      displayName: 'ikyy',
      handle: '@kyy_sosial',
      bio: 'Offline LAN ready',
    ),
  })  : _directoryProvider = directoryProvider,
        _defaultProfile = defaultProfile;

  Future<File> _file(String name) async {
    final dir = await _directoryProvider();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return File('${dir.path}${Platform.pathSeparator}$name');
  }

  Future<void> _writeJsonAtomic(File target, Object payload) async {
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsString(jsonEncode(payload), flush: true);
    if (await target.exists()) {
      await tmp.rename(target.path);
    } else {
      await tmp.copy(target.path);
      await tmp.delete();
    }
  }

  @override
  Future<ProfileData?> loadProfile() async {
    final file = await _file('profile.json');
    if (!await file.exists()) return null;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      return ProfileData.fromJson(decoded, _defaultProfile);
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> saveProfile(ProfileData profile) async {
    final file = await _file('profile.json');
    await _writeJsonAtomic(file, profile.toJson());
  }

  @override
  Future<List<ChatMessage>> loadMessages() async {
    final file = await _file('chat_history.json');
    if (!await file.exists()) return const [];
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List<dynamic>) return const [];
      return decoded
          .where((item) => item is Map<String, dynamic>)
          .cast>()
          .map(ChatMessage.fromJson)
          .toList(growable: false);
    } on FormatException {
      return const [];
    }
  }

  @override
  Future<void> saveMessages(List<ChatMessage> messages) async {
    final file = await _file('chat_history.json');
    await _writeJsonAtomic(
      file,
      messages.map((m) => m.toJson()).toList(growable: false),
    );
  }

  @override
  Future<List<CallLogEntry>> loadCallLogs() async {
    final file = await _file('call_logs.json');
    if (!await file.exists()) return const [];
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List<dynamic>) return const [];
      return decoded
          .where((item) => item is Map<String, dynamic>)
          .cast>()
          .map(CallLogEntry.fromJson)
          .toList(growable: false);
    } on FormatException {
      return const [];
    }
  }

  @override
  Future<void> saveCallLogs(List<CallLogEntry> logs) async {
    final file = await _file('call_logs.json');
    await _writeJsonAtomic(
      file,
      logs.map((e) => e.toJson()).toList(growable: false),
    );
  }
}
