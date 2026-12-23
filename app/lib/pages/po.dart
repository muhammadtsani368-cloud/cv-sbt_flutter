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
import 'catalog.dart';
import 'shell.dart';

// ============================================================== DAFTAR PO

/// Daftar Purchase Order perusahaan (`GET /api/po`).
class PoListPage extends StatefulWidget {
  const PoListPage({super.key});

  @override
  State<PoListPage> createState() => _PoListPageState();
}

class _PoListPageState extends State<PoListPage> {
  List<dynamic> _pos = [];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('/api/po');
      if (!mounted) return;
      setState(() {
        _pos = res['pos'] as List<dynamic>? ?? [];
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showApiError(context, e);
      }
    }
  }

  Future<void> _cancel(Map<String, dynamic> order) async {
    final number = '${order['po_number'] ?? order['order_number'] ?? '-'}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Batalkan PO?'),
        content: Text(
            'Purchase Order $number akan dibatalkan. Tindakan ini tidak dapat dibatalkan kembali.'),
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
      final res = await api.post('/api/po/${order['id']}/cancel');
      if (!mounted) return;
      showSuccess(context, '${res['message'] ?? 'PO dibatalkan.'}');
      await _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _repeat(Map<String, dynamic> order) async {
    setState(() => _busy = true);
    try {
      final res = await api.post('/api/po/${order['id']}/repeat');
      if (!mounted) return;
      showSuccess(context, '${res['message'] ?? 'PO baru berhasil dibuat.'}');
      final newId = res['order_id'];
      if (!mounted) return;
      context.go(newId != null ? '/po/$newId' : '/po');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Purchase Order',
      current: 'po',
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: ContentWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${_pos.length} purchase order terdaftar',
                            style:
                                TextStyle(color: Colors.blueGrey.shade600),
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: () => context.go('/po/new'),
                          icon: const Icon(Icons.add),
                          label: const Text('Buat PO Baru'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_pos.isEmpty)
                      emptyState(
                        Icons.description_outlined,
                        'Belum ada purchase order. Tekan "Buat PO Baru" untuk membuat yang pertama.',
                      )
                    else
                      for (final raw in _pos)
                        _poCard(raw as Map<String, dynamic>),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _poCard(Map<String, dynamic> item) {
    final order = item['order'] as Map<String, dynamic>? ?? {};
    final po = item['po'] as Map<String, dynamic>?;
    final items = item['items'] as List<dynamic>? ?? const [];
    final status = '${order['status']}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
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
                  Text(
                    po != null ? '${po['po_number']}' : '${order['order_number']}',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  statusBadge(status, orderStatusLabel(status)),
                  if (po != null)
                    statusBadge(
                      '${po['status']}',
                      poStatusLabels['${po['status']}'] ?? '${po['status']}',
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 18,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _meta(Icons.calendar_today_outlined,
                      'Dibuat ${formatTanggal(order['created_at'])}'),
                  _meta(Icons.payments_outlined,
                      formatRupiah(order['total_amount'])),
                  _meta(Icons.place_outlined,
                      '${order['shipping_address'] ?? '-'}'),
                ],
              ),
              if (items.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final raw in items.take(3))
                      _poItemPreview(raw as Map<String, dynamic>),
                    if (items.length > 3)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.blueGrey.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '+${items.length - 3} produk lainnya',
                          style: TextStyle(
                              fontSize: 12, color: Colors.blueGrey.shade700),
                        ),
                      ),
                  ],
                ),
              ],
              const Divider(height: 22),
              Wrap(
                spacing: 2,
                runSpacing: 0,
                children: [
                  TextButton.icon(
                    onPressed: () => context.go('/po/${order['id']}'),
                    icon: const Icon(Icons.visibility_outlined, size: 18),
                    label: const Text('Lihat'),
                  ),
                  if (status == 'pending')
                    TextButton.icon(
                      onPressed:
                          _busy ? null : () => context.go('/po/${order['id']}/edit'),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Edit'),
                    ),
                  if (status == 'pending')
                    TextButton.icon(
                      onPressed: _busy ? null : () => _cancel(order),
                      icon: const Icon(Icons.cancel_outlined, size: 18),
                      label: const Text('Batal'),
                      style: TextButton.styleFrom(
                          foregroundColor: Colors.red.shade700),
                    ),
                  if (status == 'completed')
                    TextButton.icon(
                      onPressed: _busy ? null : () => _repeat(order),
                      icon: const Icon(Icons.replay, size: 18),
                      label: const Text('Ulangi'),
                    ),
                  TextButton.icon(
                    onPressed: () => context.go('/po/${order['id']}/print'),
                    icon: const Icon(Icons.print_outlined, size: 18),
                    label: const Text('Cetak'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _poItemPreview(Map<String, dynamic> it) {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.blueGrey.shade50.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.blueGrey.shade100),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: ProductImage(url: it['image_url'] as String?, size: 40),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 180),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${it['product_name'] ?? '-'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600),
                ),
                Text(
                  '${it['quantity'] ?? 0}x · ${formatRupiah(it['unit_price'])}',
                  style: TextStyle(
                      fontSize: 11, color: Colors.blueGrey.shade600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _meta(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: Colors.blueGrey.shade500),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            style: TextStyle(fontSize: 13, color: Colors.blueGrey.shade700),
          ),
        ),
      ],
    );
  }
}

// =============================================================== FORM PO

/// Buat (`/po/new`) atau edit (`/po/<id>/edit`) Purchase Order.
class PoFormPage extends StatefulWidget {
  final int? orderId;
  const PoFormPage({super.key, this.orderId});

  @override
  State<PoFormPage> createState() => _PoFormPageState();
}

class _PoFormPageState extends State<PoFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _address = TextEditingController();
  final _notes = TextEditingController();
  final List<Map<String, dynamic>> _products = [];
  final Map<int, int> _qty = {};

  String _search = '';
  bool _loading = true;
  bool _saving = false;
  String? _status;

  bool get _isEdit => widget.orderId != null;

  /// Hanya PO berstatus `pending` yang boleh diedit.
  bool get _editable => !_isEdit || _status == 'pending';

  @override
  void initState() {
    super.initState();
    // Prefill alamat kirim dari profil perusahaan (bila ada).
    final profile = context.read<AuthState>().profile;
    final companyAddress = profile?['company_address'];
    if (companyAddress != null && '$companyAddress'.isNotEmpty) {
      _address.text = '$companyAddress';
    }
    _load();
  }

  @override
  void dispose() {
    _address.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final futures = <Future<Map<String, dynamic>>>[
        api.get('/api/products'),
      ];
      if (_isEdit) futures.add(api.get('/api/po/${widget.orderId}'));
      final results = await Future.wait(futures);

      // Katalog: hanya produk aktif yang boleh dipilih.
      final raw = results[0]['products'] as List<dynamic>? ?? [];
      _products
        ..clear()
        ..addAll(raw.cast<Map<String, dynamic>>().where(
          (p) => p['is_active'] == true,
        ));

      if (_isEdit && results.length > 1) {
        final detail = results[1];
        final order = detail['order'] as Map<String, dynamic>? ?? {};
        _status = '${order['status']}';
        _address.text = '${order['shipping_address'] ?? ''}';
        _notes.text = '${order['notes'] ?? ''}';

        final known = _products.map((p) => (p['id'] as num).toInt()).toSet();
        _qty.clear();
        for (final rawItem in (detail['items'] as List<dynamic>? ?? [])) {
          final item = rawItem as Map<String, dynamic>;
          final pid = (item['product_id'] as num?)?.toInt();
          final q = (item['quantity'] as num?)?.toInt() ?? 0;
          if (pid != null && q > 0 && known.contains(pid)) _qty[pid] = q;
        }
      }

      if (mounted) setState(() => _loading = false);
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showApiError(context, e);
      }
    }
  }

  Map<String, dynamic>? _byId(int id) {
    for (final p in _products) {
      if ((p['id'] as num).toInt() == id) return p;
    }
    return null;
  }

  List<Map<String, dynamic>> get _selectedItems => [
        for (final e in _qty.entries)
          if (e.value > 0) {'product_id': e.key, 'quantity': e.value},
      ];

  int get _total {
    var t = 0;
    _qty.forEach((id, q) {
      final p = _byId(id);
      if (p != null) {
        t += ((p['unit_price'] as num?)?.toInt() ?? 0) * q;
      }
    });
    return t;
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _search.trim().toLowerCase();
    if (q.isEmpty) return _products;
    return _products.where((p) {
      return '${p['product_name']}'.toLowerCase().contains(q) ||
          '${p['product_code']}'.toLowerCase().contains(q);
    }).toList();
  }

  void _setQty(int id, int value, int min) {
    setState(() {
      if (value <= 0 || value < min) {
        _qty.remove(id); // turun di bawah minimal → belum dipilih (0)
      } else {
        _qty[id] = value;
      }
    });
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final items = _selectedItems;
    if (items.isEmpty) {
      showApiError(context, ApiException('Pilih minimal 1 produk untuk PO.'));
      return;
    }

    setState(() => _saving = true);
    try {
      final body = <String, dynamic>{
        'shipping_address': _address.text.trim(),
        'items': items,
        if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
      };
      final res = _isEdit
          ? await api.post('/api/po/${widget.orderId}', body)
          : await api.post('/api/po', body);
      if (!mounted) return;
      showSuccess(
        context,
        '${res['message'] ?? (_isEdit ? 'PO berhasil diperbarui.' : 'PO berhasil dibuat.')}',
      );
      if (!mounted) return;
      if (_isEdit) {
        context.go('/po/${widget.orderId}');
      } else if (res['order_id'] != null) {
        context.go('/po/${res['order_id']}');
      } else {
        context.go('/po');
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _back() {
    if (_isEdit) {
      context.go('/po/${widget.orderId}');
    } else {
      context.go('/po');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: _isEdit ? 'Edit Purchase Order' : 'Buat Purchase Order',
      current: 'po',
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: ContentWidth(child: _body()),
            ),
    );
  }

  Widget _body() {
    if (!_editable) {
      // Status bukan pending → tidak boleh diedit.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.warning_amber_outlined,
                          color: Colors.orange.shade800),
                      const SizedBox(width: 8),
                      const Text('Tidak dapat diedit',
                          style:
                              TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'PO ini berstatus "${orderStatusLabel(_status)}" dan hanya dapat diedit saat status "Menunggu Verifikasi".',
                    style: TextStyle(color: Colors.blueGrey.shade700),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => context.go('/po/${widget.orderId}'),
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('Kembali ke Detail'),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Form(
          key: _formKey,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Alamat Pengiriman',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _address,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Alamat pengiriman *',
                      hintText: 'Nama perusahaan, jalan, kota, kode pos…',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty)
                            ? 'Alamat pengiriman wajib diisi'
                            : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _notes,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Catatan (opsional)',
                      hintText: 'Keterangan tambahan untuk PO ini…',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Pilih Produk',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Text(
                  'PO tidak memotong stok — stok ditampilkan sebagai informasi saja.',
                  style:
                      TextStyle(fontSize: 12, color: Colors.blueGrey.shade600),
                ),
                const SizedBox(height: 10),
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'Cari nama / kode produk…',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _search = v),
                ),
                const SizedBox(height: 8),
                if (_products.isEmpty)
                  emptyState(Icons.inventory_2_outlined,
                      'Tidak ada produk aktif yang tersedia.')
                else if (_filtered.isEmpty)
                  emptyState(Icons.search_off,
                      'Tidak ada produk yang cocok dengan pencarian Anda.')
                else
                  for (final p in _filtered) _productRow(p),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('Ringkasan',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600)),
                    ),
                    Text('${_selectedItems.length} produk dipilih',
                        style: TextStyle(
                            fontSize: 13, color: Colors.blueGrey.shade600)),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Expanded(child: Text('Total sementara')),
                    Text(
                      formatRupiah(_total),
                      style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: kPrimary),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _saving ? null : _back,
                        child: const Text('Batal'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: _saving ? null : _submit,
                        child: _saving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white))
                            : Text(_isEdit ? 'Simpan Perubahan' : 'Kirim PO'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _productRow(Map<String, dynamic> p) {
    final id = (p['id'] as num).toInt();
    final qty = _qty[id] ?? 0;
    final min = (p['min_order_quantity'] as num?)?.toInt() ?? 1;
    final stock = (p['stock_quantity'] as num?)?.toInt() ?? 0;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: ProductImage(url: p['image_url'] as String?, size: 52),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${p['product_name']}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  '${p['product_code']} · Stok: $stock · Min. $min',
                  style: TextStyle(
                      fontSize: 12, color: Colors.blueGrey.shade600),
                ),
                const SizedBox(height: 2),
                Text(
                  formatRupiah(p['unit_price']),
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: kPrimary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton.filledTonal(
                onPressed: qty > 0 ? () => _setQty(id, qty - 1, min) : null,
                tooltip: 'Kurangi',
                icon: const Icon(Icons.remove, size: 18),
              ),
              SizedBox(
                width: 36,
                child: Text(
                  qty == 0 ? '-' : '$qty',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
              IconButton.filledTonal(
                onPressed: () =>
                    _setQty(id, qty == 0 ? min : qty + 1, min),
                tooltip: 'Tambah',
                icon: const Icon(Icons.add, size: 18),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================ DETAIL PO

/// Detail Purchase Order + aksi (edit/batal/cetak/ulangi) + pembayaran.
class PoDetailPage extends StatefulWidget {
  final int orderId;
  const PoDetailPage({super.key, required this.orderId});

  @override
  State<PoDetailPage> createState() => _PoDetailPageState();
}

class _PoDetailPageState extends State<PoDetailPage> {
  Map<String, dynamic>? _order;
  Map<String, dynamic>? _po;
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
      final res = await api.get('/api/po/${widget.orderId}');
      if (!mounted) return;
      final order = res['order'] as Map<String, dynamic>?;
      setState(() {
        _order = order;
        _po = res['po'] as Map<String, dynamic>?;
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

  Future<void> _cancel(Map<String, dynamic> order) async {
    final number = '${_po?['po_number'] ?? order['order_number'] ?? '-'}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Batalkan PO?'),
        content: Text(
            'Purchase Order $number akan dibatalkan. Tindakan ini tidak dapat dibatalkan kembali.'),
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
      final res = await api.post('/api/po/${widget.orderId}/cancel');
      if (!mounted) return;
      showSuccess(context, '${res['message'] ?? 'PO dibatalkan.'}');
      await _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _repeat() async {
    setState(() => _busy = true);
    try {
      final res = await api.post('/api/po/${widget.orderId}/repeat');
      if (!mounted) return;
      showSuccess(context, '${res['message'] ?? 'PO baru berhasil dibuat.'}');
      final newId = res['order_id'];
      if (!mounted) return;
      context.go(newId != null ? '/po/$newId' : '/po');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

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
      showApiError(context, ApiException('Nominal pembayaran tidak valid.'));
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

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Detail Purchase Order',
      current: 'po',
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _order == null
              ? ContentWidth(
                  child: emptyState(
                      Icons.search_off, 'Purchase Order tidak ditemukan.'))
              : SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: ContentWidth(child: _detail()),
                ),
    );
  }

  Widget _detail() {
    final order = _order!;
    final po = _po;
    final status = '${order['status']}';
    final showPayForm = _payment == null &&
        status == 'verified' &&
        order['due_date'] != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // --- Aksi ---
        Wrap(
          spacing: 2,
          runSpacing: 0,
          children: [
            TextButton.icon(
              onPressed: () => context.go('/po'),
              icon: const Icon(Icons.arrow_back, size: 18),
              label: const Text('Daftar PO'),
            ),
            if (status == 'pending')
              TextButton.icon(
                onPressed: _busy
                    ? null
                    : () => context.go('/po/${widget.orderId}/edit'),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Edit'),
              ),
            if (status == 'pending')
              TextButton.icon(
                onPressed: _busy ? null : () => _cancel(order),
                icon: const Icon(Icons.cancel_outlined, size: 18),
                label: const Text('Batal'),
                style:
                    TextButton.styleFrom(foregroundColor: Colors.red.shade700),
              ),
            if (status == 'completed')
              TextButton.icon(
                onPressed: _busy ? null : _repeat,
                icon: const Icon(Icons.replay, size: 18),
                label: const Text('Ulangi'),
              ),
            TextButton.icon(
              onPressed: () => context.go('/po/${widget.orderId}/print'),
              icon: const Icon(Icons.print_outlined, size: 18),
              label: const Text('Cetak'),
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
                    Text(
                      po != null ? '${po['po_number']}' : '-',
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    statusBadge(status, orderStatusLabel(status)),
                    if (po != null)
                      statusBadge(
                        '${po['status']}',
                        poStatusLabels['${po['status']}'] ?? '${po['status']}',
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                _kv('Nomor Pesanan', '${order['order_number']}'),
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
                      'Tidak ada produk pada PO ini.')
                else ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      dataRowMinHeight: 54,
                      dataRowMaxHeight: 60,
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
                      const Text('Total'),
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
        if (showPayForm) _paymentForm(order) else if (_payment != null)
          _paymentInfo(),

        // --- Riwayat ---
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
      ],
    );
  }

  DataRow _itemRow(Map<String, dynamic> item) {
    return DataRow(cells: [
      DataCell(Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: ProductImage(url: item['image_url'] as String?, size: 40),
          ),
          const SizedBox(width: 10),
          Text('${item['product_name']}'),
        ],
      )),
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
                style: TextStyle(fontSize: 13, color: Colors.blueGrey.shade600)),
          ),
          Expanded(
            child: Text(
              value,
              style: highlight
                  ? const TextStyle(
                      fontWeight: FontWeight.bold, color: kPrimary, fontSize: 16)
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
                Text(formatWaktu(log['created_at']),
                    style: TextStyle(
                        fontSize: 11, color: Colors.blueGrey.shade400)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _paymentForm(Map<String, dynamic> order) {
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
              'Status "Terverifikasi" · Jatuh tempo ${formatTanggal(order['due_date'])}. Pilih file bukti (jpg/jpeg/png/pdf, maksimal 2 MB).',
              style: TextStyle(fontSize: 13, color: Colors.blueGrey.shade600),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Nominal pembayaran',
                prefixText: 'Rp',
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
                if (proof.isNotEmpty)
                  TextButton.icon(
                    onPressed: () => web.window.open(mediaUrl(proof), '_blank'),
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

// ============================================================= CETAK PO

/// Dokumen Purchase Order siap cetak (`GET /api/po/<id>/print`).
class PoPrintPage extends StatefulWidget {
  final int orderId;
  const PoPrintPage({super.key, required this.orderId});

  @override
  State<PoPrintPage> createState() => _PoPrintPageState();
}

class _PoPrintPageState extends State<PoPrintPage> {
  Map<String, dynamic>? _order;
  Map<String, dynamic>? _po;
  List<dynamic> _items = [];
  Map<String, dynamic> _company = {};
  Map<String, dynamic> _contact = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('/api/po/${widget.orderId}/print');
      if (!mounted) return;
      setState(() {
        _order = res['order'] as Map<String, dynamic>?;
        _po = res['po'] as Map<String, dynamic>?;
        _items = res['items'] as List<dynamic>? ?? [];
        _company = res['company'] as Map<String, dynamic>? ?? {};
        _contact = res['company_contact'] as Map<String, dynamic>? ?? {};
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showApiError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Cetak Purchase Order',
      current: 'po',
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _order == null
              ? ContentWidth(
                  child: emptyState(
                      Icons.search_off, 'Purchase Order tidak ditemukan.'))
              : SingleChildScrollView(
                  child: Center(
                    child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 840),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              FilledButton.icon(
                                onPressed: () {
                                  printDocument(poHtml(
                                    title: 'PO ${_po?['po_number'] ?? ''}',
                                    order: _order!,
                                    po: _po,
                                    items: _items,
                                    company: _company,
                                    contact: _contact,
                                  ));
                                },
                                icon: const Icon(Icons.print),
                                label: const Text('Cetak'),
                              ),
                              const SizedBox(width: 12),
                              TextButton.icon(
                                onPressed: () =>
                                    context.go('/po/${widget.orderId}'),
                                icon: const Icon(Icons.arrow_back, size: 18),
                                label: const Text('Kembali'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _document(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
    );
  }

  Widget _document() {
    final order = _order!;
    final po = _po;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFCFD8DC)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // --- Kop surat ---
          const Center(
            child: Column(
              children: [
                Text('CV SBT',
                    style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 2)),
                SizedBox(height: 4),
                Text('PURCHASE ORDER',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 3)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Divider(thickness: 1.5),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('No. PO: ${po != null ? po['po_number'] : '-'}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text('Tanggal: ${formatTanggal(order['created_at'])}'),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('No. Pesanan: ${order['order_number']}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    if (order['due_date'] != null)
                      Text('Jatuh Tempo: ${formatTanggal(order['due_date'])}'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // --- Data perusahaan ---
          _sectionTitle('Data Perusahaan'),
          _line('Nama Perusahaan', '${_company['company_name'] ?? '-'}'),
          _line('Alamat', '${_company['company_address'] ?? '-'}'),
          _line('Kota', '${_company['city'] ?? '-'}'),
          _line('Kode Pos', '${_company['postal_code'] ?? '-'}'),
          _line('PIC', '${_company['pic_name'] ?? '-'}'),
          _line('Telepon PIC', '${_company['pic_phone'] ?? '-'}'),
          _line('Email PIC', '${_company['pic_email'] ?? '-'}'),
          _line('NPWP', '${_company['tax_id'] ?? '-'}'),

          // --- Kontak pemesan ---
          _sectionTitle('Kontak Pemesan'),
          _line('Nama', '${_contact['full_name'] ?? '-'}'),
          _line('Email', '${_contact['email'] ?? '-'}'),
          _line('Telepon', '${_contact['phone_number'] ?? '-'}'),

          // --- Item ---
          _sectionTitle('Rincian Produk'),
          _table(),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              const Text('Total',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              const SizedBox(width: 16),
              Text(
                formatRupiah(order['total_amount']),
                style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: kPrimary),
              ),
            ],
          ),

          // --- Catatan ---
          if ('${order['notes'] ?? ''}'.isNotEmpty) ...[
            _sectionTitle('Catatan'),
            Text('${order['notes']}',
                style: const TextStyle(fontSize: 13, height: 1.5)),
          ],

          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 6),
          Center(
            child: Text(
              'Dokumen ini dibuat otomatis oleh sistem CV SBT.',
              style:
                  TextStyle(fontSize: 11, color: Colors.blueGrey.shade500),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(
        text,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _line(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(label,
                style:
                    TextStyle(fontSize: 12, color: Colors.blueGrey.shade600)),
          ),
          const Text(': '),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 12))),
        ],
      ),
    );
  }

  Widget _th(String text, {bool right = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Text(
        text,
        textAlign: right ? TextAlign.right : TextAlign.left,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _td(String text, {bool right = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Text(
        text,
        textAlign: right ? TextAlign.right : TextAlign.left,
        style: const TextStyle(fontSize: 12),
      ),
    );
  }

  Widget _table() {
    return Table(
      columnWidths: const {
        0: FixedColumnWidth(44),
        1: FlexColumnWidth(),
        2: FixedColumnWidth(56),
        3: FixedColumnWidth(120),
        4: FixedColumnWidth(130),
      },
      border: TableBorder.all(color: const Color(0xFFCFD8DC)),
      children: [
        TableRow(
          decoration: const BoxDecoration(color: Color(0xFFECEFF1)),
          children: [
            _th('No.'),
            _th('Produk'),
            _th('Qty', right: true),
            _th('Harga', right: true),
            _th('Subtotal', right: true),
          ],
        ),
        for (var i = 0; i < _items.length; i++)
          _itemCells(i, _items[i] as Map<String, dynamic>),
      ],
    );
  }

  TableRow _itemCells(int index, Map<String, dynamic> item) {
    return TableRow(children: [
      _td('${index + 1}'),
      _td('${item['product_name']}'),
      _td('${item['quantity']}', right: true),
      _td(formatRupiah(item['unit_price']), right: true),
      _td(formatRupiah(item['subtotal']), right: true),
    ]);
  }
}
