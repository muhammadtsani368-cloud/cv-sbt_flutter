import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Satu baris keranjang.
class CartLine {
  final int productId;
  final String productCode;
  final String productName;
  final int unitPrice;
  final String? imageUrl;
  final int stock;
  final int minOrder;
  int quantity;

  CartLine({
    required this.productId,
    required this.productCode,
    required this.productName,
    required this.unitPrice,
    this.imageUrl,
    this.stock = 0,
    this.minOrder = 1,
    this.quantity = 1,
  });

  int get subtotal => unitPrice * quantity;

  Map<String, dynamic> toJson() => {
        'productId': productId,
        'productCode': productCode,
        'productName': productName,
        'unitPrice': unitPrice,
        'imageUrl': imageUrl,
        'stock': stock,
        'minOrder': minOrder,
        'quantity': quantity,
      };

  factory CartLine.fromJson(Map<String, dynamic> j) => CartLine(
        productId: j['productId'] as int,
        productCode: '${j['productCode'] ?? ''}',
        productName: '${j['productName'] ?? ''}',
        unitPrice: (j['unitPrice'] as num?)?.toInt() ?? 0,
        imageUrl: j['imageUrl'] as String?,
        stock: (j['stock'] as num?)?.toInt() ?? 0,
        minOrder: (j['minOrder'] as num?)?.toInt() ?? 1,
        quantity: (j['quantity'] as num?)?.toInt() ?? 1,
      );
}

/// Keranjang dipegang di sisi client (Flutter) — disimpan ke
/// SharedPreferences agar tetap ada saat refresh halaman.
class CartState extends ChangeNotifier {
  static const _key = 'cart_v1';

  final Map<int, CartLine> _lines = {};

  List<CartLine> get lines {
    final list = _lines.values.toList()
      ..sort((a, b) => a.productId.compareTo(b.productId));
    return list;
  }

  int get count => _lines.values.fold(0, (sum, l) => sum + l.quantity);
  int get totalPrice => _lines.values.fold(0, (sum, l) => sum + l.subtotal);
  bool get isEmpty => _lines.isEmpty;

  /// Muat dari penyimpanan (dipakai saat start).
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      _lines.clear();
      for (final item in decoded) {
        final line = CartLine.fromJson(item as Map<String, dynamic>);
        _lines[line.productId] = line;
      }
      notifyListeners();
    } catch (_) {
      await prefs.remove(_key);
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _key, jsonEncode(_lines.values.map((l) => l.toJson()).toList()));
  }

  /// Tambah / gabung quantity. Mengembalikan pesan error jika stok kurang,
  /// null jika berhasil.
  String? add(Map<String, dynamic> product, {int qty = 1}) {
    final id = (product['id'] as num).toInt();
    final stock = (product['stock_quantity'] as num?)?.toInt() ?? 0;
    final minOrder = (product['min_order_quantity'] as num?)?.toInt() ?? 1;
    final existing = _lines[id];

    final want = (existing?.quantity ?? 0) + qty;
    if (want > stock) {
      return 'Stok ${product['product_name']} tidak mencukupi (tersisa $stock).';
    }
    if (existing == null) {
      _lines[id] = CartLine(
        productId: id,
        productCode: '${product['product_code'] ?? ''}',
        productName: '${product['product_name'] ?? ''}',
        unitPrice: (product['unit_price'] as num?)?.toInt() ?? 0,
        imageUrl: product['image_url'] as String?,
        stock: stock,
        minOrder: minOrder,
        quantity: qty < minOrder ? minOrder : qty,
      );
    } else {
      existing.quantity = want;
    }
    notifyListeners();
    _persist();
    return null;
  }

  /// Tambah banyak produk sekaligus (mis. hasil repeat pesanan —
  /// pemanggil mengambil productJson lengkap dulu lewat /api/products/<id>).
  /// Mengembalikan daftar pesan error (stok kurang), kosong jika semua OK.
  List<String> addProducts(List<Map<String, dynamic>> products) {
    final errors = <String>[];
    for (final p in products) {
      final err = add(p);
      if (err != null) errors.add(err);
    }
    return errors;
  }

  /// Set quantity (0 = hapus). false jika melebihi stok.
  bool setQuantity(int productId, int qty) {
    final line = _lines[productId];
    if (line == null) return false;
    if (qty <= 0) {
      _lines.remove(productId);
    } else {
      if (qty > line.stock) return false;
      line.quantity = qty;
    }
    notifyListeners();
    _persist();
    return true;
  }

  void remove(int productId) {
    _lines.remove(productId);
    notifyListeners();
    _persist();
  }

  Future<void> clear() async {
    _lines.clear();
    notifyListeners();
    await _persist();
  }

  /// Payload items untuk POST /api/orders atau /api/po.
  List<Map<String, dynamic>> get payloadItems =>
      _lines.values.map((l) => {'product_id': l.productId, 'quantity': l.quantity}).toList();
}
