import 'package:flutter/material.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tentang Aplikasi')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          ListTile(
            leading: Icon(Icons.wifi_tethering),
            title: Text('KYY-SOSIAL'),
            subtitle: Text('Offline LAN Messenger (LocalSend P2P)'),
          ),
          Divider(),
          ListTile(
            title: Text('Penemuan Perangkat'),
            subtitle: Text(
              'UDP Multicast (53317), broadcast subnet, dan fallback scan IP lokal.',
            ),
          ),
          ListTile(
            title: Text('Handshake & Pesan'),
            subtitle: Text(
              'REST API lokal (53318) dengan konfirmasi terima/tolak & proteksi PIN opsional.',
            ),
          ),
          ListTile(
            title: Text('Copyright'),
            subtitle: Text('Copyright © ikyy'),
          ),
        ],
      ),
    );
  }
}
