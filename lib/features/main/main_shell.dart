import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../main.dart';
import '../auth/login_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../orders/orders_screen.dart';
import '../orders/subscriptions_screen.dart';
import '../subscriptions/subscription_foods_screen.dart';
import '../foods/categories_screen.dart';
import '../foods/foods_screen.dart';
import '../foods/addons_screen.dart';
import '../pos/pos_screen.dart';
import '../settings/settings_screen.dart';
import '../settings/delivery_zone_screen.dart';
import '../business/business_plan_screen.dart';
import '../wallet/wallet_screen.dart';
import '../reviews/reviews_screen.dart';
import '../payments/payments_screen.dart';
import '../employees/employees_screen.dart';

class _NavItem {
  final String key;
  final IconData icon;
  final String label;
  const _NavItem(this.key, this.icon, this.label);
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  String _selected = 'dashboard';
  bool _sidebarCollapsed = false;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  static const _bottomNav = [
    _NavItem('dashboard', Icons.dashboard_rounded, 'Home'),
    _NavItem('orders', Icons.shopping_bag_rounded, 'Orders'),
    _NavItem('pos', Icons.point_of_sale_rounded, 'POS'),
    _NavItem('foods', Icons.fastfood_rounded, 'Foods'),
    _NavItem('more', Icons.menu_rounded, 'More'),
  ];

  Widget _getScreen() {
    switch (_selected) {
      case 'dashboard':     return const DashboardScreen();
      case 'pos':           return const PosScreen();
      case 'orders':        return const OrdersScreen();
      case 'subscriptions': return const SubscriptionsScreen();
      case 'subscription_foods': return const SubscriptionFoodsScreen();
      case 'categories':    return const CategoriesScreen();
      case 'foods':         return const FoodsScreen();
      case 'addons':        return const AddonsScreen();
      case 'business_plan': return const BusinessPlanScreen();
      case 'wallet':        return const WalletScreen();
      case 'payments':      return const PaymentsScreen();
      case 'reviews':       return const ReviewsScreen();
      case 'employees':     return const EmployeesScreen();
      case 'employee_roles': return const EmployeeRoleScreen();
      case 'delivery_zone': return const DeliveryZoneScreen(embedded: true);
      case 'settings':      return const SettingsScreen();
      default:              return const DashboardScreen();
    }
  }

  String _getTitle() {
    switch (_selected) {
      case 'dashboard':     return 'Dashboard';
      case 'pos':           return 'Point of Sale';
      case 'orders':        return 'Orders';
      case 'subscriptions': return 'Subscriptions';
      case 'subscription_foods': return 'Subscription Foods';
      case 'categories':    return 'Categories';
      case 'foods':         return 'Foods';
      case 'addons':        return 'Addons';
      case 'business_plan': return 'Business Plan';
      case 'wallet':        return 'My Wallet';
      case 'payments':      return 'Payments';
      case 'reviews':       return 'Reviews';
      case 'employees':     return 'Employees';
      case 'employee_roles': return 'Employee Roles';
      case 'delivery_zone': return 'Delivery Zone';
      case 'settings':      return 'Settings';
      default:              return 'Dashboard';
    }
  }

  bool get _isMainNavItem {
    const mainKeys = ['dashboard', 'orders', 'pos', 'foods'];
    return mainKeys.contains(_selected);
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 768;
    if (isMobile) {
      return _buildMobile();
    }
    return _buildDesktop();
  }

  // ══════════════════════════════════
  // MOBILE
  // ══════════════════════════════════
  Widget _buildMobile() {
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        shadowColor: Colors.black12,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.menu_rounded, color: Color(0xFF1A1A1A)),
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
        ),
        title: Text(_getTitle(), style: const TextStyle(
            fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF1A1A1A))),
        actions: [
          Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                  color: kOrangeLight, borderRadius: BorderRadius.circular(20)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.store_rounded, color: kOrange, size: 14),
                const SizedBox(width: 4),
                Text(
                    FirebaseAuth.instance.currentUser?.email?.split('@').first ?? 'BF',
                    style: const TextStyle(color: kOrange,
                        fontWeight: FontWeight.w600, fontSize: 11)),
              ])),
        ],
      ),
      drawer: Drawer(
          backgroundColor: kSidebar, child: _buildDrawerContent()),
      body: _getScreen(),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildBottomNav() {
    return Container(
      decoration: BoxDecoration(color: Colors.white,
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 12, offset: const Offset(0, -2))]),
      child: SafeArea(
        child: SizedBox(
          height: 60,
          child: Row(
            children: _bottomNav.map((item) {
              final bool isActive = (item.key == 'more')
                  ? !_isMainNavItem
                  : (_selected == item.key);
              return Expanded(
                child: GestureDetector(
                  onTap: () {
                    if (item.key == 'more') {
                      _scaffoldKey.currentState?.openDrawer();
                    } else {
                      setState(() => _selected = item.key);
                    }
                  },
                  child: Container(
                    color: Colors.transparent,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(item.icon, size: 22,
                            color: isActive ? kOrange : Colors.grey.shade400),
                        const SizedBox(height: 3),
                        Text(item.label, style: TextStyle(
                            fontSize: 10,
                            fontWeight: isActive
                                ? FontWeight.w700 : FontWeight.w500,
                            color: isActive
                                ? kOrange : Colors.grey.shade400)),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildDrawerContent() {
    return Column(children: [
      Container(
        padding: const EdgeInsets.fromLTRB(20, 56, 20, 20),
        decoration: const BoxDecoration(
            gradient: LinearGradient(
                colors: [kOrange, kOrangeDark],
                begin: Alignment.topLeft, end: Alignment.bottomRight)),
        child: Row(children: [
          Container(width: 44, height: 44,
              decoration: BoxDecoration(color: Colors.white24,
                  borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.restaurant_menu_rounded,
                  color: Colors.white, size: 24)),
          const SizedBox(width: 12),
          Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('BF Restaurant', style: TextStyle(
                color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
            Text(FirebaseAuth.instance.currentUser?.email ?? '',
                style: const TextStyle(color: Colors.white70, fontSize: 11),
                overflow: TextOverflow.ellipsis),
          ])),
        ]),
      ),
      Expanded(child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(children: [
          _drawerSection('MAIN'),
          _drawerItem('dashboard', Icons.dashboard_rounded, 'Dashboard'),
          _drawerItem('pos', Icons.point_of_sale_rounded, 'POS'),
          _drawerSection('ORDERS'),
          _drawerItem('orders', Icons.shopping_bag_rounded, 'Orders'),
          _drawerItem('subscriptions', Icons.calendar_month_rounded, 'Subscriptions'),
          _drawerItem('subscription_foods', Icons.restaurant_menu_rounded, 'Subscription Foods'),
          _drawerSection('FOOD MANAGEMENT'),
          _drawerItem('categories', Icons.category_rounded, 'Categories'),
          _drawerItem('foods', Icons.fastfood_rounded, 'Foods'),
          _drawerItem('addons', Icons.add_circle_outline_rounded, 'Addons'),
          _drawerSection('BUSINESS'),
          _drawerItem('business_plan', Icons.business_center_rounded, 'Business Plan'),
          _drawerItem('wallet', Icons.account_balance_wallet_rounded, 'My Wallet'),
          _drawerItem('payments', Icons.payments_rounded, 'Payments'),
          _drawerItem('reviews', Icons.star_rounded, 'Reviews'),
          _drawerSection('TEAM'),
          _drawerItem('employees', Icons.groups_rounded, 'Employees'),
          _drawerItem('employee_roles', Icons.badge_rounded, 'Employee Roles'),
          _drawerSection('SETTINGS'),
          _drawerItem('settings', Icons.settings_rounded, 'Settings'),
          _drawerItem('delivery_zone', Icons.map_rounded, 'Delivery Zone'),
        ]),
      )),
      GestureDetector(
        onTap: () async {
          await FirebaseAuth.instance.signOut();
          if (mounted) {
            Navigator.pushReplacement(context,
                MaterialPageRoute(builder: (_) => const LoginScreen()));
          }
        },
        child: Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.red.shade200)),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.logout_rounded, color: Colors.red.shade600, size: 18),
              const SizedBox(width: 8),
              Text('Logout', style: TextStyle(color: Colors.red.shade600,
                  fontWeight: FontWeight.w700, fontSize: 14)),
            ])),
      ),
      const SizedBox(height: 8),
    ]);
  }

  Widget _drawerSection(String label) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Text(label, style: TextStyle(
          color: Colors.white.withValues(alpha: 0.4),
          fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 1)));

  Widget _drawerItem(String key, IconData icon, String label) {
    final bool isActive = _selected == key;
    return GestureDetector(
      onTap: () {
        setState(() => _selected = key);
        Navigator.pop(context);
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
            color: isActive ? kOrange.withValues(alpha: 0.2) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: isActive
                ? Border.all(color: kOrange.withValues(alpha: 0.4)) : null),
        child: Row(children: [
          Icon(icon, size: 20,
              color: isActive ? kOrange : Colors.white.withValues(alpha: 0.7)),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(fontSize: 14,
              color: isActive ? kOrange : Colors.white.withValues(alpha: 0.85),
              fontWeight: isActive ? FontWeight.w700 : FontWeight.w500)),
        ]),
      ),
    );
  }

  // ══════════════════════════════════
  // DESKTOP
  // ══════════════════════════════════
  Widget _buildDesktop() {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      body: Row(children: [
        _buildSidebar(),
        Expanded(child: Column(children: [
          _buildTopBar(),
          Expanded(child: _getScreen()),
        ])),
      ]),
    );
  }

  Widget _buildSidebar() {
    final double w = _sidebarCollapsed ? 70.0 : 240.0;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: w, color: kSidebar,
      child: Column(children: [
        Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(border: Border(
              bottom: BorderSide(
                  color: Colors.white.withValues(alpha: 0.08)))),
          child: Row(children: [
            Container(width: 36, height: 36,
                decoration: BoxDecoration(color: kOrange,
                    borderRadius: BorderRadius.circular(10)),
                child: const Icon(Icons.restaurant_menu_rounded,
                    color: Colors.white, size: 20)),
            if (!_sidebarCollapsed) ...[
              const SizedBox(width: 10),
              const Expanded(child: Text('BF Restaurant',
                  style: TextStyle(color: Colors.white,
                      fontWeight: FontWeight.w700, fontSize: 14))),
            ],
          ]),
        ),
        Expanded(child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(children: [
            _sidebarSection('MAIN'),
            _sidebarItem('dashboard', Icons.dashboard_rounded, 'Dashboard'),
            _sidebarItem('pos', Icons.point_of_sale_rounded, 'POS'),
            _sidebarSection('ORDERS'),
            _sidebarItem('orders', Icons.shopping_bag_rounded, 'Orders'),
            _sidebarItem('subscriptions', Icons.calendar_month_rounded, 'Subscriptions'),
            _sidebarItem('subscription_foods', Icons.restaurant_menu_rounded, 'Subscription Foods'),
            _sidebarSection('FOOD MANAGEMENT'),
            _sidebarItem('categories', Icons.category_rounded, 'Categories'),
            _sidebarItem('foods', Icons.fastfood_rounded, 'Foods'),
            _sidebarItem('addons', Icons.add_circle_outline_rounded, 'Addons'),
            _sidebarSection('BUSINESS'),
            _sidebarItem('business_plan', Icons.business_center_rounded, 'Business Plan'),
            _sidebarItem('wallet', Icons.account_balance_wallet_rounded, 'My Wallet'),
            _sidebarItem('payments', Icons.payments_rounded, 'Payments'),
            _sidebarItem('reviews', Icons.star_rounded, 'Reviews'),
            _sidebarSection('TEAM'),
            _sidebarItem('employees', Icons.groups_rounded, 'Employees'),
            _sidebarItem('employee_roles', Icons.badge_rounded, 'Employee Roles'),
            _sidebarSection('SETTINGS'),
            _sidebarItem('settings', Icons.settings_rounded, 'Settings'),
            _sidebarItem('delivery_zone', Icons.map_rounded, 'Delivery Zone'),
          ]),
        )),
        _sidebarItem('logout', Icons.logout_rounded, 'Logout', isLogout: true),
        const SizedBox(height: 8),
      ]),
    );
  }

  Widget _sidebarSection(String label) {
    if (_sidebarCollapsed) return const SizedBox(height: 8);
    return Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text(label, style: TextStyle(
            color: Colors.white.withValues(alpha: 0.4),
            fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 1)));
  }

  Widget _sidebarItem(String key, IconData icon, String label,
      {bool isLogout = false}) {
    final bool isActive = _selected == key;
    return GestureDetector(
      onTap: () async {
        if (key == 'logout') {
          await FirebaseAuth.instance.signOut();
          if (mounted) {
            Navigator.pushReplacement(context,
                MaterialPageRoute(builder: (_) => const LoginScreen()));
          }
          return;
        }
        setState(() => _selected = key);
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        padding: EdgeInsets.symmetric(
            horizontal: _sidebarCollapsed ? 0 : 12, vertical: 10),
        decoration: BoxDecoration(
            color: isActive ? kOrange.withValues(alpha: 0.2) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: isActive
                ? Border.all(color: kOrange.withValues(alpha: 0.4)) : null),
        child: Row(
          mainAxisAlignment: _sidebarCollapsed
              ? MainAxisAlignment.center : MainAxisAlignment.start,
          children: [
            Icon(icon, size: 20,
                color: isActive
                    ? kOrange
                    : (isLogout
                    ? Colors.red.shade300
                    : Colors.white.withValues(alpha: 0.7))),
            if (!_sidebarCollapsed) ...[
              const SizedBox(width: 10),
              Text(label, style: TextStyle(fontSize: 13,
                  color: isActive
                      ? kOrange
                      : (isLogout
                      ? Colors.red.shade300
                      : Colors.white.withValues(alpha: 0.85)),
                  fontWeight:
                  isActive ? FontWeight.w700 : FontWeight.w500)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(color: Colors.white,
          boxShadow: [BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 8, offset: const Offset(0, 2))]),
      child: Row(children: [
        IconButton(
            icon: Icon(_sidebarCollapsed
                ? Icons.menu_open_rounded : Icons.menu_rounded),
            onPressed: () =>
                setState(() => _sidebarCollapsed = !_sidebarCollapsed)),
        const SizedBox(width: 8),
        Text(_getTitle(), style: const TextStyle(
            fontSize: 18, fontWeight: FontWeight.w800,
            color: Color(0xFF1A1A1A))),
        const Spacer(),
        Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
                color: kOrangeLight, borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              const Icon(Icons.store_rounded, color: kOrange, size: 16),
              const SizedBox(width: 6),
              Text(
                  FirebaseAuth.instance.currentUser?.email?.split('@').first
                      ?? 'Restaurant',
                  style: const TextStyle(color: kOrange,
                      fontWeight: FontWeight.w600, fontSize: 13)),
            ])),
      ]),
    );
  }
}