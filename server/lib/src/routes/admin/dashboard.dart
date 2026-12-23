import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../app.dart';
import '../../auth.dart';
import '../../http.dart';

/// Dashboard admin — logika sama dengan `Admin/Dashboard.php`.
Router adminDashboardRoutes() {
  final r = Router()
    ..get('/api/admin/dashboard', withAdmin(_index));
  return r;
}

Future<Response> _index(Request request) async {
  final pendingOrders = await App.db.queryOne(
    "SELECT COUNT(*) AS n FROM orders WHERE status = 'pending' "
    'AND deleted_at IS NULL',
  );

  // Catatan: ikatan payments→orders TANPA filter deleted_at (persis PHP).
  final pendingPayments = await App.db.queryOne(
    "SELECT COUNT(*) AS n FROM payments "
    "JOIN orders ON orders.id = payments.order_id "
    "WHERE payments.status = 'pending' "
    "AND orders.status NOT IN ('completed', 'cancelled')",
  );

  final lowStock = await App.db.queryOne(
    'SELECT COUNT(*) AS n FROM products WHERE stock_quantity < 10',
  );

  final totalOrders = await App.db.queryOne(
    'SELECT COUNT(*) AS n FROM orders WHERE deleted_at IS NULL',
  );

  final recentRows = await App.db.query(
    'SELECT orders.*, users.full_name, users.user_type, '
    '(SELECT product_name FROM order_items '
    ' JOIN products ON products.id = order_items.product_id '
    ' WHERE order_items.order_id = orders.id LIMIT 1) AS product_name, '
    '(SELECT COUNT(*) FROM order_items '
    ' WHERE order_items.order_id = orders.id) AS item_count '
    'FROM orders JOIN users ON users.id = orders.customer_id '
    'WHERE orders.deleted_at IS NULL '
    'ORDER BY orders.created_at DESC LIMIT 10',
  );

  return jsonOk({
    'pending_orders': (pendingOrders?['n'] as int?) ?? 0,
    'pending_payments': (pendingPayments?['n'] as int?) ?? 0,
    'low_stock': (lowStock?['n'] as int?) ?? 0,
    'total_orders': (totalOrders?['n'] as int?) ?? 0,
    'recent_orders': [
      for (final r in recentRows) r.toColumnMap(),
    ],
  });
}
