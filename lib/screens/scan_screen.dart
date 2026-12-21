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
    final error = controller.lastError;

    return RefreshIndicator(
      onRefresh: controller.scanPeers,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Perangkat LAN Sekitar',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      controller.isScanning
                          ? 'Memindai UDP 53317 + subnet LAN...'
                          : 'Tanpa data dummy • Port 53318',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: controller.isScanning ? null : controller.scanPeers,
                icon: controller.isScanning
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.radar),
                label: Text(controller.isScanning ? 'Scanning' : 'Scan'),
              ),
            ],
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  error,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onErrorContainer,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (peers.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  controller.hasScannedOnce
                      ? 'Belum ada perangkat terdeteksi. Pastikan kedua perangkat di Wi-Fi/hotspot yang sama dan AP isolation tidak aktif.'
                      : 'Tekan Scan untuk mencari perangkat KYY-SOSIAL di LAN.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            for (final peer in peers)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: const Icon(Icons.devices),
                  title: Text(peer.name),
                  subtitle: Text('${peer.hostIp}:${peer.port} • ${peer.signalDbm} dBm'),
                  trailing: _buildPeerAction(context, peer),
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildPeerAction(BuildContext context, LocalPeer peer) {
    switch (peer.state) {
      case PeerRequestState.connected:
        return FilledButton.tonal(
          onPressed: onOpenChat,
          child: const Text('Buka Chat'),
        );
      case PeerRequestState.outgoingPending:
        return const Text('Menunggu...');
      case PeerRequestState.incoming:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton(
              onPressed: () => controller.declineRequest(peer.id),
              child: const Text('Tolak'),
            ),
            FilledButton(
              onPressed: () {
                controller.acceptRequest(peer.id);
                onOpenChat();
              },
              child: const Text('Terima'),
            ),
          ],
        );
      case PeerRequestState.idle:
        return FilledButton(
          onPressed: () => controller.requestConnection(peer.id),
          child: const Text('Hubungkan'),
        );
    }
  }
}
