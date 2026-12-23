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

/// Keranjang belanja (pelanggan individu) + checkout ke `POST /api/orders`.
class CartPage extends StatefulWidget {
  const CartPage({super.key});

  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  final _formKey = GlobalKey<FormState>();
  final _address = TextEditingController();
  final _notes = TextEditingController();
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    // Prefill alamat kirim dari profil (bila ada).
    final address = context.read<AuthState>().profile?['address'];
    if (address != null && '$address'.isNotEmpty) {
      _address.text = '$address';
    }
  }

  @override
  void dispose() {
    _address.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _inc(CartLine line) {
    final ok = context
        .read<CartState>()
        .setQuantity(line.productId, line.quantity + 1);
    if (!ok) showApiError(context, ApiException('Stok tidak mencukupi'));
  }

  void _dec(CartLine line) {
    if (line.quantity <= line.minOrder) return; // batas bawah = minimal order
    final ok = context
        .read<CartState>()
        .setQuantity(line.productId, line.quantity - 1);
    if (!ok) showApiError(context, ApiException('Stok tidak mencukupi'));
  }

  Future<void> _remove(CartLine line) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hapus Produk?'),
        content: Text(
            '"${line.productName}" akan dihapus dari keranjang Anda.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Kembali')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    context.read<CartState>().remove(line.productId);
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final cart = context.read<CartState>();
    if (cart.isEmpty) return;

    setState(() => _submitting = true);
    try {
      final body = <String, dynamic>{
        'shipping_address': _address.text.trim(),
        'items': cart.payloadItems,
        if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
      };
      final res = await api.post('/api/orders', body);
      final orderNumber = '${res['order_number'] ?? '-'}';
      final orderId = res['order_id'];

      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Pesanan Berhasil'),
          content: Text(
              'Pesanan $orderNumber berhasil dibuat dan sedang menunggu verifikasi.'),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Lanjutkan'),
            ),
          ],
        ),
      );
      if (!mounted) return;

      await context.read<CartState>().clear();
      if (!mounted) return;
      context.go(orderId != null ? '/orders/$orderId' : '/orders');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartState>();

    return AppScaffold(
      title: 'Keranjang',
      current: 'cart',
      child: cart.isEmpty
          ? ContentWidth(
              child: emptyState(Icons.shopping_cart_outlined,
                  'Keranjang Anda masih kosong. Mulai belanja dari katalog produk.'),
            )
          : SingleChildScrollView(child: ContentWidth(child: _body(cart))),
    );
  }

  Widget _body(CartState cart) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // --- Daftar produk ---
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Produk',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600)),
                      ),
                      Text('${cart.count} item',
                          style: TextStyle(
                              fontSize: 13,
                              color: Colors.blueGrey.shade600)),
                    ],
                  ),
                  const Divider(height: 24),
                  for (final line in cart.lines) _lineCard(line),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // --- Alamat kirim ---
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Pengiriman',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _address,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Alamat kirim *',
                      hintText: 'Nama penerima, jalan, kota, kode pos…',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Alamat kirim wajib diisi'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _notes,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Catatan (opsional)',
                      hintText: 'Keterangan tambahan untuk pesanan ini…',
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // --- Ringkasan ---
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Ringkasan',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600)),
                      ),
                      Text('Total belanja',
                          style: TextStyle(
                              fontSize: 13,
                              color: Colors.blueGrey.shade600)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(formatRupiah(cart.totalPrice),
                          style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: kPrimary)),
                      const Spacer(),
                      Text('${cart.count} item',
                          style: TextStyle(
                              fontSize: 13,
                              color: Colors.blueGrey.shade600)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _submitting ? null : _submit,
                    icon: _submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.shopping_cart_checkout_outlined),
                    label: Text(_submitting ? 'Memproses…' : 'Buat Pesanan'),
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

  Widget _lineCard(CartLine line) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: ProductImage(url: line.imageUrl, size: 56),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(line.productName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style:
                            const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(line.productCode,
                        style: TextStyle(
                            fontSize: 12,
                            color: Colors.blueGrey.shade500)),
                    const SizedBox(height: 4),
                    Text(formatRupiah(line.unitPrice),
                        style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: kPrimary)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Hapus',
                onPressed: () => _remove(line),
                icon: Icon(Icons.delete_outline,
                    color: Colors.red.shade700),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text('Min. ${line.minOrder} · Stok ${line.stock}',
                  style: TextStyle(
                      fontSize: 12, color: Colors.blueGrey.shade600)),
              const Spacer(),
              IconButton.filledTonal(
                tooltip: 'Kurangi',
                onPressed: line.quantity > line.minOrder
                    ? () => _dec(line)
                    : null,
                icon: const Icon(Icons.remove, size: 18),
              ),
              SizedBox(
                width: 44,
                child: Text(
                  '${line.quantity}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
              IconButton.filledTonal(
                tooltip: 'Tambah',
                onPressed: () => _inc(line),
                icon: const Icon(Icons.add, size: 18),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 130,
                child: Text(
                  formatRupiah(line.subtotal),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
            ],
          ),
          const Divider(height: 20),
        ],
      ),
    );
  }
}
