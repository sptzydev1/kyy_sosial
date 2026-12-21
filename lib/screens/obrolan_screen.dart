import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kyy_sosial/models/peer_models.dart';
import 'package:kyy_sosial/services/media_and_call_bridge.dart';
import 'package:kyy_sosial/services/wifi_lan_controller.dart';

class ObrolanScreen extends StatefulWidget {
  final WifiLanController controller;
  final VoiceRecorderAdapter recorder;
  final MediaPickerAdapter mediaPicker;
  final LanCallAdapter callAdapter;

  const ObrolanScreen({
    super.key,
    required this.controller,
    required this.recorder,
    required this.mediaPicker,
    required this.callAdapter,
  });

  @override
  State<ObrolanScreen> createState() => _ObrolanScreenState();
}

class _ObrolanScreenState extends State<ObrolanScreen> {
  final TextEditingController _textController = TextEditingController();
  ({String path, String name, MessageKind kind})? _stagedFile;
  bool _isRecording = false;
  Duration _recordDuration = Duration.zero;
  Timer? _recordTimer;

  @override
  void dispose() {
    _recordTimer?.cancel();
    _textController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final picked = await widget.mediaPicker.pickChatFileOrMedia();
    if (!mounted || picked == null) return;
    setState(() => _stagedFile = picked);
  }

  Future<void> _send() async {
    final text = _textController.text.trim();
    final staged = _stagedFile;
    if (text.isEmpty && staged == null) return;

    _textController.clear();
    setState(() => _stagedFile = null);

    await widget.controller.sendMessage(
      text,
      attachmentName: staged?.name,
      kind: staged?.kind ?? MessageKind.text,
    );
  }

  Future<void> _toggleVoice() async {
    if (!_isRecording) {
      await widget.recorder.startRecording();
      if (!mounted) return;
      setState(() {
        _isRecording = true;
        _recordDuration = Duration.zero;
      });
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _recordDuration += const Duration(seconds: 1));
      });
      return;
    }

    _recordTimer?.cancel();
    final rec = await widget.recorder.stopRecording();
    if (!mounted) return;
    setState(() => _isRecording = false);
    if (rec == null) return;

    final sec = rec.duration.inSeconds.toString().padLeft(2, '0');
    setState(() {
      _stagedFile = (
        path: rec.path,
        name: 'voice_00:$sec.m4a',
        kind: MessageKind.audio,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final peer = widget.controller.connectedPeer;
    if (peer == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Obrolan terkunci. Scan di Wi-Fi yang sama lalu Terima permintaan lawan.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final messages = widget.controller.messages;

    return Column(
      children: [
        ListTile(
          dense: true,
          title: Text(peer.name),
          subtitle: Text('${peer.hostIp}:${peer.port} • LAN'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Voice Call',
                onPressed: () =>
                    widget.callAdapter.startCall(peer, CallKind.voice),
                icon: const Icon(Icons.call_outlined),
              ),
              IconButton(
                tooltip: 'Video Call',
                onPressed: () =>
                    widget.callAdapter.startCall(peer, CallKind.video),
                icon: const Icon(Icons.videocam_outlined),
              ),
              IconButton(
                tooltip: 'Putuskan',
                onPressed: widget.controller.disconnect,
                icon: const Icon(Icons.link_off),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: messages.length,
            itemBuilder: (context, index) {
              final msg = messages[index];
              final label = msg.attachmentName != null
                  ? '[${msg.kind.name.toUpperCase()}] ${msg.attachmentName}${msg.text.isNotEmpty ? ' — ${msg.text}' : ''}'
                  : msg.text;
              return Align(
                alignment: msg.isOutgoing
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: msg.isOutgoing
                        ? Theme.of(context).colorScheme.primaryContainer
                        : Theme.of(context).colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(label),
                ),
              );
            },
          ),
        ),
        if (_stagedFile != null)
          ListTile(
            dense: true,
            tileColor: Theme.of(context).colorScheme.surfaceContainerHighest,
            leading: const Icon(Icons.attach_file),
            title: Text(_stagedFile!.name),
            subtitle: Text('Tipe: ${_stagedFile!.kind.name} (siap dikirim)'),
            trailing: IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => setState(() => _stagedFile = null),
            ),
          ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Pilih File/Media',
                  onPressed: _pickFile,
                  icon: const Icon(Icons.attach_file),
                ),
                Expanded(
                  child: _isRecording
                      ? Text('Merekam ${_recordDuration.inSeconds} dtk...')
                      : TextField(
                          controller: _textController,
                          decoration: const InputDecoration(
                            hintText: 'Tulis pesan...',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          onSubmitted: (_) => _send(),
                        ),
                ),
                const SizedBox(width: 6),
                IconButton.filledTonal(
                  onPressed: _toggleVoice,
                  icon: Icon(_isRecording ? Icons.stop : Icons.mic),
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  tooltip: 'Kirim',
                  onPressed: _isRecording ? null : _send,
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
