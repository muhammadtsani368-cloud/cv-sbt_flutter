import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../state/auth.dart';
import '../state/cart.dart';
import 'catalog.dart';
import 'shell.dart';

/// Beranda pelanggan — ringkasan kredit (perusahaan) atau belanja (individu).
class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  Map<String, dynamic> _data = const {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('/api/dashboard');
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
    final auth = context.watch<AuthState>();

    return AppScaffold(
      title: 'Beranda',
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
                child: ContentWidth(
                  child: auth.isCorporate ? _corporate(auth) : _individual(auth),
                ),
              ),
            ),
    );
  }

  // ============================================================ CORPORATE

  Widget _corporate(AuthState auth) {
    final recent = (_data['recent_orders'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final shipped =
        _data['latest_shipped_order'] as Map<String, dynamic>?;
    final pct = _int(_data['credit_percentage']);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // --- Sapaan ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Halo, ${auth.name ?? 'Pelanggan'}',
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text('${_data['company_name'] ?? '-'}',
                    style: TextStyle(color: Colors.blueGrey.shade600)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // --- 4 kartu statistik ---
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _statBox(Icons.description_outlined, kPrimary, 'PO Aktif',
                '${_int(_data['active_po_count'])}'),
            _statBox(
                Icons.calendar_month_outlined,
                const Color(0xFF6A1B9A),
                'Transaksi Bulan Ini',
                '${_int(_data['monthly_transaction_count'])}'),
            _statBox(
                Icons.payments_outlined,
                const Color(0xFFFF8F00),
                'Menunggu Pembayaran',
                '${_int(_data['pending_payment_count'])}'),
            _statBox(Icons.check_circle_outline, const Color(0xFF2E7D32),
                'Selesai', '${_int(_data['completed_count'])}'),
          ],
        ),
        const SizedBox(height: 16),

        // --- Kredit ---
        _creditCard(pct),
        if (shipped != null) ...[
          const SizedBox(height: 12),
          _shippedCard(shipped),
        ],
        const SizedBox(height: 16),

        // --- Pesanan terbaru ---
        _recentSection(recent),
        const SizedBox(height: 16),

        FilledButton.icon(
          onPressed: () => context.go('/po/new'),
          icon: const Icon(Icons.add),
          label: const Text('Buat PO Baru'),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _creditCard(int pct) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Kredit Perusahaan',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w600)),
                ),
                OutlinedButton.icon(
                  onPressed: _showCreditDetail,
                  icon: const Icon(Icons.pie_chart_outline, size: 18),
                  label: const Text('Rincian Kredit'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 24,
              runSpacing: 10,
              children: [
                _kv('Limit Kredit', formatRupiah(_data['credit_limit'])),
                _kv('Terpakai', formatRupiah(_data['credit_used'])),
                _kv('Tersedia', formatRupiah(_data['credit_available'])),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Text('$pct% limit terpakai',
                    style: TextStyle(
                        fontSize: 12.5, color: Colors.blueGrey.shade600)),
                const Spacer(),
                Text('Tagihan berjalan ${formatRupiah(_data['running_bill'])}',
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: (pct.clamp(0, 100)) / 100,
                minHeight: 8,
                backgroundColor: const Color(0xFFECEFF1),
              ),
            ),
            const SizedBox(height: 10),
            Text('Jatuh tempo: ${_data['due_date'] ?? '-'}',
                style: TextStyle(
                    fontSize: 12.5, color: Colors.blueGrey.shade600)),
          ],
        ),
      ),
    );
  }

  Future<void> _showCreditDetail() async {
    await showDialog<void>(
      context: context,
      builder: (_) => const _CreditDetailDialog(),
    );
  }

  // =========================================================== INDIVIDUAL

  Widget _individual(AuthState auth) {
    final recent = (_data['recent_orders'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final shipped =
        _data['latest_shipped_order'] as Map<String, dynamic>?;
    final recommended =
        (_data['recommended_products'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // --- Sapaan ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Halo, ${auth.name ?? 'Pelanggan'}',
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text('Selamat berbelanja di CV SBT',
                    style: TextStyle(color: Colors.blueGrey.shade600)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // --- Kode pelanggan + pesanan aktif ---
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _statBox(Icons.badge_outlined, kPrimary, 'Kode Pelanggan',
                '${_data['customer_id'] ?? '-'}'),
            _statBox(Icons.receipt_long_outlined, kAccent,
                'Pesanan Aktif', '${_int(_data['active_orders'])}'),
          ],
        ),
        const SizedBox(height: 12),

        // --- Aksi cepat ---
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
                  onPressed: () => context.go('/products'),
                  icon: const Icon(Icons.storefront_outlined, size: 18),
                  label: const Text('Belanja Sekarang'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => context.go('/orders'),
                  icon: const Icon(Icons.receipt_long_outlined, size: 18),
                  label: const Text('Pesanan Saya'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => context.go('/cart'),
                  icon: const Icon(Icons.shopping_cart_outlined, size: 18),
                  label: const Text('Keranjang'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        if (shipped != null) ...[
          _shippedCard(shipped),
          const SizedBox(height: 16),
        ],

        // --- Pesanan terbaru ---
        _recentSection(recent, showProduct: true),
        const SizedBox(height: 16),

        // --- Rekomendasi ---
        Row(
          children: [
            const Expanded(
              child: Text('Rekomendasi Untuk Anda',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (recommended.isEmpty)
          emptyState(Icons.inventory_2_outlined,
              'Belum ada rekomendasi produk saat ini.')
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 260,
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              childAspectRatio: 0.74,
            ),
            itemCount: recommended.length,
            itemBuilder: (_, i) => _recommendedCard(recommended[i]),
          ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _recommendedCard(Map<String, dynamic> p) {
    final stock = _int(p['stock_quantity']);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1.5,
            child: ProductImage(url: p['image_url'] as String?),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${p['product_code']}',
                    style: TextStyle(
                        fontSize: 11,
                        color: Colors.blueGrey.shade500,
                        letterSpacing: 0.5)),
                const SizedBox(height: 2),
                Text('${p['product_name']}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 14)),
                const SizedBox(height: 6),
                Text(formatRupiah(p['unit_price']),
                    style: const TextStyle(
                        color: kPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 15)),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: stock > 0 && p['is_active'] == true
                        ? () => _addToCart(p)
                        : null,
                    icon: const Icon(Icons.add_shopping_cart, size: 18),
                    label: const Text('Keranjang',
                        style: TextStyle(fontSize: 13)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _addToCart(Map<String, dynamic> product) {
    final err = context.read<CartState>().add(product);
    if (err != null) {
      showApiError(context, ApiException(err));
    } else {
      showSuccess(
          context, '${product['product_name']} ditambahkan ke keranjang.');
    }
  }

  // ============================================================== BERSAMA

  Widget _recentSection(List<Map<String, dynamic>> recent,
      {bool showProduct = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('Pesanan Terbaru',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ),
            TextButton(
              onPressed: () => context.go('/orders'),
              child: const Text('Lihat semua'),
            ),
          ],
        ),
        if (recent.isEmpty)
          emptyState(
              Icons.receipt_long_outlined, 'Belum ada pesanan yang masuk.')
        else
          for (final o in recent) _orderCard(o, showProduct: showProduct),
      ],
    );
  }

  Widget _orderCard(Map<String, dynamic> o, {bool showProduct = false}) {
    final status = '${o['status']}';
    final product = '${o['product_name'] ?? ''}';
    final itemCount = _int(o['item_count']);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => context.go('/orders/${o['id']}'),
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
              if (showProduct && product.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  itemCount > 0 ? '$product · $itemCount item' : product,
                  style: TextStyle(
                      fontSize: 13, color: Colors.blueGrey.shade600),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(formatRupiah(o['total_amount']),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, color: kPrimary)),
                  const Spacer(),
                  Text(formatWaktu(o['created_at']),
                      style: TextStyle(
                          fontSize: 12, color: Colors.blueGrey.shade500)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _shippedCard(Map<String, dynamic> o) {
    final status = '${o['status']}';
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => context.go('/orders/${o['id']}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.local_shipping_outlined,
                      size: 20, color: kPrimary),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text('Pesanan Sedang Dikirim',
                        style: TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 15)),
                  ),
                  statusBadge(status, orderStatusLabel(status)),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text('${o['order_number']}',
                        style: const TextStyle(fontWeight: FontWeight.w500)),
                  ),
                  Text(formatRupiah(o['total_amount']),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, color: kPrimary)),
                ],
              ),
              const SizedBox(height: 4),
              Text('Dibuat ${formatWaktu(o['created_at'])}',
                  style: TextStyle(
                      fontSize: 12, color: Colors.blueGrey.shade500)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statBox(
      IconData icon, Color color, String label, String value) {
    return SizedBox(
      width: 260,
      child: Card(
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
                            fontSize: 12.5,
                            color: Colors.blueGrey.shade600)),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(value,
                          style: const TextStyle(
                              fontSize: 24, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kv(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label,
            style:
                TextStyle(fontSize: 12, color: Colors.blueGrey.shade600)),
        const SizedBox(height: 2),
        Text(value,
            style: const TextStyle(
                fontWeight: FontWeight.w600, fontSize: 14)),
      ],
    );
  }
}

// ================================================== DIALOG RINCIAN KREDIT

/// Dialog rincian kredit perusahaan (`GET /api/dashboard/credit-detail`).
class _CreditDetailDialog extends StatefulWidget {
  const _CreditDetailDialog();

  @override
  State<_CreditDetailDialog> createState() => _CreditDetailDialogState();
}

class _CreditDetailDialogState extends State<_CreditDetailDialog> {
  Map<String, dynamic>? _data;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('/api/dashboard/credit-detail');
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        showApiError(context, e);
        Navigator.pop(context);
      }
    }
  }

  int _int(dynamic v) => (v is num ? v : num.tryParse('$v') ?? 0).toInt();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Rincian Kredit'),
      content: SizedBox(
        width: 560,
        child: _loading
            ? const SizedBox(
                height: 160,
                child: Center(child: CircularProgressIndicator()),
              )
            : SingleChildScrollView(child: _content()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Tutup'),
        ),
      ],
    );
  }

  Widget _content() {
    final d = _data!;
    final unpaid = (d['unpaid_orders'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final paid = (d['paid_orders'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('${d['company_name'] ?? '-'}',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        _kv('Limit Kredit', formatRupiah(d['credit_limit'])),
        _kv('Terpakai', formatRupiah(d['credit_used'])),
        _kv('Tersedia', formatRupiah(d['credit_available'])),
        _kv('Persentase', '${_int(d['credit_percentage'])}%'),
        _kv('Tagihan Berjalan', formatRupiah(d['running_bill'])),
        _kv('Jatuh Tempo', '${d['due_date'] ?? '-'}'),
        const Divider(height: 26),
        const Text('Belum Dibayar',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        if (unpaid.isEmpty)
          Text('Tidak ada pesanan belum dibayar.',
              style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 13))
        else
          for (final o in unpaid) _orderRow(o),
        const Divider(height: 26),
        const Text('Sudah Dibayar',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        if (paid.isEmpty)
          Text('Tidak ada pesanan sudah dibayar.',
              style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 13))
        else
          for (final o in paid) _orderRow(o),
      ],
    );
  }

  Widget _orderRow(Map<String, dynamic> o) {
    final status = '${o['status']}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('${o['order_number']}',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600)),
              ),
              statusBadge(status, orderStatusLabel(status)),
            ],
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              Text(formatRupiah(o['total_amount']),
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: kPrimary)),
              const Spacer(),
              Text(formatTanggal(o['created_at']),
                  style: TextStyle(
                      fontSize: 12, color: Colors.blueGrey.shade500)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _kv(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(label,
                style: TextStyle(
                    fontSize: 13, color: Colors.blueGrey.shade600)),
          ),
          Expanded(
            child: Text(value,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
