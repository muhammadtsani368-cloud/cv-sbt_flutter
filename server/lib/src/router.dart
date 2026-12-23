import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_static/shelf_static.dart';

import 'app.dart';
import 'routes/admin/customers.dart';
import 'routes/admin/dashboard.dart';
import 'routes/admin/orders.dart';
import 'routes/admin/payments.dart';
import 'routes/admin/products.dart';
import 'routes/admin/reports.dart';
import 'routes/admin/settings.dart';
import 'routes/admin/trash.dart';
import 'routes/auth.dart';
import 'routes/catalog.dart';
import 'routes/dashboard.dart';
import 'routes/notifications.dart';
import 'routes/orders.dart';
import 'routes/po.dart';
import 'routes/profile.dart';

/// Gabungkan semua route API + static file.
///
/// Pola: modul per fitur, path API selalu diawali `api/`.
/// Selain itu (GET non-API) disajikan dari folder `public/` PHP lama —
/// gambar produk (`/assets/...`) dan upload (`/writable/uploads/...`).
Handler buildRouter() {
  final api = Router();

  api.get('/api/health', (Request request) {
    return Response.ok('{"status":"ok"}',
        headers: {'content-type': 'application/json'});
  });

  api.mount('/', authRoutes().call);
  api.mount('/', catalogRoutes().call);
  api.mount('/', orderRoutes().call);
  api.mount('/', poRoutes().call);
  api.mount('/', notificationRoutes().call);
  api.mount('/', profileRoutes().call);
  api.mount('/', dashboardRoutes().call);

  // Panel admin — setiap handler sudah dibungkus guard role `admin`.
  api.mount('/', adminDashboardRoutes().call);
  api.mount('/', adminOrderRoutes().call);
  api.mount('/', adminPaymentRoutes().call);
  api.mount('/', adminProductRoutes().call);
  api.mount('/', adminCustomerRoutes().call);
  api.mount('/', adminTrashRoutes().call);
  api.mount('/', adminReportRoutes().call);
  api.mount('/', adminSettingRoutes().call);

  final staticHandler = createStaticHandler(App.config.publicDir);

  return (Request request) {
    final path = request.url.path;
    final isApi = path == 'api' || path.startsWith('api/');
    if (isApi || request.method != 'GET') {
      return api(request);
    }
    return staticHandler(request);
  };
}
