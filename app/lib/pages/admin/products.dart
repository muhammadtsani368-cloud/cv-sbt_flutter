import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../catalog.dart';
import '../shell.dart';

/// Kelola produk: daftar, tambah, ubah, hapus.
class AdminProductsPage extends StatefulWidget {
  const AdminProductsPage({super.key});

  @override
  State<AdminProductsPage> createState() => _AdminProductsPageState();
}

class _AdminProductsPageState extends State<AdminProductsPage> {
  List<Map<String, dynamic>> _products = const [];
  bool _loading = true;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await api.get('/api/admin/products');
      if (!mounted) return;
      setState(() {
        _products = (res['products'] as List<dynamic>? ?? const [])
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

  Future<bool> _confirmDelete(Map<String, dynamic> p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Konfirmasi'),
        content: Text(
            'Hapus produk "${p['product_name']}" (${p['product_code']})? '
            'Produk tidak lagi tampil di katalog.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _delete(Map<String, dynamic> p) async {
    final ok = await _confirmDelete(p);
    if (!ok || !mounted) return;
    try {
      final res = await api.post('/api/admin/products/${p['id']}/delete');
      if (!mounted) return;
      showSuccess(context, '${res['message']}');
      _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  /// Dialog tambah/ubah produk. Mengembalikan pesan sukses atau null.
  Future<void> _showForm({Map<String, dynamic>? product}) async {
    final editing = product != null;

    final code = TextEditingController(text: '${product?['product_code'] ?? ''}');
    final name = TextEditingController(text: '${product?['product_name'] ?? ''}');
    final desc = TextEditingController(text: '${product?['description'] ?? ''}');
    final category = TextEditingController(text: '${product?['category'] ?? ''}');
    final price = TextEditingController(text: '${product?['unit_price'] ?? ''}');
    final stock = TextEditingController(text: '${product?['stock_quantity'] ?? 0}');
    final minOrder =
        TextEditingController(text: '${product?['min_order_quantity'] ?? 1}');
    final imageUrl = TextEditingController(text: '${product?['image_url'] ?? ''}');
    bool isActive = editing ? product['is_active'] == true : true;
    bool saving = false;

    final message = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, setD) {
        String? validate() {
          final codeV = code.text.trim();
          if (codeV.isEmpty || codeV.length > 50) {
            return 'Kode produk wajib diisi (maks. 50 karakter).';
          }
          if (name.text.trim().length < 3) {
            return 'Nama produk minimal 3 karakter.';
          }
          if (num.tryParse(price.text.trim()) == null) {
            return 'Harga satuan harus berupa angka.';
          }
          return null;
        }

        Future<void> submit() async {
          final err = validate();
          if (err != null) {
            showApiError(c, ApiException(err));
            return;
          }
          setD(() => saving = true);
          try {
            final body = <String, dynamic>{
              'product_code': code.text.trim(),
              'product_name': name.text.trim(),
              'description': desc.text.trim(),
              'category': category.text.trim(),
              'unit_price': num.tryParse(price.text.trim()) ?? 0,
              'stock_quantity': int.tryParse(stock.text.trim()) ?? 0,
              'min_order_quantity': int.tryParse(minOrder.text.trim()) ?? 1,
              'image_url': imageUrl.text.trim(),
              'is_active': isActive,
            };
            final res = editing
                ? await api.post('/api/admin/products/${product['id']}', body)
                : await api.post('/api/admin/products', body);
            if (c.mounted) Navigator.pop(c, '${res['message']}');
          } catch (e) {
            if (c.mounted) {
              showApiError(c, e);
              setD(() => saving = false);
            }
          }
        }

        return AlertDialog(
          title: Text(editing ? 'Ubah Produk' : 'Tambah Produk'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: code,
                    maxLength: 50,
                    decoration: const InputDecoration(
                      labelText: 'Kode Produk *',
                      hintText: 'cth. PRD-001',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(
                        labelText: 'Nama Produk *',
                        hintText: 'cth. Kain Katun Premium'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: desc,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Deskripsi',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: category,
                    decoration: const InputDecoration(
                        labelText: 'Kategori', hintText: 'cth. Kain'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: price,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                              labelText: 'Harga Satuan *', hintText: '250000'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: stock,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: 'Stok', hintText: '0'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: minOrder,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: 'Minimal Pembelian', hintText: '1'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Aktif', style: TextStyle(fontSize: 14)),
                          value: isActive,
                          onChanged: (v) => setD(() => isActive = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: imageUrl,
                    decoration: const InputDecoration(
                      labelText: 'URL Gambar (placeholder)',
                      hintText: '/assets/produk.jpg',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: saving ? null : submit,
              child: saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : Text(editing ? 'Simpan Perubahan' : 'Tambah Produk'),
            ),
          ],
        );
      }),
    );

    for (final c in [code, name, desc, category, price, stock, minOrder, imageUrl]) {
      c.dispose();
    }

    if (message != null && mounted) {
      showSuccess(context, message);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Kelola Produk',
      current: 'products',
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

  List<Map<String, dynamic>> get _filtered {
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return _products;
    return _products
        .where((p) =>
            '${p['product_code']} ${p['product_name']} ${p['category']}'
                .toLowerCase()
                .contains(q))
        .toList();
  }

  Widget _body() {
    final list = _filtered;

    return ContentWidth(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // --- Pencarian + tambah ---
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Cari kode / nama / kategori produk…',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: () => _showForm(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Tambah Produk'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text('${list.length} produk ditampilkan',
              style: TextStyle(color: Colors.blueGrey.shade600)),
          const SizedBox(height: 10),

          if (list.isEmpty)
            emptyState(Icons.inventory_2_outlined,
                'Tidak ada produk yang cocok dengan pencarian Anda.')
          else
            Column(
              children: [for (final p in list) _row(p)],
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _row(Map<String, dynamic> p) {
    final active = p['is_active'] == true;
    final stock = (p['stock_quantity'] as num?)?.toInt() ?? 0;
    final category = '${p['category'] ?? ''}';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: ProductImage(url: p['image_url'] as String?, size: 56),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${p['product_name']}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(
                    category.isEmpty
                        ? '${p['product_code']}'
                        : '${p['product_code']} • $category',
                    style: TextStyle(
                        fontSize: 12.5, color: Colors.blueGrey.shade600),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(formatRupiah(p['unit_price']),
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, color: kPrimary)),
                      Text('Stok: $stock',
                          style: TextStyle(
                              fontSize: 13,
                              color: stock < 10
                                  ? Colors.red.shade700
                                  : Colors.blueGrey.shade700)),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: (active ? Colors.green : Colors.red)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: (active ? Colors.green : Colors.red)
                                .withValues(alpha: 0.5),
                          ),
                        ),
                        child: Text(
                          active ? 'Aktif' : 'Nonaktif',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: active
                                ? Colors.green.shade800
                                : Colors.red.shade700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Ubah',
                  onPressed: () => _showForm(product: p),
                  icon: const Icon(Icons.edit_outlined, color: kPrimary),
                ),
                IconButton(
                  tooltip: 'Hapus',
                  onPressed: () => _delete(p),
                  icon: Icon(Icons.delete_outline,
                      color: Colors.red.shade700),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
