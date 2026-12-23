import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../app.dart';
import '../http.dart';

/// Daftar produk aktif + daftar kategori (untuk filter).
///
/// Prioritas sama dengan PHP: `search` mengalahkan `category`.
Router catalogRoutes() {
  final r = Router()
    ..get('/api/products', _index)
    ..get('/api/products/<id>', _detail)
    ..get('/api/categories', _categories);
  return r;
}

Map<String, dynamic> productJson(Map<String, dynamic> p) {
  return {
    'id': p['id'],
    'product_code': p['product_code'],
    'product_name': p['product_name'],
    'description': p['description'],
    'category': p['category'],
    'unit_price': p['unit_price'],
    'stock_quantity': p['stock_quantity'],
    'min_order_quantity': p['min_order_quantity'],
    'image_url': p['image_url'],
    'is_active': p['is_active'] == 1 || p['is_active'] == true,
    'created_at': _iso(p['created_at']),
    'updated_at': _iso(p['updated_at']),
  };
}

String? _iso(dynamic v) => v is DateTime ? v.toIso8601String() : v?.toString();

/// Escape karakter khusus LIKE (% _ \) supaya input pengguna aman.
String _escapeLike(String s) {
  return s
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
}

Future<Response> _index(Request request) async {
  final search = queryString(request, 'search');
  final category = queryString(request, 'category');

  String sql;
  List<Object?> params;

  if (search != null) {
    final like = '%${_escapeLike(search)}%';
    sql = 'SELECT * FROM products WHERE is_active = 1 AND '
        '(product_name LIKE ? OR product_code LIKE ? OR description LIKE ?) '
        'ORDER BY id ASC';
    params = [like, like, like];
  } else if (category != null) {
    sql = 'SELECT * FROM products WHERE is_active = 1 AND category = ? '
        'ORDER BY id ASC';
    params = [category];
  } else {
    sql = 'SELECT * FROM products WHERE is_active = 1 ORDER BY id ASC';
    params = const [];
  }

  final rows = await App.db.query(sql, params);
  final catRows = await App.db.query(
    'SELECT DISTINCT category FROM products '
    "WHERE is_active = 1 AND category IS NOT NULL AND category != '' "
    'ORDER BY category ASC',
  );

  return jsonOk({
    'products': rows.map((r) => productJson(r.toColumnMap())).toList(),
    'categories': [
      for (final c in catRows) c['category'],
    ],
    'search': search,
    'category': category,
  });
}

Future<Response> _categories(Request request) async {
  final catRows = await App.db.query(
    'SELECT DISTINCT category FROM products '
    "WHERE is_active = 1 AND category IS NOT NULL AND category != '' "
    'ORDER BY category ASC',
  );
  return jsonOk({
    'categories': [
      for (final c in catRows) c['category'],
    ],
  });
}

Future<Response> _detail(Request request, String id) async {
  final productId = int.tryParse(id);
  if (productId == null) {
    throw ApiException.badRequest('ID produk tidak valid');
  }
  final row = await App.db.queryOne(
    'SELECT * FROM products WHERE id = ? AND is_active = 1',
    [productId],
  );
  if (row == null) {
    throw ApiException.notFound('Produk tidak ditemukan.');
  }
  return jsonOk({'product': productJson(row.toColumnMap())});
}
