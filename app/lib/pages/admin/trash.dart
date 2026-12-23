import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../shell.dart';

/// Sampah pesanan: pulihkan atau hapus permanen.
class AdminTrashPage extends StatefulWidget {
  const AdminTrashPage({super.key});

  @override
  State<AdminTrashPage> createState() => _AdminTrashPageState();
}

class _AdminTrashPageState extends State<AdminTrashPage> {
  List<Map<String, dynamic>> _orders = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await api.get('/api/admin/trash');
      if (!mounted) return;
      setState(() {
        _orders = (res['orders'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>();
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showApiError(context, e);
      }
    }
  }

  Future<bool> _confirm(String message, String label, {bool danger = true}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Konfirmasi'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: danger
                ? FilledButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                    foregroundColor: Colors.white)
                : null,
            onPressed: () => Navigator.pop(c, true),
            child: Text(label),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _restoreAll() async {
    final ok = await _confirm(
      'Pulihkan SEMUA pesanan di Sampah kembali ke daftar pesanan?',
      'Pulihkan Semua',
      danger: false,
    );
    if (!ok || !mounted) return;
    try {
      final res = await api.post('/api/admin/trash/restore-all');
      if (!mounted) return;
      showSuccess(context, '${res['message']}');
      _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _restore(int id) async {
    try {
      final res = await api.post('/api/admin/trash/$id/restore');
      if (!mounted) return;
      showSuccess(context, '${res['message']}');
      _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _forceDelete(Map<String, dynamic> o) async {
    final ok = await _confirm(
      'HAPUS PERMANEN pesanan ${o['order_number']} milik '
      '${o['full_name']}? Tindakan ini TIDAK bisa dibatalkan dan seluruh '
      'rincian pesanan akan hilang.',
      'Hapus Permanen',
    );
    if (!ok || !mounted) return;
    try {
      final res = await api.post('/api/admin/trash/${o['id']}/force-delete');
      if (!mounted) return;
      showSuccess(context, '${res['message']}');
      _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Sampah Pesanan',
      current: 'trash',
      child: _loading
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator(),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: _body(),
              ),
            ),
    );
  }

  Widget _body() {
    return ContentWidth(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Wrap(
                spacing: 12,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(Icons.delete_sweep_outlined,
                      color: Colors.red.shade700),
                  SizedBox(
                    width: 520,
                    child: Text(
                      '${_orders.length} pesanan berada di Sampah. '
                      'Pulihkan untuk mengembalikannya, atau hapus permanen '
                      'bila data tidak diperlukan lagi.',
                      style: TextStyle(
                          fontSize: 13.5,
                          color: Colors.blueGrey.shade700),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _orders.isEmpty ? null : _restoreAll,
                    icon: const Icon(Icons.settings_backup_restore, size: 18),
                    label: const Text('Pulihkan Semua'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          if (_orders.isEmpty)
            emptyState(
                Icons.delete_outline, 'Sampah kosong. Tidak ada pesanan terhapus.')
          else
            Column(
              children: [for (final o in _orders) _row(o)],
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _row(Map<String, dynamic> o) {
    final status = '${o['status']}';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('${o['order_number']}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
                statusBadge(status, orderStatusLabel(status)),
              ],
            ),
            const SizedBox(height: 6),
            Text('${o['full_name']}',
                style: TextStyle(color: Colors.blueGrey.shade700)),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(formatRupiah(o['total_amount']),
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, color: kPrimary)),
                const Spacer(),
                Text('Dihapus: ${formatWaktu(o['deleted_at'])}',
                    style: TextStyle(
                        fontSize: 12.5, color: Colors.red.shade700)),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => _restore((o['id'] as num).toInt()),
                  icon: const Icon(Icons.settings_backup_restore, size: 18),
                  label: const Text('Pulihkan'),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => _forceDelete(o),
                  icon: const Icon(Icons.delete_forever_outlined, size: 18),
                  label: const Text('Hapus Permanen'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
