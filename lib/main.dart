import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:kyy_sosial/models/peer_models.dart';
import 'package:kyy_sosial/screens/about_screen.dart';
import 'package:kyy_sosial/screens/obrolan_screen.dart';
import 'package:kyy_sosial/screens/profile_screen.dart';
import 'package:kyy_sosial/screens/scan_screen.dart';
import 'package:kyy_sosial/screens/splash_screen.dart';
import 'package:kyy_sosial/services/color_compat.dart';
import 'package:kyy_sosial/services/dev_stubs.dart';
import 'package:kyy_sosial/services/local_storage.dart';
import 'package:kyy_sosial/services/localsend_lan_transport.dart';
import 'package:kyy_sosial/services/media_and_call_bridge.dart';
import 'package:kyy_sosial/services/wifi_lan_controller.dart';
import 'package:kyy_sosial/services/wifi_lan_transport.dart';

void main() {
  runApp(const KyySosialApp());
}

class KyySosialApp extends StatelessWidget {
  final bool showSplash;
  final WifiLanTransport? transport;
  final LocalStorage? storage;
  final MediaPickerAdapter? mediaPicker;
  final VoiceRecorderAdapter? recorder;
  final LanCallAdapter? callAdapter;
  final NotificationBridge? notifications;
  final PermissionBridge? permissions;

  const KyySosialApp({
    super.key,
    this.showSplash = false,
    this.transport,
    this.storage,
    this.mediaPicker,
    this.recorder,
    this.callAdapter,
    this.notifications,
    this.permissions,
  });

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF111315);
    final resolvedTransport = transport ??
        (kIsWeb ? StubWifiLanTransport() : LocalSendLanTransport());

    final shell = KyyShell(
      transport: resolvedTransport,
      storage: storage ?? InMemoryLocalStorage(),
      mediaPicker: mediaPicker ?? StubMediaPicker(),
      recorder: recorder ?? StubVoiceRecorder(),
      callAdapter: callAdapter ?? StubLanCallAdapter(),
      notifications: notifications,
      permissions: permissions,
    );

    return MaterialApp(
      title: 'KYY-SOSIAL',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF6F7F9),
      ),
      home: showSplash ? SplashScreen(next: shell) : shell,
    );
  }
}

class KyyShell extends StatefulWidget {
  final WifiLanTransport transport;
  final LocalStorage storage;
  final MediaPickerAdapter mediaPicker;
  final VoiceRecorderAdapter recorder;
  final LanCallAdapter callAdapter;
  final NotificationBridge? notifications;
  final PermissionBridge? permissions;

  const KyyShell({
    super.key,
    required this.transport,
    required this.storage,
    required this.mediaPicker,
    required this.recorder,
    required this.callAdapter,
    this.notifications,
    this.permissions,
  });

  @override
  State<KyyShell> createState() => _KyyShellState();
}

class _KyyShellState extends State<KyyShell> {
  late final WifiLanController _controller;
  StreamSubscription<LanTransportEvent>? _eventSub;
  StreamSubscription<CallSession?>? _callLogSub;

  ProfileData _profile = const ProfileData(
    displayName: 'ikyy',
    handle: '@kyy_sosial',
    bio: 'Offline LAN ready',
  );
  List<CallLogEntry> _callLogs = const [];
  CallSession? _lastCall;
  int _tabIndex = 0;
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    _controller = WifiLanController(
      widget.transport,
      storage: widget.storage,
      notifications: widget.notifications,
      permissions: widget.permissions,
      deviceId: _profile.handle,
      deviceName: _profile.displayName,
    );
    unawaited(_hydrateAll());
    _eventSub = widget.transport.events.listen(_handleEvent);
    _callLogSub = widget.callAdapter.callStream.listen(_handleCallLog);
  }

  Future<void> _hydrateAll() async {
    final savedProfile = await widget.storage.loadProfile();
    final savedLogs = await widget.storage.loadCallLogs();
    if (!mounted) return;
    setState(() {
      if (savedProfile != null) {
        _profile = savedProfile;
        _controller.updateLocalIdentity(
          deviceId: _profile.handle,
          deviceName: _profile.displayName,
        );
      }
      _callLogs = savedLogs;
    });
  }

  void _handleCallLog(CallSession? session) {
    if (session != null) {
      _lastCall = session;
      return;
    }
    final prev = _lastCall;
    _lastCall = null;
    if (prev == null) return;

    final entry = CallLogEntry(
      id: 'call-${DateTime.now().millisecondsSinceEpoch}',
      peer: prev.peer,
      kind: prev.kind,
      direction: prev.phase == CallPhase.ringingIncoming
          ? CallDirection.missed
          : CallDirection.outgoing,
      duration: prev.elapsed,
      timestamp: DateTime.now(),
    );
    final nextLogs = [entry, ..._callLogs].take(100).toList(growable: false);
    if (mounted) setState(() => _callLogs = nextLogs);
    unawaited(widget.storage.saveCallLogs(nextLogs));
  }

  void _handleEvent(LanTransportEvent event) {
    if (!mounted) return;
    if (event is ConnectionRequestReceived && !_dialogOpen) {
      _dialogOpen = true;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text('Permintaan Koneksi LAN'),
          content: Text(
            '${event.request.peer.name} (${event.request.peer.hostIp}) meminta koneksi.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                unawaited(_controller.declineRequest(event.request.peer.id));
              },
              child: const Text('Tolak'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                unawaited(_controller.acceptRequest(event.request.peer.id));
                setState(() => _tabIndex = 1);
              },
              child: const Text('Terima'),
            ),
          ],
        ),
      ).whenComplete(() => _dialogOpen = false);
    }
  }

  Future<void> _logoutSession() async {
    await _controller.disconnect();
    await widget.transport.stopDiscovery();
    if (!mounted) return;
    setState(() => _tabIndex = 0);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Sesi LAN ditutup.')),
    );
  }

  void _showCallLogs() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Riwayat Panggilan', style: Theme.of(ctx).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (_callLogs.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Belum ada riwayat panggilan.'),
            ),
          for (final log in _callLogs)
            ListTile(
              leading: Icon(
                log.kind == CallKind.video
                    ? Icons.videocam_outlined
                    : Icons.call_outlined,
              ),
              title: Text(log.peer.name),
              subtitle: Text(
                '${log.direction.name} • ${log.duration.inSeconds} dtk',
              ),
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    unawaited(_eventSub?.cancel());
    unawaited(_callLogSub?.cancel());
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final pages = [
          ScanScreen(
            controller: _controller,
            onOpenChat: () => setState(() => _tabIndex = 1),
          ),
          ObrolanScreen(
            controller: _controller,
            recorder: widget.recorder,
            mediaPicker: widget.mediaPicker,
            callAdapter: widget.callAdapter,
          ),
          ProfileScreen(
            profile: _profile,
            mediaPicker: widget.mediaPicker,
            onSave: (updated) async {
              await widget.storage.saveProfile(updated);
              if (!mounted) return;
              setState(() {
                _profile = updated;
                _controller.updateLocalIdentity(
                  deviceId: _profile.handle,
                  deviceName: _profile.displayName,
                );
              });
            },
          ),
        ];

        final badgeColor = withAlphaFraction(
          Theme.of(context).colorScheme.primary,
          0.12,
        );

        return Scaffold(
          appBar: AppBar(
            title: const Text('KYY-SOSIAL'),
            actions: [
              IconButton(
                tooltip: 'Riwayat Panggilan',
                onPressed: _showCallLogs,
                icon: const Icon(Icons.history),
              ),
              IconButton(
                tooltip: 'Tentang Aplikasi',
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const AboutScreen()),
                ),
                icon: const Icon(Icons.info_outline),
              ),
              IconButton(
                tooltip: 'Logout Sesi',
                onPressed: _logoutSession,
                icon: const Icon(Icons.logout),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: ActionChip(
                  backgroundColor: badgeColor,
                  label: Text(_profile.displayName),
                  onPressed: () => setState(() => _tabIndex = 2),
                ),
              ),
            ],
          ),
          body: pages[_tabIndex],
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tabIndex,
            onDestinationSelected: (i) => setState(() => _tabIndex = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.radar), label: 'Scan'),
              NavigationDestination(
                icon: Icon(Icons.chat_bubble_outline),
                label: 'Obrolan',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline),
                label: 'Profile',
              ),
            ],
          ),
        );
      },
    );
  }
}
