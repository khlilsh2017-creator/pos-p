import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/app_theme.dart';
import '../core/auth_service.dart';
import '../models/models.dart';
import '../widgets/common_widgets.dart';
import 'add_order_screen.dart';
import 'orders_screen.dart';
import 'prep_screen.dart';
import 'products_screen.dart';
import 'rlv_screen.dart';
import 'driver_screen.dart';

class MainShell extends StatefulWidget {
  final UserModel user;
  const MainShell({super.key, required this.user});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  String _currentScreenId = 'add_order';
  OrderModel? _editingOrder;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    if (widget.user.isDriver) {
      _currentScreenId = 'driver';
    } else {
      final pinned = AuthService.instance.pinnedScreen.value;
      _currentScreenId = pinned.isNotEmpty ? pinned : 'add_order';
    }
  }

  void _openScreen(String id, {OrderModel? editOrder}) {
    setState(() {
      _editingOrder = editOrder;
      _currentScreenId = id;
    });
  }

  int get _bottomNavIndex {
    switch (_currentScreenId) {
      case 'add_order':
        return 0;
      case 'orders':
        return 1;
      case 'prep':
        return 2;
      case 'products':
        return 3;
      case 'rlv':
      case 'driver':
        return 4;
      default:
        return 0;
    }
  }

  String get _currentTitle {
    switch (_currentScreenId) {
      case 'add_order':
        return _editingOrder != null ? 'تعديل الطلب #${_editingOrder!.id}' : 'إنشاء طلب إنترنت';
      case 'orders':
        return 'إدارة الطلبات والمندوبين';
      case 'prep':
        return 'تجهيز وتغليف الطلبات';
      case 'products':
        return 'إدارة المنتجات والمخزون';
      case 'rlv':
        return 'الولاء والحجوزات والسندات';
      case 'driver':
        return 'المندوب الميداني';
      default:
        return 'ابن المختار POS';
    }
  }

  Widget _buildBody() {
    switch (_currentScreenId) {
      case 'add_order':
        return AddOrderScreen(
          key: ValueKey('add_${_editingOrder?.id ?? "new"}'),
          editingOrder: _editingOrder,
          onSaved: () {
            setState(() => _editingOrder = null);
          },
          onOpenOrders: () => _openScreen('orders'),
        );
      case 'orders':
        return OrdersScreen(
          onEditOrder: (order) => _openScreen('add_order', editOrder: order),
        );
      case 'prep':
        return const PrepScreen();
      case 'products':
        return const ProductsScreen();
      case 'rlv':
        return const RlvScreen();
      case 'driver':
        return DriverScreen(user: widget.user);
      default:
        return AddOrderScreen(onSaved: () {}, onOpenOrders: () => _openScreen('orders'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDriverOnly = widget.user.isDriver;

    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'القائمة الرئيسية',
          icon: const Icon(Icons.menu_rounded),
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
        ),
        title: Text(_currentTitle),
        actions: [
          ValueListenableBuilder<String>(
            valueListenable: ApiClient.instance.activeServerNotifier,
            builder: (_, __, ___) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: ApiClient.instance.isBackupActive ? AppColors.primary : AppColors.success,
                      shape: BoxShape.circle,
                    ),
                  ),
                  label: Text(
                    ApiClient.instance.activeServerLabel,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                  onPressed: () => showServerSettingsSheet(context),
                ),
              );
            },
          ),
        ],
      ),
      drawer: _buildDrawer(context),
      body: _buildBody(),
      bottomNavigationBar: isDriverOnly
          ? null
          : NavigationBar(
              selectedIndex: _bottomNavIndex,
              onDestinationSelected: (idx) {
                const map = ['add_order', 'orders', 'prep', 'products', 'rlv'];
                _openScreen(map[idx]);
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.add_shopping_cart_outlined),
                  selectedIcon: Icon(Icons.add_shopping_cart_rounded),
                  label: 'إنشاء طلب',
                ),
                NavigationDestination(
                  icon: Icon(Icons.receipt_long_outlined),
                  selectedIcon: Icon(Icons.receipt_long_rounded),
                  label: 'الطلبات',
                ),
                NavigationDestination(
                  icon: Icon(Icons.inventory_2_outlined),
                  selectedIcon: Icon(Icons.inventory_2_rounded),
                  label: 'التجهيز',
                ),
                NavigationDestination(
                  icon: Icon(Icons.category_outlined),
                  selectedIcon: Icon(Icons.category_rounded),
                  label: 'المنتجات',
                ),
                NavigationDestination(
                  icon: Icon(Icons.workspace_premium_outlined),
                  selectedIcon: Icon(Icons.workspace_premium_rounded),
                  label: 'الولاء',
                ),
              ],
            ),
    );
  }

  Widget _buildDrawer(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.navy, AppColors.primary],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.asset('assets/icon.png', width: 52, height: 52),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.user.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${widget.user.role} • @${widget.user.username}',
                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ValueListenableBuilder<String>(
                valueListenable: AuthService.instance.pinnedScreen,
                builder: (_, pinned, __) {
                  return ListView(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                    children: [
                      _drawerSection('الطلبات والمبيعات'),
                      _drawerItem(
                        id: 'add_order',
                        title: 'إنشاء طلب إنترنت',
                        subtitle: 'إضافة وتعديل الطلبات والصور والواتساب',
                        icon: Icons.add_circle_outline_rounded,
                        color: AppColors.primary,
                        pinned: pinned == 'add_order',
                      ),
                      _drawerItem(
                        id: 'orders',
                        title: 'إدارة طلبات الإنترنت',
                        subtitle: 'الحالات، الفواتير، وتسويات المندوبين',
                        icon: Icons.list_alt_rounded,
                        color: AppColors.success,
                        pinned: pinned == 'orders',
                      ),
                      _drawerItem(
                        id: 'prep',
                        title: 'تجهيز وتغليف الطلبات',
                        subtitle: 'فحص القطع والموديلات وتأكيد الجاهزية',
                        icon: Icons.inventory_2_rounded,
                        color: AppColors.warning,
                        pinned: pinned == 'prep',
                      ),
                      _drawerItem(
                        id: 'products',
                        title: 'إدارة المنتجات والمخزون',
                        subtitle: 'الأصناف، التسوية، الأقسام، والباركود',
                        icon: Icons.storefront_rounded,
                        color: AppColors.cyan,
                        pinned: pinned == 'products',
                      ),
                      _drawerItem(
                        id: 'rlv',
                        title: 'الولاء والحجوزات والسندات',
                        subtitle: 'الحجوزات، العربون، النقاط، والكوبونات',
                        icon: Icons.workspace_premium_rounded,
                        color: AppColors.purple,
                        pinned: pinned == 'rlv',
                      ),
                      const Divider(height: 20),
                      _drawerSection('التوصيل الميداني'),
                      _drawerItem(
                        id: 'driver',
                        title: 'تطبيق المندوب الميداني',
                        subtitle: 'استلام وتسليم الطلبات والمرتجعات',
                        icon: Icons.delivery_dining_rounded,
                        color: AppColors.cyan,
                        pinned: pinned == 'driver',
                      ),
                      const Divider(height: 20),
                      _drawerSection('النظام والمظهر'),
                      ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.danger.withAlpha(24),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.dns_rounded, color: AppColors.danger, size: 20),
                        ),
                        title: const Text('إعدادات الخادم (Failover)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                        subtitle: Text(ApiClient.instance.activeBaseUrl, style: const TextStyle(fontSize: 11.5)),
                        onTap: () {
                          Navigator.pop(context);
                          showServerSettingsSheet(context);
                        },
                      ),
                      ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.navy.withAlpha(24),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                            color: isDark ? Colors.amber : AppColors.navy,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          isDark ? 'الوضع النهاري' : 'الوضع الليلي',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                        onTap: () => AuthService.instance.toggleDarkMode(),
                      ),
                    ],
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  side: BorderSide(color: AppColors.danger.withAlpha(90)),
                  minimumSize: const Size(double.infinity, 46),
                ),
                onPressed: () async {
                  Navigator.pop(context);
                  final ok = await showConfirmDialog(
                    context,
                    title: 'تسجيل الخروج',
                    message: 'هل تريد تسجيل الخروج من حسابك الحالي؟',
                    confirmLabel: 'خروج',
                    isDanger: true,
                  );
                  if (ok) await AuthService.instance.logout();
                },
                icon: const Icon(Icons.logout_rounded),
                label: const Text('تسجيل الخروج'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _drawerSection(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      child: Text(
        title,
        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.lightMuted),
      ),
    );
  }

  Widget _drawerItem({
    required String id,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required bool pinned,
  }) {
    final active = _currentScreenId == id;
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: active ? color.withAlpha(24) : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
      ),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withAlpha(28),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: active ? FontWeight.w800 : FontWeight.w700,
            fontSize: 13.5,
            color: active ? color : null,
          ),
        ),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 11)),
        trailing: IconButton(
          tooltip: pinned ? 'صفحة البداية المثبتة' : 'تثبيت كصفحة بداية',
          icon: Icon(
            pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
            size: 18,
            color: pinned ? AppColors.warning : AppColors.lightMuted,
          ),
          onPressed: () async {
            await AuthService.instance.setPinnedScreen(id);
            if (mounted) {
              showAppSnack(context, 'تم تثبيت "$title" كشاشة بداية افتراضية', isSuccess: true);
            }
          },
        ),
        onTap: () {
          Navigator.pop(context);
          _openScreen(id);
        },
      ),
    );
  }
}
