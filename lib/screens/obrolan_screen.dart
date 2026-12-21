import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kyy_sosial/models/peer_models.dart';
import 'package:kyy_sosial/services/color_compat.dart';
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
  final ScrollController _scrollController = ScrollController();

  StreamSubscription<CallSession?>? _callSub;
  CallSession? _activeCall;

  bool _isRecording = false;
  Duration _recordDuration = Duration.zero;
  Timer? _recordTimer;

  String? _playingMessageId;
  double _playProgress = 0;
  Timer? _playTimer;

  @override
  void initState() {
    super.initState();
    _callSub = widget.callAdapter.callStream.listen((session) {
      if (!mounted) return;
      setState(() => _activeCall = session);
    });
  }

  @override
  void dispose() {
    _callSub?.cancel();
    _recordTimer?.cancel();
    _playTimer?.cancel();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Future<void> _sendText() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;
    _textController.clear();
    await widget.controller.sendMessage(text);
    _scrollToBottom();
  }

  Future<void> _pickAndSendMedia() async {
    final picked = await widget.mediaPicker.pickChatMedia();
    if (!mounted || picked == null) return;
    final label = picked.kind == MessageKind.video ? 'Video' : 'Audio';
    await widget.controller.sendMessage(
      '$label terlampir',
      attachmentName: picked.path.split('/').last,
    );
    _scrollToBottom();
  }

  Future<void> _toggleRecordVoiceNote() async {
    if (!_isRecording) {
      await widget.recorder.startRecording();
      if (!mounted) return;
      setState(() {
        _isRecording = true;
        _recordDuration = Duration.zero;
      });
      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _recordDuration += const Duration(seconds: 1));
      });
      return;
    }

    _recordTimer?.cancel();
    final recorded = await widget.recorder.stopRecording();
    if (!mounted) return;

    setState(() => _isRecording = false);
    if (recorded == null) return;

    final name = 'voice_${_formatDuration(recorded.duration)}.m4a';
    await widget.controller.sendMessage(
      'Pesan suara (${_formatDuration(recorded.duration)})',
      attachmentName: name,
    );
    _scrollToBottom();
  }

  void _togglePlayMedia(String messageId) {
    if (_playingMessageId == messageId) {
      _playTimer?.cancel();
      setState(() {
        _playingMessageId = null;
        _playProgress = 0;
      });
      return;
    }

    _playTimer?.cancel();
    setState(() {
      _playingMessageId = messageId;
      _playProgress = 0;
    });

    _playTimer = Timer.periodic(const Duration(milliseconds: 250), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final next = _playProgress + 0.1;
      if (next >= 1.0) {
        timer.cancel();
        setState(() {
          _playingMessageId = null;
          _playProgress = 0;
        });
      } else {
        setState(() => _playProgress = next);
      }
    });
  }

  Future<void> _openVideoPreview(String fileName) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(fileName),
        content: AspectRatio(
          aspectRatio: 16 / 9,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.black87,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.play_circle_fill,
              color: Colors.white,
              size: 56,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  MessageKind _inferKind(ChatMessage msg) {
    final name = (msg.attachmentName ?? '').toLowerCase();
    if (name.endsWith('.mp4') || name.endsWith('.mov')) return MessageKind.video;
    if (name.endsWith('.m4a') ||
        name.endsWith('.mp3') ||
        name.endsWith('.wav') ||
        msg.text.toLowerCase().contains('pesan suara')) {
      return MessageKind.audio;
    }
    if (name.isNotEmpty) return MessageKind.file;
    return MessageKind.text;
  }

  @override
  Widget build(BuildContext context) {
    final peer = widget.controller.connectedPeer;
    if (peer == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Obrolan terkunci. Pilih perangkat dan Terima koneksi di tab Scan untuk mulai chat atau panggilan LAN.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final messages = widget.controller.messages;

    return Column(
      children: [
        Material(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: ListTile(
            dense: true,
            leading: const CircleAvatar(
              radius: 16,
              child: Icon(Icons.devices, size: 16),
            ),
            title: Text(peer.name),
            subtitle: Text('${peer.hostIp} • LAN Aktif'),
            trailing: Wrap(
              spacing: 2,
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
                  tooltip: 'Putuskan Koneksi',
                  onPressed: widget.controller.disconnect,
                  icon: const Icon(Icons.link_off),
                ),
              ],
            ),
          ),
        ),
        if (_activeCall != null) _buildCallBar(context, _activeCall!),
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.all(12),
            itemCount: messages.length,
            itemBuilder: (context, index) =>
                _buildMessageBubble(context, messages[index]),
          ),
        ),
        _buildInputBar(context),
      ],
    );
  }

  Widget _buildCallBar(BuildContext context, CallSession call) {
    final colorScheme = Theme.of(context).colorScheme;
    final statusLabel = switch (call.phase) {
      CallPhase.callingOutgoing => 'Memanggil...',
      CallPhase.ringingIncoming => 'Panggilan masuk',
      CallPhase.active => _formatDuration(call.elapsed),
      CallPhase.idle => '',
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: withAlphaFraction(colorScheme.primary, 0.12),
      child: Row(
        children: [
          Icon(call.kind == CallKind.video ? Icons.videocam : Icons.call),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  call.peer.name,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                Text(
                  statusLabel,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (call.phase == CallPhase.ringingIncoming)
            IconButton(
              tooltip: 'Terima',
              color: Colors.green,
              onPressed: widget.callAdapter.acceptCall,
              icon: const Icon(Icons.call),
            ),
          IconButton(
            tooltip: call.muted ? 'Unmute' : 'Mute',
            onPressed: widget.callAdapter.toggleMute,
            icon: Icon(call.muted ? Icons.mic_off : Icons.mic),
          ),
          IconButton(
            tooltip: call.speakerOn ? 'Earpiece' : 'Speaker',
            onPressed: widget.callAdapter.toggleSpeaker,
            icon: Icon(call.speakerOn ? Icons.volume_up : Icons.volume_down),
          ),
          IconButton(
            tooltip: 'Akhiri',
            color: Colors.red,
            onPressed: widget.callAdapter.rejectOrEndCall,
            icon: const Icon(Icons.call_end),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(BuildContext context, ChatMessage msg) {
    final colorScheme = Theme.of(context).colorScheme;
    final kind = _inferKind(msg);
    final isPlaying = _playingMessageId == msg.id;

    return Align(
      alignment: msg.isOutgoing ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 280),
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: msg.isOutgoing
                ? colorScheme.primaryContainer
                : colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
          ),
          child: switch (kind) {
            MessageKind.audio => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton.filledTonal(
                    onPressed: () => _togglePlayMedia(msg.id),
                    icon: Icon(isPlaying ? Icons.pause : Icons.play_arrow),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 140,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LinearProgressIndicator(
                          value: isPlaying ? _playProgress : 0,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          msg.attachmentName ?? msg.text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            MessageKind.video => InkWell(
                onTap: () => _openVideoPreview(msg.attachmentName ?? 'Video LAN'),
                borderRadius: BorderRadius.circular(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 120,
                      width: 220,
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.play_circle_fill,
                        color: Colors.white,
                        size: 44,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      msg.attachmentName ?? 'Video LAN',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            MessageKind.file => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.insert_drive_file_outlined, size: 20),
                  const SizedBox(width: 8),
                  Flexible(child: Text(msg.attachmentName ?? msg.text)),
                ],
              ),
            MessageKind.text => Text(msg.text),
          },
        ),
      ),
    );
  }

  Widget _buildInputBar(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Lampirkan Video/Audio',
              onPressed: _pickAndSendMedia,
              icon: const Icon(Icons.attach_file),
            ),
            Expanded(
              child: _isRecording
                  ? Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: withAlphaFraction(Colors.red, 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.fiber_manual_record,
                            color: Colors.red,
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Text('Merekam ${_formatDuration(_recordDuration)}'),
                        ],
                      ),
                    )
                  : TextField(
                      controller: _textController,
                      decoration: const InputDecoration(
                        hintText: 'Tulis pesan LAN...',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onSubmitted: (_) => _sendText(),
                    ),
            ),
            const SizedBox(width: 6),
            IconButton.filledTonal(
              tooltip: _isRecording ? 'Kirim Voice Note' : 'Rekam Voice Note',
              onPressed: _toggleRecordVoiceNote,
              icon: Icon(_isRecording ? Icons.stop : Icons.mic),
            ),
            const SizedBox(width: 6),
            IconButton.filled(
              tooltip: 'Kirim Pesan',
              onPressed: _isRecording ? null : _sendText,
              icon: const Icon(Icons.send),
            ),
          ],
        ),
      ),
    );
  }
}
