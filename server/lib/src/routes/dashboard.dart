import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../app.dart';
import '../auth.dart';
import '../http.dart';
import '../services/orders.dart';
import 'catalog.dart' show productJson;

/// Route dashboard pelanggan — logika sama dengan `Dashboard.php`.
Router dashboardRoutes() {
  final r = Router()
    ..get('/api/dashboard', withAuth(_dashboard))
    ..get('/api/dashboard/credit-detail',
        withAuth(_creditDetail, roles: ['corporate']));
  return r;
}

const _creditLimit = 250000000; // sama dengan PHP (hardcoded)
const _dueDateLabel = '12 Jul 2026'; // sama dengan PHP (hardcoded)

Future<Response> _dashboard(Request request) async {
  final userId = authUserId(request);
  final role = authRole(request);
  if (role == 'corporate') return _corporateDashboard(userId);
  return _individualDashboard(userId);
}

// ------------------------------------------------------------- individual

Future<Response> _individualDashboard(int userId) async {
  // Kode pelanggan: SBT-0001 dst.
  final customer = await App.db.queryOne(
    'SELECT id FROM individual_customers WHERE user_id = ?',
    [userId],
  );

  final activeRow = await App.db.queryOne(
    'SELECT COUNT(*) AS n FROM orders WHERE customer_id = ? '
    "AND status IN ('pending','verified','processing','ready_to_ship') "
    'AND deleted_at IS NULL',
    [userId],
  );

  final recentRows = await App.db.query(
    'SELECT * FROM orders WHERE customer_id = ? AND deleted_at IS NULL '
    'ORDER BY created_at DESC LIMIT 5',
    [userId],
  );

  final recent = <Map<String, dynamic>>[];
  for (final r in recentRows) {
    final order = r.toColumnMap();
    final firstItem = await App.db.queryOne(
      'SELECT products.product_name FROM order_items '
      'LEFT JOIN products ON products.id = order_items.product_id '
      'WHERE order_items.order_id = ? ORDER BY order_items.id ASC LIMIT 1',
      [order['id']],
    );
    final countRow = await App.db.queryOne(
      'SELECT COUNT(*) AS n FROM order_items WHERE order_id = ?',
      [order['id']],
    );
    recent.add({
      ...orderJson(order),
      'product_name': firstItem?['product_name'] ?? '-',
      'item_count': (countRow?['n'] as int?) ?? 0,
    });
  }

  final recommended = await App.db.query(
    'SELECT * FROM products WHERE is_active = 1 '
    'ORDER BY RAND() LIMIT 3',
  );

  final shipped = await App.db.queryOne(
    'SELECT * FROM orders WHERE customer_id = ? AND deleted_at IS NULL '
    "AND status IN ('shipped','processing','ready_to_ship') "
    'ORDER BY created_at DESC LIMIT 1',
    [userId],
  );

  return jsonOk({
    'customer_name': null, // diisi client dari session/token
    'customer_id': _customerCode(customer?.toColumnMap()),
    'active_orders': (activeRow?['n'] as int?) ?? 0,
    'recent_orders': recent,
    'recommended_products': [
      for (final p in recommended) productJson(p.toColumnMap()),
    ],
    'latest_shipped_order':
        shipped == null ? null : orderJson(shipped.toColumnMap()),
  });
}

// -------------------------------------------------------------- corporate

Future<Response> _corporateDashboard(int userId) async {
  final customer = await App.db.queryOne(
    'SELECT * FROM corporate_customers WHERE user_id = ?',
    [userId],
  );
  final companyName = customer?['company_name'] ?? '-';

  final allOrders = await App.db.query(
    'SELECT status, total_amount FROM orders WHERE customer_id = ? '
    "AND customer_type = 'corporate' AND deleted_at IS NULL",
    [userId],
  );

  var activePo = 0, completed = 0, pendingPayment = 0, monthly = 0;
  final startOfMonth = _monthStart();
  final endOfMonth = _monthEnd();
  var creditUsed = 0, pendingBill = 0;

  for (final r in allOrders) {
    final status = '${r['status']}';
    final amount = (r['total_amount'] as num?)?.toInt() ?? 0;
    if (const ['pending', 'verified', 'processing', 'ready_to_ship']
        .contains(status)) {
      activePo++;
    }
    if (status == 'completed') completed++;
    if (status == 'pending') pendingPayment++;
    if (const ['pending', 'verified', 'processing', 'ready_to_ship', 'shipped']
        .contains(status)) {
      creditUsed += amount;
    }
    if (const ['pending', 'verified'].contains(status)) pendingBill += amount;
  }

  final monthlyRow = await App.db.queryOne(
    'SELECT COUNT(*) AS n FROM orders WHERE customer_id = ? '
    "AND customer_type = 'corporate' AND deleted_at IS NULL "
    'AND created_at >= ? AND created_at <= ?',
    [userId, startOfMonth, '$endOfMonth 23:59:59'],
  );
  monthly = (monthlyRow?['n'] as int?) ?? 0;

  final recentRows = await App.db.query(
    'SELECT * FROM orders WHERE customer_id = ? '
    "AND customer_type = 'corporate' AND deleted_at IS NULL "
    'ORDER BY created_at DESC LIMIT 5',
    [userId],
  );

  final shipped = await App.db.queryOne(
    'SELECT * FROM orders WHERE customer_id = ? '
    "AND customer_type = 'corporate' AND deleted_at IS NULL "
    "AND status IN ('shipped','processing','ready_to_ship') "
    'ORDER BY created_at DESC LIMIT 1',
    [userId],
  );

  final creditAvailable = _creditLimit - creditUsed;

  return jsonOk({
    'customer_name': null,
    'company_name': companyName,
    'active_po_count': activePo,
    'monthly_transaction_count': monthly,
    'pending_payment_count': pendingPayment,
    'completed_count': completed,
    'recent_orders': [
      for (final r in recentRows) orderJson(r.toColumnMap()),
    ],
    'credit_limit': _creditLimit,
    'credit_used': creditUsed,
    'credit_available': creditAvailable < 0 ? 0 : creditAvailable,
    'credit_percentage':
        _creditLimit > 0 ? ((creditUsed / _creditLimit) * 100).round() : 0,
    'running_bill': pendingBill,
    'due_date': _dueDateLabel,
    'latest_shipped_order':
        shipped == null ? null : orderJson(shipped.toColumnMap()),
  });
}

// ----------------------------------------------------------- credit detail

Future<Response> _creditDetail(Request request) async {
  final userId = authUserId(request);

  final customer = await App.db.queryOne(
    'SELECT * FROM corporate_customers WHERE user_id = ?',
    [userId],
  );

  final sums = await App.db.queryOne(
    'SELECT '
    "COALESCE(SUM(CASE WHEN status IN ('pending','verified','processing',"
    "'ready_to_ship','shipped') THEN total_amount END), 0) AS credit_used, "
    "COALESCE(SUM(CASE WHEN status IN ('pending','verified') "
    'THEN total_amount END), 0) AS pending_bill '
    'FROM orders WHERE customer_id = ? AND customer_type = \'corporate\' '
    'AND deleted_at IS NULL',
    [userId],
  );

  final creditUsed = (sums?['credit_used'] as num?)?.toInt() ?? 0;
  final pendingBill = (sums?['pending_bill'] as num?)?.toInt() ?? 0;
  final creditAvailable = _creditLimit - creditUsed;

  final unpaid = await App.db.query(
    'SELECT * FROM orders WHERE customer_id = ? '
    "AND customer_type = 'corporate' AND deleted_at IS NULL "
    "AND status IN ('pending','verified') "
    'ORDER BY created_at DESC',
    [userId],
  );
  final paid = await App.db.query(
    'SELECT * FROM orders WHERE customer_id = ? '
    "AND customer_type = 'corporate' AND deleted_at IS NULL "
    "AND status = 'completed' ORDER BY created_at DESC LIMIT 5",
    [userId],
  );

  return jsonOk({
    'company_name': customer?['company_name'] ?? '-',
    'credit_limit': _creditLimit,
    'credit_used': creditUsed,
    'credit_available': creditAvailable < 0 ? 0 : creditAvailable,
    'credit_percentage':
        _creditLimit > 0 ? ((creditUsed / _creditLimit) * 100).round() : 0,
    'running_bill': pendingBill,
    'due_date': _dueDateLabel,
    'unpaid_orders': [
      for (final r in unpaid) orderJson(r.toColumnMap()),
    ],
    'paid_orders': [
      for (final r in paid) orderJson(r.toColumnMap()),
    ],
  });
}

// ---------------------------------------------------------------- helpers

/// Kode pelanggan persis format PHP: `SBT-` + id dipad4 (SBT-0001).
String? _customerCode(Map<String, dynamic>? customer) {
  if (customer == null) return '-';
  final id = (customer['id'] as num?)?.toInt() ?? 0;
  return 'SBT-${id.toString().padLeft(4, '0')}';
}

String _monthStart() {
  final now = DateTime.now();
  return '${now.year}-${now.month.toString().padLeft(2, '0')}-01';
}

String _monthEnd() {
  final now = DateTime.now();
  final next = DateTime(now.year, now.month + 1, 0); // hari terakhir bulan ini
  return '${now.year}-${now.month.toString().padLeft(2, '0')}-'
      '${next.day.toString().padLeft(2, '0')}';
}
