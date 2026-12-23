import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../app.dart';
import '../../auth.dart';
import '../../http.dart';

/// Sampah pesanan (soft delete) — logika sama dengan `Admin/Trash.php`.
Router adminTrashRoutes() {
  final r = Router()
    ..get('/api/admin/trash', withAdmin(_index))
    ..post('/api/admin/trash/restore-all', withAdmin(_restoreAll))
    ..post('/api/admin/trash/<id>/restore', withAdmin1(_restore))
    ..post('/api/admin/trash/<id>/force-delete', withAdmin1(_forceDelete));
  return r;
}

Future<Response> _index(Request request) async {
  final rows = await App.db.query(
    'SELECT orders.*, users.full_name FROM orders '
    'LEFT JOIN users ON users.id = orders.customer_id '
    'WHERE orders.deleted_at IS NOT NULL '
    'ORDER BY orders.deleted_at DESC',
  );
  return jsonOk({
    'orders': [
      for (final r in rows) r.toColumnMap(),
    ],
  });
}

Future<Response> _restore(Request request, String id) async {
  final orderId = _parseId(id);
  final order = await App.db.queryOne('SELECT * FROM orders WHERE id = ?', [
    orderId,
  ]);
  if (order == null || order['deleted_at'] == null) {
    throw ApiException.notFound('Pesanan tidak ditemukan di sampah.');
  }

  await App.db.execute(
    'UPDATE orders SET deleted_at = NULL, updated_at = NOW() WHERE id = ?',
    [orderId],
  );
  return jsonOk({
    'message':
        'Pesanan #${order['order_number']} berhasil dipulihkan.',
  });
}

Future<Response> _restoreAll(Request request) async {
  final countRow = await App.db.queryOne(
    'SELECT COUNT(*) AS c FROM orders WHERE deleted_at IS NOT NULL',
  );
  final count = (countRow?['c'] as int?) ?? 0;
  if (count == 0) {
    throw ApiException.badRequest('Tidak ada pesanan di sampah.');
  }

  await App.db.execute(
    'UPDATE orders SET deleted_at = NULL WHERE deleted_at IS NOT NULL',
  );
  return jsonOk({'message': '$count pesanan berhasil dipulihkan.'});
}

Future<Response> _forceDelete(Request request, String id) async {
  final orderId = _parseId(id);
  final order = await App.db.queryOne('SELECT * FROM orders WHERE id = ?', [
    orderId,
  ]);
  if (order == null || order['deleted_at'] == null) {
    throw ApiException.notFound('Pesanan tidak ditemukan di sampah.');
  }

  await App.db.transaction((tx) async {
    // Eksplisit seperti PHP; sisanya (purchase_orders, notifications)
    // ikut terhapus otomatis lewat FK ON DELETE CASCADE.
    await tx.execute('DELETE FROM order_items WHERE order_id = ?', [orderId]);
    await tx.execute(
      'DELETE FROM order_status_logs WHERE order_id = ?',
      [orderId],
    );
    await tx.execute('DELETE FROM payments WHERE order_id = ?', [orderId]);
    await tx.execute('DELETE FROM orders WHERE id = ?', [orderId]);
  });

  return jsonOk({
    'message':
        'Pesanan #${order['order_number']} berhasil dihapus permanen.',
  });
}

int _parseId(String id) {
  final value = int.tryParse(id);
  if (value == null || value <= 0) {
    throw ApiException.badRequest('ID pesanan tidak valid');
  }
  return value;
}
