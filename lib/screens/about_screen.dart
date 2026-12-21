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
            subtitle: Text('Offline LAN Messenger (Android & iOS)'),
          ),
          Divider(),
          ListTile(
            title: Text('Koneksi'),
            subtitle: Text(
              'Wi-Fi LAN yang sama, saling deteksi antar-perangkat aktif, tanpa internet.',
            ),
          ),
          ListTile(
            title: Text('Izin & Fitur'),
            subtitle: Text(
              'Notifikasi masuk, pengiriman/penerimaan file & media (tanpa preview visual), voice/video LAN.',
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
