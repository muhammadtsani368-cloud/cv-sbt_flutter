import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../state/auth.dart';
import '../state/cart.dart';
import 'shell.dart';

/// Splash screen saat memuat sesi.
class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SbtLogo(size: 76),
            SizedBox(height: 18),
            SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
          ],
        ),
      ),
    );
  }
}

/// Widget gambar produk dari server (aman untuk path berspasi).
class ProductImage extends StatelessWidget {
  final String? url;
  final double size;
  const ProductImage({super.key, required this.url, this.size = 120});

  @override
  Widget build(BuildContext context) {
    final full = mediaUrl(url);
    if (full.isEmpty) {
      return Container(
        width: size,
        height: size,
        color: const Color(0xFFECEFF1),
        child: Icon(Icons.image_outlined,
            size: size / 2.5, color: Colors.blueGrey.shade300),
      );
    }
    return Image.network(
      full,
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => Container(
        width: size,
        height: size,
        color: const Color(0xFFECEFF1),
        child: Icon(Icons.broken_image_outlined,
            size: size / 2.5, color: Colors.blueGrey.shade300),
      ),
    );
  }
}

// ================================================================ KATALOG

class ProductsPage extends StatefulWidget {
  const ProductsPage({super.key});

  @override
  State<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends State<ProductsPage> {
  List<dynamic> _products = [];
  List<dynamic> _categories = [];
  String _search = '';
  String? _category;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await api.get('/api/products', query: {
        if (_search.isNotEmpty) 'search': _search,
        if (_category != null) 'category': _category!,
      });
      if (!mounted) return;
      setState(() {
        _products = res['products'] as List<dynamic>? ?? [];
        _categories = res['categories'] as List<dynamic>? ?? [];
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showApiError(context, e);
      }
    }
  }

  Future<void> _add(Map<String, dynamic> product) async {
    final auth = context.read<AuthState>();
    if (auth.status != AuthStatus.authenticated) {
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Masuk dulu'),
          content: const Text(
              'Silakan masuk atau daftar untuk menambahkan produk ke keranjang.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Nanti')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Masuk')),
          ],
        ),
      );
      if (go == true && mounted) context.go('/login');
      return;
    }
    if (!auth.isIndividual) {
      showSuccess(context,
          'Pesanan perusahaan dibuat melalui menu Purchase Order.');
      return;
    }
    final err = context.read<CartState>().add(product);
    if (!mounted) return;
    if (err != null) {
      showApiError(context, ApiException(err));
    } else {
      showSuccess(context, '${product['product_name']} ditambahkan ke keranjang.');
    }
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());

    return ContentWidth(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Pencarian + filter kategori
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Cari nama / kode produk…',
                      prefixIcon: Icon(Icons.search),
                      isDense: true,
                    ),
                    onSubmitted: (value) {
                      _search = value.trim();
                      _load();
                    },
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: const Text('Semua'),
                            selected: _category == null,
                            onSelected: (_) {
                              setState(() => _category = null);
                              _load();
                            },
                          ),
                        ),
                        for (final c in _categories)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text('$c'),
                              selected: _category == c,
                              onSelected: (_) {
                                setState(() => _category = '$c');
                                _load();
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text('${_products.length} produk ditemukan',
              style: TextStyle(color: Colors.blueGrey.shade600)),
          const SizedBox(height: 10),
          if (_products.isEmpty)
            emptyState(Icons.inventory_2_outlined,
                'Tidak ada produk yang cocok dengan pencarian Anda.')
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 280,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: 0.72,
              ),
              itemCount: _products.length,
              itemBuilder: (_, i) {
                final p = _products[i] as Map<String, dynamic>;
                return _ProductCard(
                    product: p, onAdd: () => _add(p));
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final loggedIn = auth.status == AuthStatus.authenticated;

    // Sudah login → tampilkan dengan shell navigasi.
    if (loggedIn) {
      return AppScaffold(
        title: 'Katalog Produk',
        current: 'products',
        child: SingleChildScrollView(child: _body()),
      );
    }

    // Tamu → scaffold publik sederhana.
    return Scaffold(
      appBar: AppBar(
        title: const Text('CV SBT — Katalog Produk'),
        actions: [
          TextButton(
            onPressed: () => context.go('/login'),
            child: const Text('Masuk',
                style: TextStyle(color: Colors.white)),
          ),
          const SizedBox(width: 4),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Colors.white, foregroundColor: kPrimary),
            onPressed: () => context.go('/register'),
            child: const Text('Daftar'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: SingleChildScrollView(child: _body()),
    );
  }
}

class _ProductCard extends StatelessWidget {
  final Map<String, dynamic> product;
  final VoidCallback onAdd;
  const _ProductCard({required this.product, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final stock = (product['stock_quantity'] as num?)?.toInt() ?? 0;
    final canOrder =
        stock > 0 && product['is_active'] == true;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () =>
            context.go('/products/${product['id']}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 1.4,
              child: ProductImage(url: product['image_url'] as String?),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${product['product_code']}',
                      style: TextStyle(
                          fontSize: 11,
                          color: Colors.blueGrey.shade500,
                          letterSpacing: 0.5)),
                  const SizedBox(height: 2),
                  Text('${product['product_name']}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 14)),
                  const SizedBox(height: 6),
                  Text(formatRupiah(product['unit_price']),
                      style: const TextStyle(
                          color: kPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 15)),
                  const SizedBox(height: 4),
                  Text(
                    stock > 0 ? 'Stok: $stock' : 'Stok habis',
                    style: TextStyle(
                        fontSize: 12,
                        color: stock > 0
                            ? Colors.blueGrey.shade600
                            : Colors.red.shade700),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      onPressed: canOrder ? onAdd : null,
                      icon: const Icon(Icons.add_shopping_cart, size: 18),
                      label: const Text('Keranjang', style: TextStyle(fontSize: 13)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ========================================================== DETAIL PRODUK

class ProductDetailPage extends StatefulWidget {
  final int productId;
  const ProductDetailPage({super.key, required this.productId});

  @override
  State<ProductDetailPage> createState() => _ProductDetailPageState();
}

class _ProductDetailPageState extends State<ProductDetailPage> {
  Map<String, dynamic>? _product;
  bool _loading = true;
  int _qty = 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('/api/products/${widget.productId}');
      if (!mounted) return;
      setState(() {
        _product = res['product'] as Map<String, dynamic>?;
        _loading = false;
        final min = (_product?['min_order_quantity'] as num?)?.toInt() ?? 1;
        _qty = min;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showApiError(context, e);
      }
    }
  }

  Future<void> _add() async {
    final auth = context.read<AuthState>();
    if (auth.status != AuthStatus.authenticated) {
      context.go('/login');
      return;
    }
    if (!auth.isIndividual) {
      showSuccess(context,
          'Pesanan perusahaan dibuat melalui menu Purchase Order.');
      return;
    }
    final err = context.read<CartState>().add(_product!, qty: _qty);
    if (!mounted) return;
    if (err != null) {
      showApiError(context, ApiException(err));
    } else {
      showSuccess(context, 'Ditambahkan ke keranjang.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final loggedIn = auth.status == AuthStatus.authenticated;

    final content = _loading
        ? const Center(child: CircularProgressIndicator())
        : _product == null
            ? emptyState(Icons.search_off, 'Produk tidak ditemukan.')
            : _detail();

    final body = ContentWidth(child: content);

    if (loggedIn) {
      return AppScaffold(
          title: 'Detail Produk', current: 'products', child: SingleChildScrollView(child: body));
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Detail Produk')),
      body: SingleChildScrollView(child: body),
    );
  }

  Widget _detail() {
    final p = _product!;
    final stock = (p['stock_quantity'] as num?)?.toInt() ?? 0;
    final min = (p['min_order_quantity'] as num?)?.toInt() ?? 1;
    final max = stock;
    final auth = context.watch<AuthState>();
    final canBuy = auth.isIndividual && stock > 0 && p['is_active'] == true;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          onPressed: () => context.go('/products'),
          icon: const Icon(Icons.arrow_back),
          label: const Text('Kembali ke katalog'),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LayoutBuilder(builder: (context, c) {
                  final wide = c.maxWidth > 700;
                  final info = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${p['product_code']}',
                          style: TextStyle(
                              color: Colors.blueGrey.shade600, letterSpacing: 1)),
                      const SizedBox(height: 4),
                      Text('${p['product_name']}',
                          style: const TextStyle(
                              fontSize: 24, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (p['category'] != null &&
                              '${p['category']}'.isNotEmpty)
                            Chip(
                                avatar: const Icon(Icons.category, size: 16),
                                label: Text('${p['category']}')),
                          Chip(
                            avatar: Icon(
                              stock > 0 ? Icons.check_circle : Icons.cancel,
                              size: 16,
                              color: stock > 0 ? Colors.green : Colors.red,
                            ),
                            label: Text(
                                stock > 0 ? 'Stok $stock' : 'Stok habis'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(formatRupiah(p['unit_price']),
                          style: const TextStyle(
                              fontSize: 28,
                              color: kPrimary,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text('Minimal pembelian $min pcs',
                          style: TextStyle(color: Colors.blueGrey.shade600)),
                      const SizedBox(height: 16),
                      if (p['description'] != null &&
                          '${p['description']}'.isNotEmpty) ...[
                        const Text('Deskripsi',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                        const SizedBox(height: 6),
                        Text('${p['description']}',
                            style: TextStyle(
                                color: Colors.blueGrey.shade700, height: 1.5)),
                      ],
                      const SizedBox(height: 20),
                      if (auth.isIndividual) ...[
                        Row(
                          children: [
                            const Text('Jumlah:'),
                            const SizedBox(width: 12),
                            IconButton.filledTonal(
                              onPressed: _qty > min
                                  ? () => setState(() => _qty--)
                                  : null,
                              icon: const Icon(Icons.remove),
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              child: Text('$_qty',
                                  style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold)),
                            ),
                            IconButton.filledTonal(
                              onPressed: _qty < max
                                  ? () => setState(() => _qty++)
                                  : null,
                              icon: const Icon(Icons.add),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: canBuy ? _add : null,
                                icon: const Icon(Icons.add_shopping_cart),
                                label: Text(stock > 0
                                    ? 'Tambah ke Keranjang'
                                    : 'Stok Habis'),
                              ),
                            ),
                          ],
                        ),
                      ] else if (auth.isCorporate)
                        Text(
                          'Buat pesanan perusahaan melalui menu Purchase Order.',
                          style: TextStyle(color: Colors.blueGrey.shade600),
                        ),
                    ],
                  );

                  final image = AspectRatio(
                    aspectRatio: 1,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: ProductImage(
                          url: p['image_url'] as String?,
                          size: double.infinity),
                    ),
                  );

                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: 320, child: image),
                        const SizedBox(width: 24),
                        Expanded(child: info),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      image,
                      const SizedBox(height: 18),
                      info,
                    ],
                  );
                }),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
