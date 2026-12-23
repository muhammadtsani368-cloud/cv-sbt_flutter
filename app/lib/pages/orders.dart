import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:web/web.dart' as web;

import '../core/api.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../core/print.dart';
import '../state/auth.dart';
import '../state/cart.dart';
import 'shell.dart';

// ============================================================ DAFTAR PESANAN

/// Daftar pesanan pelanggan (`GET /api/orders`).
class OrdersPage extends StatefulWidget {
  const OrdersPage({super.key});

  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> {
  List<dynamic> _orders = [];
  bool _loading = true;

  /// Filter status; null = semua.
  String? _filter;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('/api/orders');
      if (!mounted) return;
      setState(() {
        _orders = res['orders'] as List<dynamic>? ?? [];
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showApiError(context, e);
      }
    }
  }

  List<Map<String, dynamic>> get _filtered {
    final list = _orders.cast<Map<String, dynamic>>();
    if (_filter == null) return list;
    return list.where((o) => '${o['status']}' == _filter).toList();
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Pesanan Saya',
      current: 'orders',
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
                child: ContentWidth(child: _body()),
              ),
            ),
    );
  }

  Widget _body() {
    final orders = _filtered;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${_orders.length} pesanan terdaftar',
            style: TextStyle(color: Colors.blueGrey.shade600)),
        const SizedBox(height: 10),

        // --- Filter status ---
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: const Text('Semua'),
                  selected: _filter == null,
                  onSelected: (_) => setState(() => _filter = null),
                ),
              ),
              for (final e in orderStatusLabels.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(e.value),
                    selected: _filter == e.key,
                    onSelected: (_) => setState(() => _filter = e.key),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        if (orders.isEmpty)
          emptyState(
            Icons.receipt_long_outlined,
            _filter == null
                ? 'Belum ada pesanan. Mulai belanja dari katalog produk.'
                : 'Tidak ada pesanan dengan status "${orderStatusLabel(_filter)}".',
          )
        else
          for (final o in orders) _orderCard(o),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _orderCard(Map<String, dynamic> o) {
    final status = '${o['status']}';
    final type = '${o['customer_type']}';
    final isCorporate = type == 'corporate';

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
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.calendar_today_outlined,
                          size: 14, color: Colors.blueGrey),
                      const SizedBox(width: 4),
                      Text(formatTanggal(o['created_at']),
                          style: TextStyle(
                              fontSize: 13,
                              color: Colors.blueGrey.shade700)),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 2),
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
                        color: isCorporate
                            ? kPrimaryDark
                            : Colors.orange.shade900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(formatRupiah(o['total_amount']),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, color: kPrimary)),
                  const Spacer(),
                  Icon(Icons.chevron_right,
                      size: 20, color: Colors.blueGrey.shade400),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =========================================================== DETAIL PESANAN

/// Detail pesanan: info, item, pembayaran, aksi, invoice, dan riwayat status.
class OrderDetailPage extends StatefulWidget {
  final int orderId;
  const OrderDetailPage({super.key, required this.orderId});

  @override
  State<OrderDetailPage> createState() => _OrderDetailPageState();
}

class _OrderDetailPageState extends State<OrderDetailPage> {
  Map<String, dynamic>? _order;
  List<dynamic> _items = [];
  List<dynamic> _logs = [];
  Map<String, dynamic>? _payment;

  final _amount = TextEditingController();
  String? _fileName;
  List<int>? _fileBytes;

  bool _loading = true;
  bool _busy = false;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('/api/orders/${widget.orderId}');
      if (!mounted) return;
      final order = res['order'] as Map<String, dynamic>?;
      setState(() {
        _order = order;
        _items = res['items'] as List<dynamic>? ?? [];
        _logs = res['logs'] as List<dynamic>? ?? [];
        _payment = res['payment'] as Map<String, dynamic>?;
        _loading = false;
        if (_payment == null && order != null) {
          _amount.text = '${order['total_amount'] ?? ''}';
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showApiError(context, e);
      }
    }
  }

  // ------------------------------------------------------------- aksi

  Future<void> _cancel(Map<String, dynamic> order) async {
    final number = '${order['order_number'] ?? '-'}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Batalkan Pesanan?'),
        content: Text(
            'Pesanan $number akan dibatalkan. Tindakan ini tidak dapat dibatalkan kembali.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Kembali')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Batalkan'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final res = await api.post('/api/orders/${widget.orderId}/cancel');
      if (!mounted) return;
      showSuccess(context, '${res['message'] ?? 'Pesanan dibatalkan.'}');
      await _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Ulangi pesanan: isi keranjang dari item pesanan selesai.
  Future<void> _repeat() async {
    setState(() => _busy = true);
    try {
      final cart = context.read<CartState>();
      final res = await api.post('/api/orders/${widget.orderId}/repeat');
      final items = res['items'] as List<dynamic>? ?? [];

      for (final raw in items) {
        final it = raw as Map<String, dynamic>;
        final pid = (it['product_id'] as num?)?.toInt();
        if (pid == null) continue;
        final pres = await api.get('/api/products/$pid');
        if (!mounted) return;
        final product = pres['product'] as Map<String, dynamic>?;
        if (product == null) continue;
        final err = cart.add(product);
        if (err != null) showApiError(context, ApiException(err));
      }
      if (!mounted) return;
      showSuccess(context,
          '${res['message'] ?? 'Produk ditambahkan ke keranjang.'}');
      if (!mounted) return;
      context.go('/cart');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showInvoice() async {
    setState(() => _busy = true);
    try {
      final res = await api.get('/api/orders/${widget.orderId}/invoice');
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => _InvoiceDialog(data: res),
      );
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // --------------------------------------------------------- pembayaran

  Future<void> _pickFile() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'pdf'],
      withData: true,
    );
    if (res == null || res.files.isEmpty) return;
    final f = res.files.first;
    if (!mounted) return;
    if (f.size > 2 * 1024 * 1024) {
      showApiError(context, ApiException('Ukuran file maksimal 2 MB.'));
      return;
    }
    if (f.bytes == null) {
      showApiError(context, ApiException('File tidak dapat dibaca.'));
      return;
    }
    setState(() {
      _fileName = f.name;
      _fileBytes = f.bytes;
    });
  }

  Future<void> _uploadPayment() async {
    if (_fileBytes == null) {
      showApiError(
          context, ApiException('Pilih file bukti pembayaran terlebih dahulu.'));
      return;
    }
    final digits = _amount.text.replaceAll(RegExp(r'[^0-9]'), '');
    final amount = num.tryParse(digits);
    if (amount == null || amount <= 0) {
      showApiError(context, ApiException('Nominal pembayaran harus lebih dari 0.'));
      return;
    }

    setState(() => _uploading = true);
    try {
      final res = await api.post('/api/orders/${widget.orderId}/payment', {
        'amount_paid': amount,
        'payment_method': 'bank_transfer',
        'file_name': _fileName,
        'file_base64': base64Encode(_fileBytes!),
      });
      if (!mounted) return;
      showSuccess(context, '${res['message'] ?? 'Bukti pembayaran terkirim.'}');
      setState(() {
        _fileName = null;
        _fileBytes = null;
      });
      await _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  // -------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Detail Pesanan',
      current: 'orders',
      child: _loading
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator(),
              ),
            )
          : _order == null
              ? ContentWidth(
                  child: emptyState(
                      Icons.search_off, 'Pesanan tidak ditemukan.'))
              : SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: ContentWidth(child: _detail()),
                ),
    );
  }

  Widget _detail() {
    final order = _order!;
    final status = '${order['status']}';
    final auth = context.watch<AuthState>();
    // Individual bayar saat pending; corporate juga saat verified
    // (server yang menolak bila aturan tidak terpenuhi).
    final canPay = _payment == null &&
        (status == 'pending' ||
            (auth.isCorporate && status == 'verified'));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // --- Aksi ---
        Wrap(
          spacing: 2,
          runSpacing: 0,
          children: [
            TextButton.icon(
              onPressed: () => context.go('/orders'),
              icon: const Icon(Icons.arrow_back, size: 18),
              label: const Text('Daftar Pesanan'),
            ),
            if (status == 'pending')
              TextButton.icon(
                onPressed: _busy ? null : () => _cancel(order),
                icon: const Icon(Icons.cancel_outlined, size: 18),
                label: const Text('Batalkan Pesanan'),
                style: TextButton.styleFrom(
                    foregroundColor: Colors.red.shade700),
              ),
            if (status == 'completed')
              TextButton.icon(
                onPressed: _busy ? null : _repeat,
                icon: const Icon(Icons.replay, size: 18),
                label: const Text('Ulangi Pesanan'),
              ),
            if (status == 'completed')
              TextButton.icon(
                onPressed: _busy ? null : _showInvoice,
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: const Text('Lihat Invoice'),
              ),
          ],
        ),
        const SizedBox(height: 4),

        // --- Info utama ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('${order['order_number']}',
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.bold)),
                    statusBadge(status, orderStatusLabel(status)),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: (auth.isCorporate ? kPrimary : kAccent)
                            .withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        auth.isCorporate ? 'Perusahaan' : 'Individu',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: auth.isCorporate
                              ? kPrimaryDark
                              : Colors.orange.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _kv('Tanggal', formatTanggal(order['created_at'])),
                if (order['due_date'] != null)
                  _kv('Jatuh Tempo', formatTanggal(order['due_date'])),
                _kv('Alamat Kirim', '${order['shipping_address'] ?? '-'}'),
                if ('${order['notes'] ?? ''}'.isNotEmpty)
                  _kv('Catatan', '${order['notes']}'),
                _kv('Total', formatRupiah(order['total_amount']),
                    highlight: true),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // --- Rincian item ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Rincian Produk',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 10),
                if (_items.isEmpty)
                  emptyState(Icons.remove_shopping_cart,
                      'Tidak ada produk pada pesanan ini.')
                else ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('Produk')),
                        DataColumn(label: Text('Kode')),
                        DataColumn(label: Text('Qty'), numeric: true),
                        DataColumn(label: Text('Harga'), numeric: true),
                        DataColumn(label: Text('Subtotal'), numeric: true),
                      ],
                      rows: [
                        for (final raw in _items)
                          _itemRow(raw as Map<String, dynamic>),
                      ],
                    ),
                  ),
                  const Divider(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      const Text('Jumlah Total'),
                      const SizedBox(width: 12),
                      Text(formatRupiah(order['total_amount']),
                          style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: kPrimary)),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // --- Pembayaran ---
        if (canPay)
          _paymentForm(order)
        else if (_payment != null)
          _paymentInfo()
        else if (status != 'completed' && status != 'cancelled')
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Pembayaran untuk pesanan ini belum tersedia (status "${orderStatusLabel(status)}").',
                style:
                    TextStyle(fontSize: 13, color: Colors.blueGrey.shade600),
              ),
            ),
          ),

        const SizedBox(height: 12),

        // --- Riwayat status ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Riwayat Status',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                if (_logs.isEmpty)
                  Text('Belum ada riwayat perubahan status.',
                      style: TextStyle(color: Colors.blueGrey.shade600))
                else
                  for (final raw in _logs) _logRow(raw as Map<String, dynamic>),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  DataRow _itemRow(Map<String, dynamic> item) {
    return DataRow(cells: [
      DataCell(Text('${item['product_name']}')),
      DataCell(Text('${item['product_code']}',
          style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade600))),
      DataCell(Text('${item['quantity']}')),
      DataCell(Text(formatRupiah(item['unit_price']))),
      DataCell(Text(formatRupiah(item['subtotal']))),
    ]);
  }

  Widget _kv(String label, String value, {bool highlight = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(label,
                style: TextStyle(
                    fontSize: 13, color: Colors.blueGrey.shade600)),
          ),
          Expanded(
            child: Text(
              value,
              style: highlight
                  ? const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: kPrimary,
                      fontSize: 16)
                  : const TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _logRow(Map<String, dynamic> log) {
    final oldStatus = log['old_status'] == null
        ? 'Dibuat'
        : orderStatusLabel('${log['old_status']}');
    final newStatus = orderStatusLabel('${log['new_status']}');
    final notes = '${log['notes'] ?? ''}';
    final changedBy = log['changed_by'];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Icon(Icons.circle,
                size: 10, color: statusColor('${log['new_status']}')),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$oldStatus → $newStatus',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600)),
                if (notes.isNotEmpty)
                  Text(notes,
                      style: TextStyle(
                          fontSize: 12, color: Colors.blueGrey.shade600)),
                Text(
                  '${formatWaktu(log['created_at'])}'
                  '${changedBy != null ? ' · Pengguna #$changedBy' : ''}',
                  style: TextStyle(
                      fontSize: 11, color: Colors.blueGrey.shade400),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _paymentForm(Map<String, dynamic> order) {
    final auth = context.watch<AuthState>();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Unggah Bukti Pembayaran',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(
              auth.isCorporate
                  ? 'Status "${orderStatusLabel(order['status'])}" · Jatuh tempo ${order['due_date'] == null ? '-' : formatTanggal(order['due_date'])}. Pilih file bukti (jpg/jpeg/png/pdf, maksimal 2 MB).'
                  : 'Status "${orderStatusLabel(order['status'])}". Pilih file bukti (jpg/jpeg/png/pdf, maksimal 2 MB).',
              style: TextStyle(fontSize: 13, color: Colors.blueGrey.shade600),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _amount,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Nominal pembayaran *',
                prefixText: 'Rp ',
              ),
            ),
            const SizedBox(height: 12),
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Metode pembayaran',
              ),
              child: const Text('Transfer Bank (bank_transfer)'),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: _uploading ? null : _pickFile,
                  icon: const Icon(Icons.attach_file, size: 18),
                  label: Text(_fileName ?? 'Pilih File'),
                ),
                FilledButton.icon(
                  onPressed: _uploading ? null : _uploadPayment,
                  icon: _uploading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.upload, size: 18),
                  label: const Text('Kirim Bukti Pembayaran'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _paymentInfo() {
    final p = _payment!;
    final status = '${p['status']}';
    final proof = '${p['payment_proof_url'] ?? ''}';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Pembayaran',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                statusBadge(status, paymentStatusLabels[status] ?? status),
                Text('Nominal: ${formatRupiah(p['amount_paid'])}',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                Text('${p['payment_method'] ?? '-'}',
                    style: TextStyle(
                        fontSize: 13, color: Colors.blueGrey.shade600)),
                Text('Dikirim ${formatWaktu(p['created_at'])}',
                    style: TextStyle(
                        fontSize: 13, color: Colors.blueGrey.shade600)),
                if (proof.isNotEmpty)
                  TextButton.icon(
                    onPressed: () =>
                        web.window.open(mediaUrl(proof), '_blank'),
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: const Text('Lihat Bukti'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ================================================================ INVOICE

/// Dialog invoice pesanan selesai (`GET /api/orders/<id>/invoice`).
class _InvoiceDialog extends StatelessWidget {
  final Map<String, dynamic> data;
  const _InvoiceDialog({required this.data});

  @override
  Widget build(BuildContext context) {
    final order = data['order'] as Map<String, dynamic>? ?? {};
    final items = data['items'] as List<dynamic>? ?? [];
    final payment = data['payment'] as Map<String, dynamic>?;
    final customer = data['customer'] as Map<String, dynamic>? ?? {};
    final address = (customer['address'] ?? customer['company_address']) ?? '-';

    return AlertDialog(
      title: Text('Invoice ${order['order_number'] ?? ''}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // --- Pelanggan ---
              const Text('Pelanggan',
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              _line('Nama', '${customer['nama_lengkap'] ?? '-'}'),
              if ('${customer['company_name'] ?? ''}'.isNotEmpty)
                _line('Perusahaan', '${customer['company_name']}'),
              _line('Alamat', '$address'),
              if ('${customer['city'] ?? ''}'.isNotEmpty)
                _line('Kota', '${customer['city']}'),
              if ('${customer['postal_code'] ?? ''}'.isNotEmpty)
                _line('Kode Pos', '${customer['postal_code']}'),

              const Divider(height: 22),

              // --- Pesanan ---
              const Text('Pesanan',
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              _line('No. Pesanan', '${order['order_number'] ?? '-'}'),
              _line('Tanggal', formatTanggal(order['created_at'])),
              _line('Status', orderStatusLabel('${order['status']}')),
              if (order['due_date'] != null)
                _line('Jatuh Tempo', formatTanggal(order['due_date'])),
              _line('Alamat Kirim', '${order['shipping_address'] ?? '-'}'),

              const Divider(height: 22),

              // --- Item ---
              const Text('Rincian Produk',
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Table(
                columnWidths: const {
                  0: FlexColumnWidth(),
                  1: FixedColumnWidth(48),
                  2: FixedColumnWidth(110),
                  3: FixedColumnWidth(120),
                },
                border: TableBorder.all(color: const Color(0xFFCFD8DC)),
                children: [
                  TableRow(
                    decoration: const BoxDecoration(color: Color(0xFFECEFF1)),
                    children: [
                      _th('Produk'),
                      _th('Qty', right: true),
                      _th('Harga', right: true),
                      _th('Subtotal', right: true),
                    ],
                  ),
                  for (final raw in items)
                    _itemRow(raw as Map<String, dynamic>),
                ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  const Text('Total',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(width: 12),
                  Text(formatRupiah(order['total_amount']),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: kPrimary)),
                ],
              ),

              if (payment != null) ...[
                const Divider(height: 22),
                const Text('Pembayaran',
                    style: TextStyle(
                        fontSize: 14, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                _line(
                    'Status',
                    paymentStatusLabels['${payment['status']}'] ??
                        '${payment['status']}'),
                _line('Nominal', formatRupiah(payment['amount_paid'])),
                _line('Metode', '${payment['payment_method'] ?? '-'}'),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Tutup'),
        ),
        FilledButton.icon(
          onPressed: () {
            final d = data;
            Navigator.pop(context);
            printDocument(invoiceHtml(
              title: 'Invoice ${d['order']?['order_number'] ?? ''}',
              order: (d['order'] as Map<String, dynamic>?) ?? {},
              items: (d['items'] as List<dynamic>? ?? const []),
              payment: d['payment'] as Map<String, dynamic>?,
              customer: (d['customer'] as Map<String, dynamic>?) ?? {},
            ));
          },
          icon: const Icon(Icons.print, size: 18),
          label: const Text('Cetak'),
        ),
      ],
    );
  }

  Widget _line(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(label,
                style: TextStyle(
                    fontSize: 12.5, color: Colors.blueGrey.shade600)),
          ),
          const Text(': '),
          Expanded(
              child: Text(value,
                  style: const TextStyle(fontSize: 12.5))),
        ],
      ),
    );
  }

  TableRow _itemRow(Map<String, dynamic> item) {
    return TableRow(children: [
      _td('${item['product_name']}'),
      _td('${item['quantity']}', right: true),
      _td(formatRupiah(item['unit_price']), right: true),
      _td(formatRupiah(item['subtotal']), right: true),
    ]);
  }

  Widget _th(String text, {bool right = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Text(text,
          textAlign: right ? TextAlign.right : TextAlign.left,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
    );
  }

  Widget _td(String text, {bool right = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Text(text,
          textAlign: right ? TextAlign.right : TextAlign.left,
          style: const TextStyle(fontSize: 12)),
    );
  }
}
