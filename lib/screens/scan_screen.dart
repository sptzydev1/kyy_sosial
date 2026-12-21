import 'package:flutter/material.dart';
import 'package:kyy_sosial/models/peer_models.dart';
import 'package:kyy_sosial/services/wifi_lan_controller.dart';

class ScanScreen extends StatelessWidget {
  final WifiLanController controller;
  final VoidCallback onOpenChat;

  const ScanScreen({
    super.key,
    required this.controller,
    required this.onOpenChat,
  });

  @override
  Widget build(BuildContext context) {
    final peers = controller.peers;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Perangkat LAN Sekitar',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: controller.isScanning ? null : controller.scanPeers,
              icon: const Icon(Icons.radar, size: 18),
              label: Text(controller.isScanning ? 'Scanning...' : 'Scan'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (peers.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'Belum ada perangkat terdeteksi. Tekan Scan untuk mencari di Wi-Fi lokal.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        for (final peer in peers) ...[
          Card(
            child: ListTile(
              onTap: peer.state == PeerRequestState.connected
                  ? onOpenChat
                  : () => controller.requestConnection(peer.id),
              leading: const CircleAvatar(child: Icon(Icons.devices)),
              title: Text(peer.name),
              subtitle: Text('${peer.hostIp} • ${peer.signalDbm} dBm'),
              trailing: _buildTrailing(peer),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildTrailing(LocalPeer peer) {
    return switch (peer.state) {
      PeerRequestState.connected => TextButton(
          onPressed: onOpenChat,
          child: const Text('Buka Chat'),
        ),
      PeerRequestState.outgoingPending => const Chip(label: Text('Menunggu')),
      PeerRequestState.incoming => const Chip(label: Text('Masuk')),
      PeerRequestState.idle => const Icon(Icons.chevron_right),
    };
  }
}
