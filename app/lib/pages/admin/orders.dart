import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:web/web.dart' as web;

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/print.dart';
import '../shell.dart';

/// Peta transisi status pesanan — server menolak selain ini dengan 400.
const Map<String, List<String>> _allowedTransitions = {
  'pending': ['verified', 'cancelled'],
  'verified': ['processing', 'cancelled'],
  'processing': ['ready_to_ship', 'cancelled'],
  'ready_to_ship': ['shipped', 'cancelled'],
  'shipped': ['completed'],
  'completed': <String>[],
  'cancelled': <String>[],
};

/// `2026-07-09` (format yang diminta server untuk filter & due_date).
String _isoDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

// =========================================================== DAFTAR PESANAN

class AdminOrdersPage extends StatefulWidget {
  const AdminOrdersPage({super.key});

  @override
  State<AdminOrdersPage> createState() => _AdminOrdersPageState();
}

class _AdminOrdersPageState extends State<AdminOrdersPage> {
  List<Map<String, dynamic>> _orders = const [];
  bool _loading = true;

  // Filter
  String _status = '';
  String _customerType = '';
  String? _dateFrom;
  String? _dateTo;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await api.get('/api/admin/orders', query: {
        if (_status.isNotEmpty) 'status': _status,
        if (_customerType.isNotEmpty) 'customer_type': _customerType,
        if (_dateFrom != null) 'date_from': _dateFrom!,
        if (_dateTo != null) 'date_to': _dateTo!,
      });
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

  bool get _hasFilter =>
      _status.isNotEmpty ||
      _customerType.isNotEmpty ||
      _dateFrom != null ||
      _dateTo != null;

  Future<void> _pickDate({required bool from}) async {
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (d == null || !mounted) return;
    setState(() {
      if (from) {
        _dateFrom = _isoDate(d);
      } else {
        _dateTo = _isoDate(d);
      }
    });
    _load();
  }

  void _reset() {
    setState(() {
      _status = '';
      _customerType = '';
      _dateFrom = null;
      _dateTo = null;
    });
    _load();
  }

  Future<bool> _confirm(String message,
      {String label = 'Ya, lanjutkan', bool danger = true}) async {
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

  /// Export CSV: ambil teks lalu tampilkan dialog agar bisa disalin.
  Future<void> _exportCsv() async {
    setState(() => _loading = true);
    try {
      final (csv, _) = await api.getText('/api/admin/orders/export');
      if (!mounted) return;
      setState(() => _loading = false);
      if (!context.mounted) return;
      showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Export CSV Pesanan'),
          content: SizedBox(
            width: 640,
            child: SingleChildScrollView(
              child: SelectableText(
                csv,
                style: const TextStyle(
                    fontFamily: 'monospace', fontSize: 12, height: 1.5),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Tutup'),
            ),
            FilledButton.icon(
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('Salin'),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: csv));
                if (c.mounted) showSuccess(c, 'CSV disalin ke papan klip.');
              },
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showApiError(context, e);
      }
    }
  }

  Future<void> _deleteAll() async {
    final ok = await _confirm(
      'Hapus SEMUA pesanan ke Sampah? Pesanan masih bisa dipulihkan '
      'dari menu Sampah.',
      label: 'Hapus Semua',
    );
    if (!ok || !mounted) return;
    try {
      final res = await api.post('/api/admin/orders/delete-all');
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
      title: 'Kelola Pesanan',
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
                child: _body(),
              ),
            ),
    );
  }

  Widget _dropdown(
    String label,
    String value,
    List<(String, String)> options,
    ValueChanged<String?> onChanged,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label,
            style:
                TextStyle(fontSize: 13, color: Colors.blueGrey.shade700)),
        const SizedBox(width: 8),
        DropdownButton<String>(
          value: value,
          isDense: true,
          items: [
            for (final o in options)
              DropdownMenuItem(value: o.$1, child: Text(o.$2)),
          ],
          onChanged: onChanged,
        ),
      ],
    );
  }

  Widget _body() {
    return ContentWidth(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // --- Bar filter ---
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 16,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _dropdown(
                        'Status:',
                        _status,
                        [
                          ('', 'Semua'),
                          for (final e in orderStatusLabels.entries)
                            (e.key, e.value),
                        ],
                        (v) {
                          setState(() => _status = v ?? '');
                          _load();
                        },
                      ),
                      _dropdown(
                        'Tipe:',
                        _customerType,
                        const [
                          ('', 'Semua'),
                          ('individual', 'Individu'),
                          ('corporate', 'Perusahaan'),
                        ],
                        (v) {
                          setState(() => _customerType = v ?? '');
                          _load();
                        },
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _pickDate(from: true),
                        icon: const Icon(Icons.calendar_today, size: 16),
                        label: Text(_dateFrom ?? 'Dari tanggal'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _pickDate(from: false),
                        icon: const Icon(Icons.calendar_today, size: 16),
                        label: Text(_dateTo ?? 'Sampai tanggal'),
                      ),
                      if (_hasFilter)
                        TextButton.icon(
                          onPressed: _reset,
                          icon: const Icon(Icons.close, size: 16),
                          label: const Text('Reset filter'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('${_orders.length} pesanan ditemukan',
                      style: TextStyle(
                          fontSize: 12.5, color: Colors.blueGrey.shade600)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // --- Aksi massal ---
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.tonalIcon(
                onPressed: _exportCsv,
                icon: const Icon(Icons.download_outlined, size: 18),
                label: const Text('Export CSV'),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.red.shade700,
                  foregroundColor: Colors.white,
                ),
                onPressed: _deleteAll,
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: const Text('Hapus Semua (ke Sampah)'),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // --- Daftar pesanan ---
          if (_orders.isEmpty)
            emptyState(Icons.receipt_long_outlined,
                'Tidak ada pesanan yang cocok dengan filter Anda.')
          else
            Column(
              children: [for (final o in _orders) _orderCard(o)],
            ),
          const SizedBox(height: 24),
        ],
      ),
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
                  Text('Pelanggan #${o['customer_id']}'),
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
              const SizedBox(height: 8),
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
                  const Icon(Icons.chevron_right,
                      size: 18, color: Colors.blueGrey),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ======================================================== DETAIL PESANAN

class AdminOrderDetailPage extends StatefulWidget {
  final int orderId;
  const AdminOrderDetailPage({super.key, required this.orderId});

  @override
  State<AdminOrderDetailPage> createState() => _AdminOrderDetailPageState();
}

class _AdminOrderDetailPageState extends State<AdminOrderDetailPage> {
  Map<String, dynamic> _data = const {};
  bool _loading = true;
  bool _saving = false;

  // Form ubah status
  String? _newStatus;
  String? _dueDate;
  final _notes = TextEditingController();
  final _dueCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _notes.dispose();
    _dueCtrl.dispose();
    super.dispose();
  }

  Map<String, dynamic> get _order =>
      (_data['order'] as Map<String, dynamic>?) ?? const {};

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await api.get('/api/admin/orders/${widget.orderId}');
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

  Future<bool> _confirm(String message,
      {String label = 'Ya, lanjutkan', bool danger = true}) async {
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

  Future<void> _pickDueDate() async {
    final initial = DateTime.now().add(const Duration(days: 14));
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
    );
    if (d == null || !mounted) return;
    setState(() {
      _dueDate = _isoDate(d);
      _dueCtrl.text = _isoDate(d);
    });
  }

  bool get _isCorporate => '${_order['customer_type']}' == 'corporate';

  Future<void> _changeStatus() async {
    if (_newStatus == null || _newStatus!.isEmpty) {
      showApiError(context, ApiException('Pilih status baru terlebih dahulu.'));
      return;
    }
    if (_newStatus == 'verified' &&
        _isCorporate &&
        (_dueDate == null || _dueDate!.isEmpty)) {
      showApiError(context,
          ApiException('Tanggal jatuh tempo wajib diisi untuk pesanan perusahaan.'));
      return;
    }
    setState(() => _saving = true);
    try {
      final body = <String, dynamic>{'status': _newStatus};
      if (_notes.text.trim().isNotEmpty) body['notes'] = _notes.text.trim();
      if (_newStatus == 'verified' && _isCorporate) body['due_date'] = _dueDate;
      final res = await api.post(
          '/api/admin/orders/${widget.orderId}/status', body);
      if (!mounted) return;
      showSuccess(context, '${res['message']}');
      setState(() {
        _newStatus = null;
        _dueDate = null;
        _notes.clear();
        _dueCtrl.clear();
      });
      _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final ok = await _confirm(
      'Kirim pesanan ini ke Sampah? Data masih bisa dipulihkan '
      'dari menu Sampah.',
      label: 'Hapus (ke Sampah)',
    );
    if (!ok || !mounted) return;
    try {
      final res = await api.post('/api/admin/orders/${widget.orderId}/delete');
      if (!mounted) return;
      showSuccess(context, '${res['message']}');
      _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _restore() async {
    try {
      final res =
          await api.post('/api/admin/orders/${widget.orderId}/restore');
      if (!mounted) return;
      showSuccess(context, '${res['message']}');
      _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _printPo() async {
    try {
      final res = await api.get('/api/admin/orders/${widget.orderId}/print-po');
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => _PoPrintDialog(data: res),
      );
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  /// Cetak invoice pesanan yang sudah selesai (individual & corporate).
  /// Data sudah ada di halaman detail, tidak perlu ambil ulang dari server.
  Future<void> _printInvoice() async {
    final order = _order;
    final items =
        (_data['items'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>();
    final payment = _data['payment'] as Map<String, dynamic>?;
    final customerRaw = _data['customer'] as Map<String, dynamic>?;
    final company = _data['company'] as Map<String, dynamic>?;
    final customer = <String, dynamic>{
      'full_name': customerRaw?['full_name'],
      'nama_lengkap': customerRaw?['full_name'],
      'address': order['shipping_address'] ?? '-',
      'city': company?['city'] ?? '',
      'postal_code': company?['postal_code'] ?? '',
      'company_name': company?['company_name'] ?? '',
      'company_address': company?['company_address'] ?? '',
    };
    if (!mounted) return;
    printDocument(invoiceHtml(
      title: 'Invoice ${order['order_number'] ?? ''}',
      order: order,
      items: items,
      payment: payment,
      customer: customer,
    ));
  }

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
          : _order.isEmpty
              ? emptyState(Icons.search_off, 'Pesanan tidak ditemukan.')
              : SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: _body(),
                ),
    );
  }

  Widget _kv(String label, dynamic value) {
    final v = (value == null || '$value'.isEmpty) ? '-' : '$value';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 160,
            child: Text(label,
                style: TextStyle(color: Colors.blueGrey.shade600)),
          ),
          Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w500))),
        ],
      ),
    );
  }

  Widget _body() {
    final order = _order;
    final status = '${order['status']}';
    final deleted = order['deleted_at'] != null;
    final items =
        (_data['items'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>();
    final logs =
        (_data['logs'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>();
    final payment = _data['payment'] as Map<String, dynamic>?;
    final customer = _data['customer'] as Map<String, dynamic>?;
    final company = _data['company'] as Map<String, dynamic>?;
    final transitions = _allowedTransitions[status] ?? const <String>[];

    return ContentWidth(
      maxWidth: 1000,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextButton.icon(
            onPressed: () => context.go('/admin/orders'),
            icon: const Icon(Icons.arrow_back, size: 18),
            label: const Text('Kembali ke daftar pesanan'),
          ),

          // --- Ringkasan + aksi ---
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text('${order['order_number']}',
                                style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold)),
                            statusBadge(status, orderStatusLabel(status)),
                            if (deleted)
                              Chip(
                                avatar: Icon(Icons.delete_outline,
                                    size: 16, color: Colors.red.shade700),
                                label: const Text('Di Sampah'),
                                backgroundColor: Colors.red.shade50,
                                side: BorderSide(
                                    color: Colors.red.shade300, width: 1),
                              ),
                          ],
                        ),
                      ),
                      if (deleted)
                        FilledButton.tonalIcon(
                          onPressed: _restore,
                          icon: const Icon(Icons.settings_backup_restore,
                              size: 18),
                          label: const Text('Pulihkan'),
                        )
                      else ...[
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red.shade700,
                            side: BorderSide(color: Colors.red.shade300),
                          ),
                          onPressed: _delete,
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text('Hapus (ke Sampah)'),
                        ),
                        if (_isCorporate) ...[
                          const SizedBox(width: 8),
                          FilledButton.tonalIcon(
                            onPressed: _printPo,
                            icon: const Icon(Icons.print_outlined, size: 18),
                            label: const Text('Cetak PO'),
                          ),
                        ],
                        if (status == 'completed') ...[
                          const SizedBox(width: 8),
                          FilledButton.tonalIcon(
                            onPressed: _printInvoice,
                            icon: const Icon(Icons.receipt_long_outlined,
                                size: 18),
                            label: const Text('Cetak Invoice'),
                          ),
                        ],
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // --- Info pesanan & pelanggan ---
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Informasi Pesanan',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const Divider(height: 20),
                  _kv('Nomor Pesanan', order['order_number']),
                  _kv('Tipe Pelanggan',
                      '${order['customer_type']}' == 'corporate'
                          ? 'Perusahaan'
                          : 'Individu'),
                  _kv('Nama Lengkap', customer?['full_name']),
                  _kv('Email', customer?['email']),
                  _kv('Telepon', customer?['phone_number']),
                  if (company != null) ...[
                    const Divider(height: 20),
                    const Text('Data Perusahaan',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    _kv('Nama Perusahaan', company['company_name']),
                    _kv('Nama PIC', company['pic_name']),
                    _kv('Telepon PIC', company['pic_phone']),
                    _kv('Email PIC', company['pic_email']),
                  ],
                  const Divider(height: 20),
                  _kv('Alamat Pengiriman', order['shipping_address']),
                  _kv('Catatan', order['notes']),
                  _kv('Jatuh Tempo', formatTanggal(order['due_date'])),
                  _kv('Dibuat', formatWaktu(order['created_at'])),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text('Total',
                          style: TextStyle(
                              fontSize: 14, color: Colors.blueGrey)),
                      const Spacer(),
                      Text(formatRupiah(order['total_amount']),
                          style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: kPrimary)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // --- Item pesanan ---
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Rincian Produk',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  if (items.isEmpty)
                    Text('Tidak ada item.',
                        style: TextStyle(color: Colors.blueGrey.shade500))
                  else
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
                          for (final it in items)
                            DataRow(cells: [
                              DataCell(Text('${it['product_name']}')),
                              DataCell(Text('${it['product_code']}')),
                              DataCell(Text('${it['quantity']}')),
                              DataCell(Text(formatRupiah(it['unit_price']))),
                              DataCell(Text(formatRupiah(it['subtotal']))),
                            ]),
                        ],
                      ),
                    ),
                ],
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
                  if (logs.isEmpty)
                    Text('Belum ada perubahan status.',
                        style: TextStyle(color: Colors.blueGrey.shade500))
                  else
                    Column(
                      children: [
                        for (final l in logs)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(Icons.timeline,
                                    size: 18,
                                    color: statusColor('${l['new_status']}')),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(orderStatusLabel(
                                              '${l['old_status']}')),
                                          const Icon(Icons.arrow_forward,
                                              size: 14),
                                          Text(
                                            orderStatusLabel(
                                                '${l['new_status']}'),
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w600),
                                          ),
                                          Text(
                                            formatWaktu(l['created_at']),
                                            style: TextStyle(
                                                fontSize: 12,
                                                color:
                                                    Colors.blueGrey.shade500),
                                          ),
                                        ],
                                      ),
                                      if (l['notes'] != null &&
                                          '${l['notes']}'.isNotEmpty)
                                        Text('${l['notes']}',
                                            style: TextStyle(
                                                fontSize: 13,
                                                color: Colors
                                                    .blueGrey.shade600)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // --- Pembayaran ---
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Pembayaran',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  if (payment == null)
                    Text('Belum ada pembayaran yang diterima.',
                        style: TextStyle(color: Colors.blueGrey.shade500))
                  else ...[
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        statusBadge(
                          '${payment['status']}',
                          paymentStatusLabels['${payment['status']}'] ??
                              '${payment['status']}',
                        ),
                        Text(formatRupiah(payment['amount_paid']),
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 16)),
                        Text('Metode: ${payment['payment_method'] ?? '-'}'),
                      ],
                    ),
                    const SizedBox(height: 6),
                    _kv('Diverifikasi', formatWaktu(payment['verified_at'])),
                    if (payment['payment_proof_url'] != null &&
                        '${payment['payment_proof_url']}'.isNotEmpty)
                      TextButton.icon(
                        onPressed: () => web.window.open(
                            mediaUrl('${payment['payment_proof_url']}'),
                            '_blank'),
                        icon: const Icon(Icons.open_in_new, size: 18),
                        label: const Text('Lihat Bukti Pembayaran'),
                      ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // --- Ubah status ---
          if (transitions.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Ubah Status Pesanan',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(
                      'Status saat ini: ${orderStatusLabel(status)}',
                      style: TextStyle(
                          fontSize: 13, color: Colors.blueGrey.shade600),
                    ),
                    const SizedBox(height: 14),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: DropdownButton<String>(
                        value: _newStatus,
                        isExpanded: true,
                        hint: const Text('Pilih status baru'),
                        items: [
                          for (final s in transitions)
                            DropdownMenuItem(
                              value: s,
                              child: Text(orderStatusLabel(s)),
                            ),
                        ],
                        onChanged: (v) => setState(() {
                          _newStatus = v;
                          if (!(v == 'verified' && _isCorporate)) {
                            _dueDate = null;
                            _dueCtrl.clear();
                          }
                        }),
                      ),
                    ),
                    if (_newStatus == 'verified' && _isCorporate) ...[
                      const SizedBox(height: 14),
                      TextField(
                        controller: _dueCtrl,
                        readOnly: true,
                        onTap: _pickDueDate,
                        decoration: const InputDecoration(
                          labelText: 'Jatuh Tempo (due_date) *',
                          hintText: 'yyyy-MM-dd',
                          suffixIcon: Icon(Icons.calendar_today, size: 18),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    TextField(
                      controller: _notes,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Catatan (opsional)',
                        hintText: 'Alasan / keterangan perubahan status…',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: _saving ? null : _changeStatus,
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.save_outlined, size: 18),
                      label: const Text('Simpan Status'),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

// ============================================================= DOKUMEN PO

class _PoPrintDialog extends StatelessWidget {
  final Map<String, dynamic> data;
  const _PoPrintDialog({required this.data});

  @override
  Widget build(BuildContext context) {
    final order = (data['order'] as Map<String, dynamic>?) ?? const {};
    final po = (data['po'] as Map<String, dynamic>?);
    final items =
        (data['items'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>();
    final company = (data['company'] as Map<String, dynamic>?);
    final contact = (data['company_contact'] as Map<String, dynamic>?);

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Container(
          color: Colors.white,
          padding: const EdgeInsets.all(24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Kop surat
                Center(
                  child: Column(
                    children: [
                      const Text('CV SBT',
                          style: TextStyle(
                              fontSize: 24, fontWeight: FontWeight.bold)),
                      Text('Supplier Bahan Tekstil & Industri',
                          style: TextStyle(
                              fontSize: 13,
                              color: Colors.blueGrey.shade700)),
                      const SizedBox(height: 4),
                      Text('Surabaya, Indonesia',
                          style: TextStyle(
                              fontSize: 12,
                              color: Colors.blueGrey.shade600)),
                    ],
                  ),
                ),
                const Divider(height: 24),
                const Center(
                  child: Text('PURCHASE ORDER',
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 2)),
                ),
                const SizedBox(height: 16),

                // Data perusahaan & pesanan
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Diterbitkan untuk:',
                              style: TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 13)),
                          const SizedBox(height: 4),
                          Text('${company?['company_name'] ?? '-'}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold)),
                          Text('${company?['company_address'] ?? '-'}'),
                          Text('Kota: ${company?['city'] ?? '-'} — Kode Pos: ${company?['postal_code'] ?? '-'}'),
                          const SizedBox(height: 6),
                          if (contact != null) ...[
                            Text('PIC: ${contact['full_name'] ?? '-'}'),
                            Text('Telp: ${contact['phone_number'] ?? '-'}'),
                            Text('Email: ${contact['email'] ?? '-'}'),
                          ] else if (company != null) ...[
                            Text('PIC: ${company['pic_name'] ?? '-'}'),
                            Text('Telp: ${company['pic_phone'] ?? '-'}'),
                            Text('Email: ${company['pic_email'] ?? '-'}'),
                          ],
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _kv('No. Pesanan', '${order['order_number'] ?? '-'}'),
                          _kv('No. PO', '${po?['po_number'] ?? '-'}'),
                          _kv('Tanggal', formatWaktu(order['created_at'])),
                          _kv('Jatuh Tempo', formatTanggal(order['due_date'])),
                          _kv('Tipe', '${order['customer_type'] ?? '-'}'),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Tabel item
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columnSpacing: 32,
                    columns: const [
                      DataColumn(label: Text('Produk')),
                      DataColumn(label: Text('Kode')),
                      DataColumn(label: Text('Qty'), numeric: true),
                      DataColumn(label: Text('Harga'), numeric: true),
                      DataColumn(label: Text('Subtotal'), numeric: true),
                    ],
                    rows: [
                      for (final it in items)
                        DataRow(cells: [
                          DataCell(Text('${it['product_name']}')),
                          DataCell(Text('${it['product_code']}')),
                          DataCell(Text('${it['quantity']}')),
                          DataCell(Text(formatRupiah(it['unit_price']))),
                          DataCell(Text(formatRupiah(it['subtotal']))),
                        ]),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Spacer(),
                    Text('Total: ',
                        style: TextStyle(color: Colors.blueGrey.shade700)),
                    Text(
                      formatRupiah(order['total_amount']),
                      style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: kPrimary),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Status: ${orderStatusLabel('${order['status']}')}',
                  style: TextStyle(fontSize: 13, color: Colors.blueGrey.shade700),
                ),
                const SizedBox(height: 20),

                // Tombol dialog
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Tutup'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        printDocument(poHtml(
                          title: 'PO ${data['po']?['po_number'] ?? ''}',
                          order: (data['order'] as Map<String, dynamic>?) ?? {},
                          po: data['po'] as Map<String, dynamic>?,
                          items: (data['items'] as List<dynamic>? ?? const []),
                          company:
                              (data['company'] as Map<String, dynamic>?) ?? {},
                          contact: (data['company_contact']
                                  as Map<String, dynamic>?) ??
                              {},
                        ));
                      },
                      icon: const Icon(Icons.print_outlined, size: 18),
                      label: const Text('Cetak'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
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
            width: 90,
            child: Text(label,
                style: TextStyle(fontSize: 13, color: Colors.blueGrey.shade600)),
          ),
          Expanded(
            child: Text(value,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w500)),
          ),
        ],
      ),
    );
  }
}
