import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/theme.dart';
import '../state/auth.dart';
import '../state/cart.dart';

/// Item navigasi: (kunci, label, ikon, path).
typedef NavItem = (String, String, IconData, String);

List<NavItem> _navItems(AuthState auth) {
  if (auth.isAdmin) {
    return const [
      ('dashboard', 'Dashboard', Icons.dashboard_rounded, '/admin'),
      ('orders', 'Pesanan', Icons.receipt_long_rounded, '/admin/orders'),
      ('payments', 'Pembayaran', Icons.payments_rounded, '/admin/payments'),
      ('products', 'Produk', Icons.inventory_2_rounded, '/admin/products'),
      ('customers', 'Pelanggan', Icons.people_alt_rounded, '/admin/customers'),
      ('reports', 'Laporan', Icons.assessment_rounded, '/admin/reports'),
      ('settings', 'Pengaturan', Icons.settings_rounded, '/admin/settings'),
      ('trash', 'Sampah', Icons.delete_outline_rounded, '/admin/trash'),
    ];
  }
  if (auth.isCorporate) {
    return const [
      ('dashboard', 'Beranda', Icons.home_rounded, '/dashboard'),
      ('products', 'Produk', Icons.storefront_rounded, '/products'),
      ('po', 'Purchase Order', Icons.description_rounded, '/po'),
      ('orders', 'Pesanan', Icons.receipt_long_rounded, '/orders'),
      ('notifications', 'Notifikasi', Icons.notifications_rounded, '/notifications'),
      ('profile', 'Profil', Icons.person_rounded, '/profile'),
    ];
  }
  return const [
    ('dashboard', 'Beranda', Icons.home_rounded, '/dashboard'),
    ('products', 'Produk', Icons.storefront_rounded, '/products'),
    ('orders', 'Pesanan', Icons.receipt_long_rounded, '/orders'),
    ('cart', 'Keranjang', Icons.shopping_cart_rounded, '/cart'),
    ('notifications', 'Notifikasi', Icons.notifications_rounded, '/notifications'),
    ('profile', 'Profil', Icons.person_rounded, '/profile'),
  ];
}

List<(String, List<String>)> _adminSections() {
  return const [
    ('Operasional', ['dashboard', 'orders', 'payments']),
    ('Master', ['products', 'customers']),
    ('Lainnya', ['reports', 'settings', 'trash']),
  ];
}

/// Scaffold utama halaman terlogin: AppBar + nav adaptif + logout.
class AppScaffold extends StatefulWidget {
  final String title;
  final String current;
  final Widget child;
  final List<Widget>? actions;

  const AppScaffold({
    super.key,
    required this.title,
    required this.current,
    required this.child,
    this.actions,
  });

  @override
  State<AppScaffold> createState() => _AppScaffoldState();
}

class _AppScaffoldState extends State<AppScaffold> {
  int _unread = 0;

  @override
  void initState() {
    super.initState();
    _loadUnread();
  }

  Future<void> _loadUnread() async {
    try {
      final res = await api.get('/api/notifications/unread-count');
      if (mounted) {
        setState(() => _unread = (res['count'] as num?)?.toInt() ?? 0);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final cart = context.watch<CartState>();
    final items = _navItems(auth);
    final narrow = MediaQuery.sizeOf(context).width < 1000;
    final selectedIndex = items.indexWhere((i) => i.$1 == widget.current);

    final rail = NavigationRail(
      backgroundColor: Colors.white,
      selectedIndex: selectedIndex < 0 ? 0 : selectedIndex,
      onDestinationSelected: (idx) => context.go(items[idx].$4),
      labelType: NavigationRailLabelType.all,
      indicatorColor: kPrimary.withValues(alpha: 0.12),
      leading: const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: SbtLogo(size: 46),
      ),
      destinations: [
        for (final it in items)
          NavigationRailDestination(
            icon: Icon(it.$3, color: Colors.blueGrey.shade600),
            selectedIcon: Icon(it.$3, color: kPrimary),
            label: Text(it.$2),
          ),
      ],
    );

    final drawer = Drawer(
      backgroundColor: Colors.white,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Consumer<AuthState>(
              builder: (_, a, _) => UserAccountsDrawerHeader(
                margin: EdgeInsets.zero,
                decoration: const BoxDecoration(color: kPrimary),
                accountName: Text(
                  a.name ?? '-',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                accountEmail: Text(a.user?['email'] ?? ''),
                currentAccountPicture: CircleAvatar(
                  backgroundColor: Colors.white,
                  child: Text(
                    (a.name ?? '?').characters.first.toUpperCase(),
                    style: const TextStyle(
                      color: kPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  if (auth.isAdmin)
                    ..._buildAdminDrawerItems(context, items)
                  else
                    ..._buildFlatDrawerItems(context, items),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Divider(height: 1),
                  ),
                  _drawerTile(
                    context,
                    icon: Icons.logout_rounded,
                    label: 'Keluar',
                    selected: false,
                    onTap: () async {
                      Navigator.pop(context);
                      await context.read<AuthState>().logout();
                      if (context.mounted) context.go('/login');
                    },
                    color: Colors.red.shade700,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        titleSpacing: narrow ? null : 20,
        title: Text(
          widget.title,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        actions: [
          if (widget.actions != null) ...widget.actions!,
          if (!auth.isAdmin)
            IconButton(
              tooltip: 'Keranjang',
              onPressed: () => context.go('/cart'),
              icon: Badge(
                isLabelVisible: cart.count > 0,
                label: Text('${cart.count}'),
                child: const Icon(Icons.shopping_cart_outlined),
              ),
            ),
          IconButton(
            tooltip: 'Notifikasi',
            onPressed: () => context.go('/notifications'),
            icon: Badge(
              isLabelVisible: _unread > 0,
              label: Text('$_unread'),
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Menu akun',
            position: PopupMenuPosition.under,
            onSelected: (v) async {
              if (v == 'profile') {
                context.go('/profile');
              } else {
                await context.read<AuthState>().logout();
                if (context.mounted) context.go('/login');
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'profile',
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.person_outline),
                  title: Text(auth.name ?? 'Profil'),
                  contentPadding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'logout',
                child: ListTile(
                  dense: true,
                  leading: Icon(Icons.logout_rounded),
                  title: Text('Keluar'),
                  contentPadding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
            icon: const Icon(Icons.account_circle_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      drawer: narrow ? drawer : null,
      body: narrow
          ? widget.child
          : Row(
              children: [
                rail,
                const VerticalDivider(width: 1, thickness: 1),
                Expanded(child: widget.child),
              ],
            ),
    );
  }

  List<Widget> _buildFlatDrawerItems(BuildContext context, List<NavItem> items) {
    return [
      for (final it in items)
        _drawerTile(
          context,
          icon: it.$3,
          label: it.$2,
          selected: it.$1 == widget.current,
          onTap: () {
            Navigator.pop(context);
            context.go(it.$4);
          },
        ),
    ];
  }

  List<Widget> _buildAdminDrawerItems(BuildContext context, List<NavItem> items) {
    final byKey = {for (final it in items) it.$1: it};
    final widgets = <Widget>[];
    for (final section in _adminSections()) {
      widgets.add(_sectionLabel(section.$1));
      for (final key in section.$2) {
        final it = byKey[key];
        if (it == null) continue;
        widgets.add(_drawerTile(
          context,
          icon: it.$3,
          label: it.$2,
          selected: it.$1 == widget.current,
          onTap: () {
            Navigator.pop(context);
            context.go(it.$4);
          },
        ));
      }
    }
    return widgets;
  }

  Widget _sectionLabel(String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 16, 6),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: Colors.blueGrey.shade500,
        ),
      ),
    );
  }

  Widget _drawerTile(
    BuildContext context, {
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
    Color? color,
  }) {
    final fg = color ?? (selected ? kPrimary : Colors.blueGrey.shade700);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: ListTile(
        dense: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        leading: Icon(icon, size: 20, color: fg),
        title: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: fg,
          ),
        ),
        selected: selected,
        selectedTileColor: kPrimary.withValues(alpha: 0.08),
        onTap: onTap,
        visualDensity: const VisualDensity(vertical: -0.5),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      ),
    );
  }
}

/// Maksudkan lebar konten agar rapi di layar lebar.
class ContentWidth extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const ContentWidth({super.key, required this.child, this.maxWidth = 1200});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: child,
        ),
      ),
    );
  }
}
