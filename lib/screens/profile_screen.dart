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
  late final TextEditingController _nameController;
  late final TextEditingController _bioController;
  String? _avatarLabel;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.profile.displayName);
    _bioController = TextEditingController(text: widget.profile.bio);
    _avatarLabel = widget.profile.avatarLabel;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    final path = await widget.mediaPicker.pickProfileImagePath();
    if (!mounted || path == null || path.isEmpty) return;
    final label = path.split('/').last.split('.').first.toUpperCase();
    setState(() => _avatarLabel = label.length > 4 ? label.substring(0, 4) : label);
  }

  void _removeAvatar() {
    setState(() => _avatarLabel = null);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final updated = widget.profile.copyWith(
      displayName: _nameController.text.trim().isEmpty
          ? widget.profile.displayName
          : _nameController.text.trim(),
      bio: _bioController.text.trim(),
      avatarLabel: _avatarLabel,
      clearAvatar: _avatarLabel == null,
    );
    await widget.onSave(updated);
    if (!mounted) return;
    setState(() => _saving = false);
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
          child: InkWell(
            onTap: _pickAvatar,
            customBorder: const CircleBorder(),
            child: CircleAvatar(
              radius: 40,
              child: Text(_avatarLabel ?? 'KYY'),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _pickAvatar,
              icon: const Icon(Icons.photo_camera_outlined, size: 18),
              label: const Text('Ganti Foto'),
            ),
            TextButton.icon(
              onPressed: _avatarLabel == null ? null : _removeAvatar,
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Hapus Foto'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _nameController,
          decoration: const InputDecoration(
            labelText: 'Nama Tampilan',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _bioController,
          decoration: const InputDecoration(
            labelText: 'Bio / Status',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Menyimpan...' : 'Simpan'),
        ),
      ],
    );
  }
}
