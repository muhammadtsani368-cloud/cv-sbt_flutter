import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../app.dart';
import '../../auth.dart';
import '../../http.dart';

/// Laporan PO admin — logika sama dengan `Admin/Reports.php`.
Router adminReportRoutes() {
  final r = Router()..get('/api/admin/reports', withAdmin(_index));
  return r;
}

Future<Response> _index(Request request) async {
  final search = queryString(request, 'search');

  var sql = 'SELECT purchase_orders.*, orders.order_number, '
      'orders.total_amount, orders.status AS order_status, '
      'orders.customer_id, users.full_name, '
      'corporate_customers.company_name, corporate_customers.pic_name '
      'FROM purchase_orders '
      'JOIN orders ON orders.id = purchase_orders.order_id '
      'JOIN users ON users.id = orders.customer_id '
      'LEFT JOIN corporate_customers '
      'ON corporate_customers.user_id = users.id '
      "WHERE orders.deleted_at IS NULL";
  final params = <Object?>[];

  if (search != null && search.isNotEmpty) {
    final like = '%${_escapeLike(search)}%';
    sql += ' AND (purchase_orders.po_number LIKE ? '
        'OR orders.order_number LIKE ? '
        'OR users.full_name LIKE ? '
        'OR corporate_customers.company_name LIKE ?)';
    params.addAll([like, like, like, like]);
  }
  sql += ' ORDER BY purchase_orders.created_at DESC';

  final rows = await App.db.query(sql, params);

  return jsonOk({
    'orders': [
      for (final r in rows) r.toColumnMap(),
    ],
    'search': search,
  });
}

String _escapeLike(String s) {
  return s
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
}
