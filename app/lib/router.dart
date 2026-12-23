import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'pages/admin/customers.dart';
import 'pages/admin/dashboard.dart';
import 'pages/admin/orders.dart';
import 'pages/admin/payments.dart';
import 'pages/admin/products.dart';
import 'pages/admin/reports.dart';
import 'pages/admin/settings.dart';
import 'pages/admin/trash.dart';
import 'pages/auth.dart';
import 'pages/cart.dart';
import 'pages/catalog.dart';
import 'pages/dashboard.dart';
import 'pages/notifications.dart';
import 'pages/orders.dart';
import 'pages/po.dart';
import 'pages/profile.dart';
import 'state/auth.dart';
import 'state/cart.dart';

/// Path yang boleh diakses tanpa login.
bool _isPublic(String loc) =>
    loc == '/' ||
    loc == '/login' ||
    loc == '/register' ||
    loc == '/forgot-password' ||
    loc.startsWith('/products');

GoRouter buildRouter(AuthState auth) {
  return GoRouter(
    initialLocation: '/',
    refreshListenable: auth,
    redirect: (context, state) {
      final loading = auth.status == AuthStatus.loading;
      final loggedIn = auth.status == AuthStatus.authenticated;
      final loc = state.matchedLocation;

      if (loading) return loc == '/loading' ? null : '/loading';
      if (loc == '/') return loggedIn ? auth.homePath : '/products';

      // Tamu mengakses halaman terlindungi → login.
      if (!loggedIn && !_isPublic(loc)) return '/login';

      // Sudah login membuka halaman auth → ke home.
      if (loggedIn &&
          (loc == '/login' || loc == '/register' || loc == '/forgot-password')) {
        return auth.homePath;
      }
      if (!loggedIn) return null;

      // Guard per role.
      if (loc.startsWith('/admin') && !auth.isAdmin) return auth.homePath;
      if (loc == '/cart' && !auth.isIndividual) return auth.homePath;
      if (loc.startsWith('/po') && !auth.isCorporate) return auth.homePath;
      if ((loc == '/orders' || loc.startsWith('/orders/')) &&
          !auth.isIndividual &&
          !auth.isCorporate) {
        return auth.homePath;
      }
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (_, __) => const SizedBox.shrink()),
      GoRoute(path: '/loading', builder: (_, __) => const SplashPage()),

      // --- Auth ---
      GoRoute(path: '/login', builder: (_, __) => const LoginPage()),
      GoRoute(path: '/register', builder: (_, __) => const RegisterPage()),
      GoRoute(
          path: '/forgot-password',
          builder: (_, __) => const ForgotPasswordPage()),

      // --- Katalog publik ---
      GoRoute(path: '/products', builder: (_, __) => const ProductsPage()),
      GoRoute(
        path: '/products/:id',
        builder: (_, state) =>
            ProductDetailPage(productId: int.parse(state.pathParameters['id']!)),
      ),

      // --- Pelanggan ---
      GoRoute(path: '/dashboard', builder: (_, __) => const DashboardPage()),
      GoRoute(path: '/cart', builder: (_, __) => const CartPage()),
      GoRoute(path: '/orders', builder: (_, __) => const OrdersPage()),
      GoRoute(
        path: '/orders/:id',
        builder: (_, state) =>
            OrderDetailPage(orderId: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(
          path: '/notifications',
          builder: (_, __) => const NotificationsPage()),
      GoRoute(path: '/profile', builder: (_, __) => const ProfilePage()),

      // --- Purchase Order (corporate) ---
      GoRoute(path: '/po', builder: (_, __) => const PoListPage()),
      GoRoute(path: '/po/new', builder: (_, __) => const PoFormPage()),
      GoRoute(
        path: '/po/:id',
        builder: (_, state) =>
            PoDetailPage(orderId: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/po/:id/edit',
        builder: (_, state) =>
            PoFormPage(orderId: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/po/:id/print',
        builder: (_, state) =>
            PoPrintPage(orderId: int.parse(state.pathParameters['id']!)),
      ),

      // --- Admin ---
      GoRoute(path: '/admin', builder: (_, __) => const AdminDashboardPage()),
      GoRoute(
          path: '/admin/orders', builder: (_, __) => const AdminOrdersPage()),
      GoRoute(
        path: '/admin/orders/:id',
        builder: (_, state) => AdminOrderDetailPage(
            orderId: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(
          path: '/admin/payments',
          builder: (_, __) => const AdminPaymentsPage()),
      GoRoute(
          path: '/admin/products',
          builder: (_, __) => const AdminProductsPage()),
      GoRoute(
          path: '/admin/customers',
          builder: (_, __) => const AdminCustomersPage()),
      GoRoute(
        path: '/admin/customers/:id',
        builder: (_, state) => AdminCustomerDetailPage(
            customerId: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(path: '/admin/trash', builder: (_, __) => const AdminTrashPage()),
      GoRoute(
          path: '/admin/reports',
          builder: (_, __) => const AdminReportsPage()),
      GoRoute(
          path: '/admin/settings',
          builder: (_, __) => const AdminSettingsPage()),
    ],
    errorBuilder: (_, state) => NotFoundPage(location: state.uri.toString()),
  );
}

/// Halaman404.
class NotFoundPage extends StatelessWidget {
  final String location;
  const NotFoundPage({super.key, required this.location});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Halaman Tidak Ditemukan')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('404', style: TextStyle(fontSize: 64, color: Colors.blueGrey)),
            Text('Alamat $location tidak tersedia.'),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.go('/'),
              child: const Text('Kembali ke Beranda'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Provider root — dipasang di main.dart.
class AppProviders extends StatelessWidget {
  final Widget child;
  const AppProviders({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthState()),
        ChangeNotifierProvider(create: (_) => CartState()..load()),
      ],
      child: child,
    );
  }
}
