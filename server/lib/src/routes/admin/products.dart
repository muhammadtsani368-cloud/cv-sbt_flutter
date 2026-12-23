import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../app.dart';
import '../../auth.dart';
import '../../http.dart';
import '../catalog.dart' show productJson;

/// CRUD produk admin — logika sama dengan `Admin/Products.php`.
Router adminProductRoutes() {
  final r = Router()
    ..get('/api/admin/products', withAdmin(_index))
    ..post('/api/admin/products', withAdmin(_store))
    ..post('/api/admin/products/<id>', withAdmin1(_update))
    ..post('/api/admin/products/<id>/delete', withAdmin1(_delete));
  return r;
}

Future<Response> _index(Request request) async {
  final rows = await App.db.query(
    'SELECT * FROM products ORDER BY created_at DESC',
  );
  return jsonOk({
    'products': [
      for (final r in rows) productJson(r.toColumnMap()),
    ],
  });
}

/// Validasi field produk bersama (store/update) → map siap-INSERT/UPDATE.
Future<Map<String, Object?>> _validated(
  Map<String, dynamic> body, {
  int? excludeId,
}) async {
  final code = '${body['product_code'] ?? ''}'.trim();
  final name = '${body['product_name'] ?? ''}'.trim();
  final price = int.tryParse('${body['unit_price'] ?? ''}');

  if (code.isEmpty || code.length > 50) {
    throw ApiException.badRequest('Kode produk wajib diisi (maks50 karakter).');
  }
  if (name.length < 3 || name.length > 100) {
    throw ApiException.badRequest('Nama produk harus3-100 karakter.');
  }
  if (price == null || price < 0) {
    throw ApiException.badRequest('Harga produk harus angka yang valid.');
  }

  final dupWhere = excludeId == null
      ? 'product_code = ?'
      : 'product_code = ? AND id != ?';
  final dupParams = excludeId == null
      ? <Object?>[code]
      : <Object?>[code, excludeId];
  final dup = await App.db.queryOne(
    'SELECT id FROM products WHERE $dupWhere',
    dupParams,
  );
  if (dup != null) {
    throw ApiException.conflict('Kode produk sudah digunakan.');
  }

  return {
    'product_code': code,
    'product_name': name,
    'description': _emptyToNull(body['description']),
    'category': _emptyToNull(body['category']),
    'unit_price': price,
    'stock_quantity': int.tryParse('${body['stock_quantity'] ?? ''}') ?? 0,
    'min_order_quantity':
        int.tryParse('${body['min_order_quantity'] ?? ''}') ?? 1,
    'image_url': _emptyToNull(body['image_url']),
    'is_active': _truthy(body['is_active']) ? 1 : 0,
  };
}

Future<Response> _store(Request request) async {
  final body = await readJson(request);
  final data = await _validated(body);

  await App.db.execute(
    'INSERT INTO products (product_code, product_name, description, category, '
    'unit_price, stock_quantity, min_order_quantity, image_url, is_active, '
    'created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, NOW(), NOW())',
    [
      data['product_code'],
      data['product_name'],
      data['description'],
      data['category'],
      data['unit_price'],
      data['stock_quantity'],
      data['min_order_quantity'],
      data['image_url'],
      data['is_active'],
    ],
  );

  return jsonOk({'message': 'Produk berhasil ditambahkan.'}, status: 201);
}

Future<Response> _update(Request request, String id) async {
  final productId = _parseId(id);
  final existing = await App.db.queryOne(
    'SELECT id FROM products WHERE id = ?',
    [productId],
  );
  if (existing == null) {
    throw ApiException.notFound('Produk tidak ditemukan.');
  }

  final body = await readJson(request);
  final data = await _validated(body, excludeId: productId);

  await App.db.execute(
    'UPDATE products SET product_code = ?, product_name = ?, description = ?, '
    'category = ?, unit_price = ?, stock_quantity = ?, min_order_quantity = ?, '
    'image_url = ?, is_active = ?, updated_at = NOW() WHERE id = ?',
    [
      data['product_code'],
      data['product_name'],
      data['description'],
      data['category'],
      data['unit_price'],
      data['stock_quantity'],
      data['min_order_quantity'],
      data['image_url'],
      data['is_active'],
      productId,
    ],
  );

  return jsonOk({'message': 'Produk berhasil diperbarui.'});
}

Future<Response> _delete(Request request, String id) async {
  final productId = _parseId(id);
  final existing = await App.db.queryOne(
    'SELECT id FROM products WHERE id = ?',
    [productId],
  );
  if (existing == null) {
    throw ApiException.notFound('Produk tidak ditemukan.');
  }

  try {
    await App.db.execute('DELETE FROM products WHERE id = ?', [productId]);
  } catch (_) {
    // FK constraint — produk masih dipakai order_items (CASCADE menolak
    // jika diset RESTRICT; di sini CASCADE, jadi error berarti alasan lain).
    throw ApiException.conflict(
      'Produk tidak dapat dihapus karena masih terhubung ke pesanan.',
    );
  }

  return jsonOk({'message': 'Produk berhasil dihapus.'});
}

int _parseId(String id) {
  final value = int.tryParse(id);
  if (value == null || value <= 0) {
    throw ApiException.badRequest('ID produk tidak valid');
  }
  return value;
}

String? _emptyToNull(dynamic v) {
  final s = '${v ?? ''}'.trim();
  return s.isEmpty ? null : s;
}

/// Interpretasi nilai aktif dari client (true/1/'1'/on dianggap aktif).
bool _truthy(dynamic v) => v == true || v == 1 || v == '1' || v == 'on';
