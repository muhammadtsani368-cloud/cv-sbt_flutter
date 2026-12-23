import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../shell.dart';

/// Dashboard admin — ringkasan operasional + pesanan terbaru.
class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage({super.key});

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage> {
  Map<String, dynamic> _data = const {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await api.get('/api/admin/dashboard');
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showApiError(context, e);
      }
    }
  }

  int _int(dynamic v) => (v is num ? v : num.tryParse('$v') ?? 0).toInt();

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Dashboard Admin',
      current: 'dashboard',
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
    final recent =
        (_data['recent_orders'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>();

    return ContentWidth(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // --- 4 kartu statistik ---
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              SizedBox(
                width: 260,
                child: _StatCard(
                  icon: Icons.pending_actions_outlined,
                  color: const Color(0xFFFF8F00),
                  label: 'Menunggu Verifikasi',
                  value: '${_int(_data['pending_orders'])}',
                ),
              ),
              SizedBox(
                width: 260,
                child: _StatCard(
                  icon: Icons.payments_outlined,
                  color: kPrimary,
                  label: 'Pembayaran Menunggu',
                  value: '${_int(_data['pending_payments'])}',
                ),
              ),
              SizedBox(
                width: 260,
                child: _StatCard(
                  icon: Icons.warning_amber_outlined,
                  color: Colors.red.shade700,
                  label: 'Stok Menipis <10',
                  value: '${_int(_data['low_stock'])}',
                ),
              ),
              SizedBox(
                width: 260,
                child: _StatCard(
                  icon: Icons.receipt_long_outlined,
                  color: const Color(0xFF2E7D32),
                  label: 'Total Pesanan',
                  value: '${_int(_data['total_orders'])}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // --- Tombol cepat ---
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Aksi cepat:',
                      style: TextStyle(color: Colors.blueGrey.shade600)),
                  FilledButton.tonalIcon(
                    onPressed: () => context.go('/admin/orders'),
                    icon: const Icon(Icons.receipt_long_outlined, size: 18),
                    label: const Text('Kelola Pesanan'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => context.go('/admin/payments'),
                    icon: const Icon(Icons.payments_outlined, size: 18),
                    label: const Text('Verifikasi Pembayaran'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => context.go('/admin/products'),
                    icon: const Icon(Icons.inventory_2_outlined, size: 18),
                    label: const Text('Kelola Produk'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // --- Pesanan terbaru ---
          Row(
            children: [
              const Text('Pesanan Terbaru',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => context.go('/admin/orders'),
                child: const Text('Lihat semua'),
              ),
            ],
          ),
          if (recent.isEmpty)
            emptyState(Icons.receipt_long_outlined,
                'Belum ada pesanan yang masuk.')
          else
            Column(
              children: [for (final o in recent) _recentCard(o)],
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _recentCard(Map<String, dynamic> o) {
    final status = '${o['status']}';
    final type = '${o['user_type']}';
    final isCorporate = type == 'corporate';
    final itemCount = _int(o['item_count']);
    final product = '${o['product_name'] ?? '-'}';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => context.go('/admin/orders/${o['id']}'),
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
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('${o['full_name']}',
                      style: const TextStyle(fontWeight: FontWeight.w500)),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: (isCorporate ? kPrimary : kAccent)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      isCorporate ? 'Perusahaan' : 'Individu',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color:
                            isCorporate ? kPrimaryDark : Colors.orange.shade900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                itemCount > 0 ? '$product ($itemCount item)' : product,
                style: TextStyle(color: Colors.blueGrey.shade600),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(
                    formatRupiah(o['total_amount']),
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, color: kPrimary),
                  ),
                  const Spacer(),
                  Text(
                    formatWaktu(o['created_at']),
                    style: TextStyle(
                        fontSize: 12, color: Colors.blueGrey.shade500),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kartu statistik: ikon + label + angka besar.
class _StatCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;

  const _StatCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 26),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: TextStyle(
                          fontSize: 12.5, color: Colors.blueGrey.shade600)),
                  const SizedBox(height: 2),
                  Text(value,
                      style: const TextStyle(
                          fontSize: 26, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
