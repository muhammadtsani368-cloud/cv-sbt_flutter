import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../shell.dart';

/// Verifikasi pembayaran masuk oleh admin.
class AdminPaymentsPage extends StatefulWidget {
  const AdminPaymentsPage({super.key});

  @override
  State<AdminPaymentsPage> createState() => _AdminPaymentsPageState();
}

class _AdminPaymentsPageState extends State<AdminPaymentsPage> {
  List<Map<String, dynamic>> _payments = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await api.get('/api/admin/payments');
      if (!mounted) return;
      setState(() {
        _payments = (res['payments'] as List<dynamic>? ?? const [])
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

  Future<bool> _confirm(String message, String label, bool danger) async {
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

  Future<void> _verify(int id, String action) async {
    final isVerify = action == 'verify';
    final ok = await _confirm(
      isVerify
          ? 'Verifikasi pembayaran ini? Status pembayaran menjadi Diverifikasi.'
          : 'Tolak pembayaran ini? Pelanggan perlu mengunggah bukti baru.',
      isVerify ? 'Verifikasi' : 'Tolak',
      !isVerify,
    );
    if (!ok || !mounted) return;
    try {
      final res = await api.post('/api/admin/payments/$id/verify', {
        'action': action,
      });
      if (!mounted) return;
      showSuccess(context, '${res['message']}');
      _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  void _openProof(String? path) {
    final url = mediaUrl(path);
    if (url.isEmpty) return;
    web.window.open(url, '_blank');
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Verifikasi Pembayaran',
      current: 'payments',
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
    final pending =
        _payments.where((p) => '${p['status']}' == 'pending').length;

    return ContentWidth(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${_payments.length} pembayaran — $pending menunggu verifikasi',
            style: TextStyle(color: Colors.blueGrey.shade600),
          ),
          const SizedBox(height: 12),
          if (_payments.isEmpty)
            emptyState(Icons.payments_outlined,
                'Belum ada data pembayaran masuk.')
          else
            Column(
              children: [for (final p in _payments) _card(p)],
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _card(Map<String, dynamic> p) {
    final status = '${p['status']}';
    final pending = status == 'pending';
    final proof = p['payment_proof_url'] as String?;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: kPrimary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.receipt_outlined,
                      color: kPrimary, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${p['order_number']}',
                          style:
                              const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text('${p['full_name']}',
                          style: const TextStyle(fontWeight: FontWeight.w500)),
                      Text('${p['email']}',
                          style: TextStyle(
                              fontSize: 13,
                              color: Colors.blueGrey.shade600)),
                    ],
                  ),
                ),
                statusBadge(
                    status, paymentStatusLabels[status] ?? status),
              ],
            ),
            const Divider(height: 24),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(formatRupiah(p['amount_paid']),
                    style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: kPrimary)),
                Text('Metode: ${p['payment_method'] ?? '-'}'),
                Text('Masuk: ${formatWaktu(p['created_at'])}',
                    style: TextStyle(
                        fontSize: 13, color: Colors.blueGrey.shade600)),
                if (p['verified_at'] != null &&
                    '${p['verified_at']}'.isNotEmpty)
                  Text('Diverifikasi: ${formatWaktu(p['verified_at'])}',
                      style: TextStyle(
                          fontSize: 13, color: Colors.blueGrey.shade600)),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (proof != null && proof.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () => _openProof(proof),
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: const Text('Lihat Bukti'),
                  ),
                if (pending) ...[
                  FilledButton.icon(
                    onPressed: () => _verify((p['id'] as num).toInt(), 'verify'),
                    icon: const Icon(Icons.check_circle_outline, size: 18),
                    label: const Text('Verifikasi'),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.red.shade700,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => _verify((p['id'] as num).toInt(), 'reject'),
                    icon: const Icon(Icons.cancel_outlined, size: 18),
                    label: const Text('Tolak'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
