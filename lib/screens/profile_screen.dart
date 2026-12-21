import 'package:flutter/material.dart';
import 'package:kyy_sosial/models/peer_models.dart';
import 'package:kyy_sosial/services/media_and_call_bridge.dart';

class ProfileScreen extends StatefulWidget {
  final ProfileData profile;
  final MediaPickerAdapter mediaPicker;
  final Future<void> Function(ProfileData updated) onSave;

  const ProfileScreen({
    super.key,
    required this.profile,
    required this.mediaPicker,
    required this.onSave,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _bioCtrl;
  String? _avatarLabel;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.profile.displayName);
    _bioCtrl = TextEditingController(text: widget.profile.bio);
    _avatarLabel = widget.profile.avatarLabel;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    final path = await widget.mediaPicker.pickProfileImagePath();
    if (!mounted || path == null) return;
    setState(() => _avatarLabel = path.split('/').last);
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim().isEmpty
        ? widget.profile.displayName
        : _nameCtrl.text.trim();
    final updated = widget.profile.copyWith(
      displayName: name,
      bio: _bioCtrl.text.trim(),
      avatarLabel: _avatarLabel,
      clearAvatar: _avatarLabel == null,
    );
    await widget.onSave(updated);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Profil tersimpan.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Center(
          child: CircleAvatar(
            radius: 36,
            child: Text(
              (_nameCtrl.text.isNotEmpty ? _nameCtrl.text[0] : 'K').toUpperCase(),
              style: const TextStyle(fontSize: 24),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: _pickAvatar,
              icon: const Icon(Icons.photo_outlined),
              label: const Text('Ganti Foto'),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => setState(() => _avatarLabel = null),
              child: const Text('Hapus'),
            ),
          ],
        ),
        if (_avatarLabel != null)
          Center(child: Text('Avatar: $_avatarLabel')),
        const SizedBox(height: 16),
        TextField(
          controller: _nameCtrl,
          decoration: const InputDecoration(
            labelText: 'Nama Tampilan',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _bioCtrl,
          decoration: const InputDecoration(
            labelText: 'Status / Bio',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _save, child: const Text('Simpan')),
      ],
    );
  }
}
