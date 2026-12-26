import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api_client.dart';
import '../core/app_theme.dart';
import '../core/formatters.dart';
import '../core/pdf_invoice_service.dart';
import '../models/models.dart';
import '../widgets/common_widgets.dart';

class AddOrderScreen extends StatefulWidget {
  final OrderModel? editingOrder;
  final VoidCallback onSaved;
  final VoidCallback onOpenOrders;

  const AddOrderScreen({
    super.key,
    this.editingOrder,
    required this.onSaved,
    required this.onOpenOrders,
  });

  @override
  State<AddOrderScreen> createState() => _AddOrderScreenState();
}

class _AddOrderScreenState extends State<AddOrderScreen> {
  // Customer fields (edited via popup modal, matching add_order_ph.html)
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _extraPhoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();

  // Order fields
  final _topSearchCtrl = TextEditingController();
  final _topSearchFocus = FocusNode();
  final _deliveryFeeCtrl = TextEditingController(text: '0');
  final _discountCtrl = TextEditingController(text: '0');
  final _notesCtrl = TextEditingController();
  final _couponCtrl = TextEditingController();
  final _depositCtrl = TextEditingController(text: '0');
  final _prepaidCashCtrl = TextEditingController(text: '0');
  final _prepaidWalletCtrl = TextEditingController(text: '0');

  String _governorate = 'صنعاء';
  String _deliveryType = 'داخل صنعاء';
  bool _feePaidWithOrder = false;
  String _paymentMethod = 'عند الاستلام';
  String _discountType = 'fixed';
  bool _isReservationMode = false;
  int? _selectedDriverId;
  int? _selectedWalletId;
  int? _selectedCurrencyId;

  // Search dropdown & grid state
  String _searchQuery = '';
  bool _showSearchDropdown = false;
  bool _showProductsGrid = false;
  int? _selectedCategoryId;

  // Settings (persisted in SharedPreferences, matching add_order_ph.html)
  bool _showArchivedProducts = true;
  bool _showInventoriedProducts = true;
  bool _showUnverifiedProducts = true;
  bool _showProductStatusBadges = true;
  bool _showDiscountField = true;
  bool _showCouponField = true;
  bool _showExpectedProfit = false;
  bool _confirmCartRemove = false;

  // Data
  List<ProductModel> _products = [];
  List<CategoryModel> _categories = [];
  List<DriverModel> _drivers = [];
  List<WalletModel> _wallets = [];
  List<CurrencyModel> _currencies = [];
  final List<OrderItemModel> _cart = [];
  final List<String> _attachedImages = [];
  final ImagePicker _imagePicker = ImagePicker();
  bool _pickingImages = false;

  bool _loadingMeta = true;
  bool _submitting = false;
  String? _customerBadge;
  String? _couponMsg;
  double _couponDiscount = 0;

  String? _lastFingerprint;
  DateTime? _lastSubmitAt;

  @override
  void initState() {
    super.initState();
    _prefillIfEditing();
    _loadSettings();
    _loadInitialData();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _extraPhoneCtrl.dispose();
    _addressCtrl.dispose();
    _topSearchCtrl.dispose();
    _topSearchFocus.dispose();
    _deliveryFeeCtrl.dispose();
    _discountCtrl.dispose();
    _notesCtrl.dispose();
    _couponCtrl.dispose();
    _depositCtrl.dispose();
    _prepaidCashCtrl.dispose();
    _prepaidWalletCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _showArchivedProducts = prefs.getBool('ao_show_archived') ?? true;
        _showInventoriedProducts = prefs.getBool('ao_show_inventoried') ?? true;
        _showUnverifiedProducts = prefs.getBool('ao_show_unverified') ?? true;
        _showProductStatusBadges = prefs.getBool('ao_show_status_badges') ?? true;
        _showDiscountField = prefs.getBool('ao_show_discount') ?? true;
        _showCouponField = prefs.getBool('ao_show_coupon') ?? true;
        _showExpectedProfit = prefs.getBool('ao_show_expected_profit') ?? false;
        _confirmCartRemove = prefs.getBool('ao_confirm_remove') ?? false;
      });
    } catch (_) {}
  }

  Future<void> _saveSetting(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } catch (_) {}
  }

  void _prefillIfEditing() {
    final o = widget.editingOrder;
    if (o == null) return;
    _nameCtrl.text = o.customerName;
    if (o.customerPhones.isNotEmpty) {
      _phoneCtrl.text = o.customerPhones.first;
      if (o.customerPhones.length > 1) {
        _extraPhoneCtrl.text = o.customerPhones.skip(1).join(', ');
      }
    }
    _addressCtrl.text = o.customerAddress;
    _governorate = Fmt.yemeniGovernorates.contains(o.governorate) ? o.governorate : 'صنعاء';
    _deliveryType = const ['داخل صنعاء', 'محافظات', 'استلام من المحل'].contains(o.deliveryType)
        ? o.deliveryType
        : 'داخل صنعاء';
    _deliveryFeeCtrl.text = o.deliveryFee.toStringAsFixed(0);
    _feePaidWithOrder = o.deliveryFeePayment == 'مع الطلب';
    _paymentMethod = const [
      'عند الاستلام',
      'مدفوع مسبقاً (نقدي)',
      'مدفوع مسبقاً (محفظة)',
      'مدفوع مسبقاً (مختلط)',
    ].contains(o.paymentMethod)
        ? o.paymentMethod
        : 'عند الاستلام';
    _discountCtrl.text = o.discountAmount.toStringAsFixed(0);
    _notesCtrl.text = o.notes;
    _selectedDriverId = o.driverId;
    _cart.clear();
    _cart.addAll(o.items);
    _attachedImages.clear();
    _attachedImages.addAll(o.orderImages);
  }

  Future<void> _loadInitialData() async {
    setState(() => _loadingMeta = true);
    try {
      final results = await Future.wait([
        ApiClient.instance.get('/products?limit=3000&include_archived=1', pageName: 'add_order').catchError((_) => []),
        ApiClient.instance.get('/categories', pageName: 'add_order').catchError((_) => []),
        ApiClient.instance.get('/drivers', pageName: 'add_order').catchError((_) => []),
        ApiClient.instance.get('/wallets', pageName: 'add_order').catchError((_) => []),
        ApiClient.instance.get('/currencies', pageName: 'add_order').catchError((_) => []),
      ]);
      if (!mounted) return;
      setState(() {
        final pRaw = results[0];
        if (pRaw is Map && pRaw['products'] is List) {
          _products = (pRaw['products'] as List)
              .whereType<Map<String, dynamic>>()
              .map(ProductModel.fromJson)
              .toList();
        } else if (pRaw is List) {
          _products = pRaw.whereType<Map<String, dynamic>>().map(ProductModel.fromJson).toList();
        }

        final cRaw = results[1];
        if (cRaw is List) {
          _categories = cRaw.whereType<Map<String, dynamic>>().map(CategoryModel.fromJson).toList();
        } else if (cRaw is Map && cRaw['categories'] is List) {
          _categories = (cRaw['categories'] as List)
              .whereType<Map<String, dynamic>>()
              .map(CategoryModel.fromJson)
              .toList();
        }

        final dRaw = results[2];
        if (dRaw is List) {
          _drivers = dRaw.whereType<Map<String, dynamic>>().map(DriverModel.fromJson).toList();
        } else if (dRaw is Map && dRaw['drivers'] is List) {
          _drivers = (dRaw['drivers'] as List)
              .whereType<Map<String, dynamic>>()
              .map(DriverModel.fromJson)
              .toList();
        }

        final wRaw = results[3];
        if (wRaw is List) {
          _wallets = wRaw.whereType<Map<String, dynamic>>().map(WalletModel.fromJson).toList();
        } else if (wRaw is Map && wRaw['wallets'] is List) {
          _wallets = (wRaw['wallets'] as List)
              .whereType<Map<String, dynamic>>()
              .map(WalletModel.fromJson)
              .toList();
        }

        final curRaw = results[4];
        if (curRaw is List) {
          _currencies = curRaw.whereType<Map<String, dynamic>>().map(CurrencyModel.fromJson).toList();
        } else if (curRaw is Map && curRaw['currencies'] is List) {
          _currencies = (curRaw['currencies'] as List)
              .whereType<Map<String, dynamic>>()
              .map(CurrencyModel.fromJson)
              .toList();
        }
        if (_currencies.isNotEmpty && _selectedCurrencyId == null) {
          final def = _currencies.where((c) => c.isBase).isNotEmpty
              ? _currencies.where((c) => c.isBase).first
              : _currencies.first;
          _selectedCurrencyId = def.id;
        }
        _loadingMeta = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMeta = false);
    }
  }

  // ===== Computed values =====
  bool get _hasCustomer =>
      _phoneCtrl.text.trim().isNotEmpty ||
      _nameCtrl.text.trim().isNotEmpty ||
      _addressCtrl.text.trim().isNotEmpty;

  CurrencyModel? get _activeCurrency {
    if (_currencies.isEmpty || _selectedCurrencyId == null) return null;
    final matches = _currencies.where((c) => c.id == _selectedCurrencyId);
    return matches.isNotEmpty ? matches.first : _currencies.first;
  }

  String get _currencySymbol => _activeCurrency?.symbol.isNotEmpty == true ? _activeCurrency!.symbol : 'ريال';

  double get _currencyRate {
    final r = _activeCurrency?.exchangeRate ?? 1.0;
    return r > 0 ? r : 1.0;
  }

  double get _itemsGrossSubtotal => _cart.fold(0, (s, i) => s + i.grossTotal);
  double get _itemsDiscountTotal => _cart.fold(0, (s, i) => s + i.discount);
  double get _itemsSubtotal => _cart.fold(0, (s, i) => s + i.lineTotal);
  double get _deliveryFee => double.tryParse(_deliveryFeeCtrl.text.trim()) ?? 0;
  double get _rawDiscount => double.tryParse(_discountCtrl.text.trim()) ?? 0;

  double get _discountAmount {
    final d = _discountType == 'percentage' ? (_itemsSubtotal * (_rawDiscount / 100)) : _rawDiscount;
    return (d + _couponDiscount).clamp(0, _itemsSubtotal);
  }

  double get _grandTotal {
    final base = _itemsSubtotal - _discountAmount + (_feePaidWithOrder ? _deliveryFee : 0);
    return max(0, base);
  }

  double get _expectedCost {
    double totalCost = 0;
    for (final item in _cart) {
      final matches = _products.where((p) => p.id == item.productId);
      if (matches.isNotEmpty) {
        totalCost += matches.first.cost * item.quantity;
      }
    }
    return totalCost;
  }

  double get _expectedProfit => (_itemsSubtotal - _discountAmount) - _expectedCost;

  double get _totalCartQty => _cart.fold(0, (s, i) => s + i.quantity);

  // ===== Product filtering matching add_order_ph.html =====
  bool _shouldShowProduct(ProductModel p) {
    if (p.isArchived && !_showArchivedProducts) return false;
    if (p.isInventoried && !_showInventoriedProducts) return false;
    if (!p.isVerified && !_showUnverifiedProducts) return false;
    return true;
  }

  List<ProductModel> get _searchResults {
    final q = _searchQuery.trim().toLowerCase();
    final filtered = _products.where((p) {
      if (!_shouldShowProduct(p)) return false;
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.sku.toLowerCase().contains(q) ||
          p.barcode.toLowerCase().contains(q) ||
          p.categoryName.toLowerCase().contains(q);
    }).toList();
    return filtered.take(30).toList();
  }

  List<ProductModel> get _gridProducts {
    final q = _searchQuery.trim().toLowerCase();
    return _products.where((p) {
      if (!_shouldShowProduct(p)) return false;
      if (_selectedCategoryId != null && p.categoryId != _selectedCategoryId) return false;
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.sku.toLowerCase().contains(q) ||
          p.barcode.toLowerCase().contains(q);
    }).take(60).toList();
  }

  // ===== Barcode scan from top search bar =====
  Future<void> _scanTopBarcode() async {
    final code = await scanBarcodeDialog(context);
    if (code == null || !mounted) return;
    final clean = code.trim().toLowerCase();
    final exact = _products.where((p) => p.barcode.toLowerCase() == clean || p.sku.toLowerCase() == clean).toList();
    if (exact.isNotEmpty) {
      await _addProductToCart(exact.first);
      return;
    }
    setState(() {
      _topSearchCtrl.text = code;
      _searchQuery = code;
      _showSearchDropdown = true;
    });
  }

  // ===== Customer Popup Modal (matching customer-modal in add_order_ph.html) =====
  Future<void> _openCustomerModal() async {
    final phoneCtrl = TextEditingController(text: _phoneCtrl.text);
    final nameCtrl = TextEditingController(text: _nameCtrl.text);
    final extraCtrl = TextEditingController(text: _extraPhoneCtrl.text);
    final addressCtrl = TextEditingController(text: _addressCtrl.text);
    final feeCtrl = TextEditingController(text: _deliveryFeeCtrl.text);
    String gov = _governorate;
    String delType = _deliveryType;
    bool feeWithOrder = _feePaidWithOrder;
    bool lookingUp = false;
    String? foundMsg = _customerBadge;

    Future<void> lookupPhone(StateSetter setModal) async {
      final phone = Fmt.cleanPhone(phoneCtrl.text);
      if (phone.length < 7) {
        showAppSnack(context, 'أدخل رقم هاتف صحيح للبحث', isError: true);
        return;
      }
      setModal(() => lookingUp = true);
      try {
        final res = await ApiClient.instance
            .get('/online-customers/by-phone?phone=$phone', pageName: 'add_order');
        final cust = (res is Map && res['customer'] is Map)
            ? res['customer'] as Map<String, dynamic>
            : (res is Map<String, dynamic> ? res : null);
        if (cust != null && (cust['name'] != null || cust['customer_name'] != null)) {
          final c = CustomerModel.fromJson(cust);
          setModal(() {
            if (c.name.isNotEmpty) nameCtrl.text = c.name;
            if (c.address.isNotEmpty) addressCtrl.text = c.address;
            if (c.governorate.isNotEmpty && Fmt.yemeniGovernorates.contains(c.governorate)) {
              gov = c.governorate;
            }
            if (c.deliveryType.isNotEmpty &&
                const ['داخل صنعاء', 'محافظات', 'استلام من المحل'].contains(c.deliveryType)) {
              delType = c.deliveryType;
            }
            foundMsg = 'عميل مسجّل (النقاط: ${c.loyaltyPoints})';
          });
        } else {
          setModal(() => foundMsg = 'عميل جديد — سيتم حفظه تلقائياً');
        }
      } catch (_) {
        setModal(() => foundMsg = null);
      } finally {
        setModal(() => lookingUp = false);
      }
    }

    Future<void> smartPaste(StateSetter setModal) async {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim() ?? '';
      if (text.isEmpty) {
        if (mounted) showAppSnack(context, 'الحافظة فارغة', isError: true);
        return;
      }
      final phoneRegex = RegExp(r'(?:00967|\+?967)?(7\d{8})');
      final matches = phoneRegex.allMatches(text.replaceAll(RegExp(r'[\s\-]'), '')).toList();
      if (matches.isNotEmpty) {
        phoneCtrl.text = matches.first.group(1) ?? '';
        if (matches.length > 1) {
          extraCtrl.text = matches.skip(1).map((m) => m.group(1) ?? '').join(', ');
        }
      }
      final lines = text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      if (lines.isNotEmpty && !RegExp(r'^\d+$').hasMatch(lines.first)) {
        nameCtrl.text = lines.first.replaceAll(RegExp(r'^(الاسم|اسم العميل)\s*[:：\-]?\s*'), '');
      }
      if (lines.length >= 2) {
        addressCtrl.text = lines.skip(1).join(' - ');
      }
      setModal(() {});
      if (phoneCtrl.text.length >= 9) {
        await lookupPhone(setModal);
      }
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(18, 14, 18, MediaQuery.of(ctx).viewInsets.bottom + 18),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: AppColors.lightBorder,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                Row(
                  children: [
                    const Icon(Icons.account_circle_rounded, color: AppColors.primary, size: 24),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('بيانات العميل والتوصيل',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    ),
                    TextButton.icon(
                      onPressed: () => smartPaste(setModal),
                      icon: const Icon(Icons.content_paste_go_rounded, size: 17),
                      label: const Text('لصق ذكي'),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                if (foundMsg != null) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.success.withAlpha(22),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.success.withAlpha(70)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_rounded, size: 17, color: AppColors.success),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(foundMsg!,
                              style: const TextStyle(
                                  color: AppColors.success, fontWeight: FontWeight.w700, fontSize: 12.5)),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        textDirection: TextDirection.ltr,
                        maxLength: 12,
                        decoration: const InputDecoration(
                          labelText: 'رقم الهاتف *',
                          hintText: '77xxxxxxx',
                          counterText: '',
                          prefixIcon: Icon(Icons.phone_rounded, size: 19),
                        ),
                        onSubmitted: (_) => lookupPhone(setModal),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 48,
                      child: FilledButton.icon(
                        onPressed: lookingUp ? null : () => lookupPhone(setModal),
                        icon: lookingUp
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.search_rounded, size: 18),
                        label: const Text('بحث'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم العميل (اختياري)',
                    prefixIcon: Icon(Icons.person_outline_rounded, size: 19),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        value: Fmt.yemeniGovernorates.contains(gov) ? gov : 'صنعاء',
                        decoration: const InputDecoration(labelText: 'المحافظة'),
                        items: Fmt.yemeniGovernorates
                            .map((g) => DropdownMenuItem(value: g, child: Text(g, overflow: TextOverflow.ellipsis)))
                            .toList(),
                        onChanged: (v) => setModal(() {
                          gov = v ?? 'صنعاء';
                          delType = gov == 'صنعاء' ? 'داخل صنعاء' : 'محافظات';
                        }),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        value: const ['داخل صنعاء', 'محافظات', 'استلام من المحل'].contains(delType)
                            ? delType
                            : 'داخل صنعاء',
                        decoration: const InputDecoration(labelText: 'نوع التوصيل'),
                        items: const [
                          DropdownMenuItem(value: 'داخل صنعاء', child: Text('داخل صنعاء')),
                          DropdownMenuItem(value: 'محافظات', child: Text('محافظات أخرى')),
                          DropdownMenuItem(value: 'استلام من المحل', child: Text('استلام من المحل')),
                        ],
                        onChanged: (v) => setModal(() => delType = v ?? 'داخل صنعاء'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: addressCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'العنوان التفصيلي *',
                    prefixIcon: Icon(Icons.location_on_outlined, size: 19),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: extraCtrl,
                        keyboardType: TextInputType.phone,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'أرقام إضافية (اختياري)',
                          prefixIcon: Icon(Icons.add_call, size: 18),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: feeCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'رسوم التوصيل',
                          prefixIcon: Icon(Icons.local_shipping_outlined, size: 18),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('إضافة رسوم التوصيل مع الطلب (يدفعها العميل مسبقاً)',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                  value: feeWithOrder,
                  onChanged: (v) => setModal(() => feeWithOrder = v),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          setState(() {
                            _phoneCtrl.text = phoneCtrl.text.trim();
                            _nameCtrl.text = nameCtrl.text.trim();
                            _extraPhoneCtrl.text = extraCtrl.text.trim();
                            _addressCtrl.text = addressCtrl.text.trim();
                            _deliveryFeeCtrl.text = feeCtrl.text.trim().isEmpty ? '0' : feeCtrl.text.trim();
                            _governorate = gov;
                            _deliveryType = delType;
                            _feePaidWithOrder = feeWithOrder;
                            _customerBadge = foundMsg;
                          });
                          Navigator.pop(ctx);
                        },
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('تأكيد بيانات العميل'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _clearCustomer() {
    setState(() {
      _nameCtrl.clear();
      _phoneCtrl.clear();
      _extraPhoneCtrl.clear();
      _addressCtrl.clear();
      _deliveryFeeCtrl.text = '0';
      _governorate = 'صنعاء';
      _deliveryType = 'داخل صنعاء';
      _feePaidWithOrder = false;
      _customerBadge = null;
    });
  }

  // ===== Settings Modal (matching settings-modal in add_order_ph.html) =====
  Future<void> _openSettingsModal() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: AppColors.lightBorder,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                Row(
                  children: [
                    const Icon(Icons.settings_rounded, color: AppColors.primary),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('إعدادات شاشة إنشاء الطلب',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    ),
                    IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded)),
                  ],
                ),
                const SizedBox(height: 8),
                const Text('فلاتر وحالات المنتجات في البحث',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AppColors.primary)),
                const SizedBox(height: 4),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('إظهار شارات حالة المنتج (مجرود / موثق / مؤرشف)'),
                  subtitle: const Text('تظهر مباشرة في القائمة المنسدلة للبحث وشبكة المنتجات'),
                  value: _showProductStatusBadges,
                  onChanged: (v) {
                    setModal(() => _showProductStatusBadges = v);
                    setState(() => _showProductStatusBadges = v);
                    _saveSetting('ao_show_status_badges', v);
                  },
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('📦 إظهار المنتجات المؤرشفة في البحث'),
                  value: _showArchivedProducts,
                  onChanged: (v) {
                    setModal(() => _showArchivedProducts = v);
                    setState(() => _showArchivedProducts = v);
                    _saveSetting('ao_show_archived', v);
                  },
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('📋 إظهار المنتجات المجرودة في البحث'),
                  value: _showInventoriedProducts,
                  onChanged: (v) {
                    setModal(() => _showInventoriedProducts = v);
                    setState(() => _showInventoriedProducts = v);
                    _saveSetting('ao_show_inventoried', v);
                  },
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('🔒 إظهار المنتجات غير الموثقة في البحث'),
                  value: _showUnverifiedProducts,
                  onChanged: (v) {
                    setModal(() => _showUnverifiedProducts = v);
                    setState(() => _showUnverifiedProducts = v);
                    _saveSetting('ao_show_unverified', v);
                  },
                ),
                const Divider(height: 20),
                const Text('خيارات السلة والخصم',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AppColors.primary)),
                const SizedBox(height: 4),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('إظهار حقل خصم الفاتورة'),
                  value: _showDiscountField,
                  onChanged: (v) {
                    setModal(() => _showDiscountField = v);
                    setState(() => _showDiscountField = v);
                    _saveSetting('ao_show_discount', v);
                  },
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('إظهار حقل كوبون الخصم'),
                  value: _showCouponField,
                  onChanged: (v) {
                    setModal(() => _showCouponField = v);
                    setState(() => _showCouponField = v);
                    _saveSetting('ao_show_coupon', v);
                  },
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('📈 إظهار الربح المتوقع داخل السلة'),
                  value: _showExpectedProfit,
                  onChanged: (v) {
                    setModal(() => _showExpectedProfit = v);
                    setState(() => _showExpectedProfit = v);
                    _saveSetting('ao_show_expected_profit', v);
                  },
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('تأكيد الحذف عند إزالة صنف من السلة'),
                  value: _confirmCartRemove,
                  onChanged: (v) {
                    setModal(() => _confirmCartRemove = v);
                    setState(() => _confirmCartRemove = v);
                    _saveSetting('ao_confirm_remove', v);
                  },
                ),
                const Divider(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          showServerSettingsSheet(context);
                        },
                        icon: const Icon(Icons.dns_rounded, size: 18),
                        label: const Text('إعدادات الخادم'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _loadInitialData();
                        },
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('تحديث البيانات'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ===== Product Status Badges Widget =====
  Widget _buildProductStatusBadges(ProductModel p) {
    if (!_showProductStatusBadges) return const SizedBox.shrink();
    return Wrap(
      spacing: 4,
      runSpacing: 3,
      children: [
        if (p.isBundle)
          _miniBadge('عرض', const Color(0xFF6D28D9), const Color(0xFFEDE9FE)),
        _miniBadge(
          p.isInventoried ? 'مجرود' : 'غير مجرود',
          p.isInventoried ? const Color(0xFF075985) : const Color(0xFF64748B),
          p.isInventoried ? const Color(0xFFE0F2FE) : const Color(0xFFF1F5F9),
        ),
        _miniBadge(
          p.isVerified ? 'موثق' : 'غير موثق',
          p.isVerified ? const Color(0xFF065F46) : const Color(0xFF9A3412),
          p.isVerified ? const Color(0xFFD1FAE5) : const Color(0xFFFFEDD5),
        ),
        _miniBadge(
          p.isArchived ? 'مؤرشف' : 'غير مؤرشف',
          p.isArchived ? const Color(0xFF92400E) : const Color(0xFF0F766E),
          p.isArchived ? const Color(0xFFFEF3C7) : const Color(0xFFCCFBF1),
        ),
      ],
    );
  }

  Widget _miniBadge(String label, Color fg, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: fg.withAlpha(70), width: 0.8),
      ),
      child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: fg)),
    );
  }

  // ===== Coupon Validation =====
  Future<void> _validateCoupon() async {
    final code = _couponCtrl.text.trim();
    if (code.isEmpty) return;
    try {
      final res = await ApiClient.instance.post('/coupons/validate', {
        'code': code,
        'order_total': _itemsSubtotal,
        'phone': Fmt.cleanPhone(_phoneCtrl.text),
      });
      if (!mounted) return;
      if (res is Map && (res['valid'] == true || res['discount'] != null)) {
        final disc = asDouble(res['discount'] ?? res['discount_amount']);
        setState(() {
          _couponDiscount = disc;
          _couponMsg = 'تم تطبيق الكوبون (خصم ${Fmt.money(disc, currency: _currencySymbol)})';
        });
      } else {
        setState(() {
          _couponDiscount = 0;
          _couponMsg = res is Map ? asStr(res['error'] ?? res['message'], 'كوبون غير صالح') : 'كوبون غير صالح';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _couponDiscount = 0;
          _couponMsg = e.toString();
        });
      }
    }
  }

  // ===== Add Product to Cart =====
  Future<void> _addProductToCart(ProductModel p, {bool openEditorAfter = false}) async {
    ProductVariantModel? chosenVariant;
    if (p.hasVariants) {
      try {
        final vRaw = await ApiClient.instance.get('/products/${p.id}/variants', pageName: 'add_order');
        final variants = (vRaw is List)
            ? vRaw.whereType<Map<String, dynamic>>().map(ProductVariantModel.fromJson).toList()
            : (vRaw is Map && vRaw['variants'] is List)
                ? (vRaw['variants'] as List)
                    .whereType<Map<String, dynamic>>()
                    .map(ProductVariantModel.fromJson)
                    .toList()
                : <ProductVariantModel>[];
        if (variants.isNotEmpty && mounted) {
          chosenVariant = await showModalBottomSheet<ProductVariantModel>(
            context: context,
            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
            builder: (ctx) => Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('اختر خيار المنتج: ${p.name}',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 10),
                  ...variants.map((v) => ListTile(
                        title: Text(v.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text('المخزون: ${Fmt.number(v.stock)}'),
                        trailing: Text(
                          Fmt.money(v.price > 0 ? v.price : p.price, currency: _currencySymbol),
                          style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary),
                        ),
                        onTap: () => Navigator.pop(ctx, v),
                      )),
                ],
              ),
            ),
          );
          if (chosenVariant == null) return;
        }
      } catch (_) {}
    }

    int targetIdx = -1;
    setState(() {
      final idx = _cart.indexWhere((i) => i.productId == p.id && i.variantId == chosenVariant?.id);
      if (idx >= 0) {
        _cart[idx] = _cart[idx].copyWith(quantity: _cart[idx].quantity + 1);
        targetIdx = idx;
      } else {
        _cart.add(OrderItemModel(
          productId: p.id,
          productName: chosenVariant != null ? '${p.name} (${chosenVariant.label})' : p.name,
          quantity: 1,
          unitPrice: chosenVariant != null && chosenVariant.price > 0 ? chosenVariant.price : p.price,
          variantId: chosenVariant?.id,
          variantLabel: chosenVariant?.label ?? '',
        ));
        targetIdx = _cart.length - 1;
      }
      _topSearchCtrl.clear();
      _searchQuery = '';
      _showSearchDropdown = false;
    });
    _topSearchFocus.unfocus();

    if (openEditorAfter && targetIdx >= 0 && mounted) {
      await _openCartItemEditor(targetIdx);
    } else if (mounted) {
      showAppSnack(context, 'تمت إضافة "${p.name}" للسلة', isSuccess: true);
    }
  }

  Future<void> _removeCartItem(int index) async {
    if (index < 0 || index >= _cart.length) return;
    if (_confirmCartRemove) {
      final ok = await showConfirmDialog(
        context,
        title: 'حذف المنتج',
        message: 'سيتم حذف "${_cart[index].productName}" من السلة. هل أنت متأكد؟',
        confirmLabel: 'حذف',
        isDanger: true,
      );
      if (!ok) return;
    }
    setState(() => _cart.removeAt(index));
  }

  // ===== Camera & Gallery Order Images (order_images) =====
  Future<void> _pickImageFromCamera() async {
    if (_pickingImages) return;
    setState(() => _pickingImages = true);
    try {
      final XFile? file = await _imagePicker.pickImage(
        source: ImageSource.camera,
        maxWidth: 900,
        maxHeight: 900,
        imageQuality: 75,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final dataUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      if (mounted) {
        setState(() => _attachedImages.add(dataUrl));
        showAppSnack(context, 'تم إرفاق الصورة من الكاميرا', isSuccess: true);
      }
    } catch (e) {
      if (mounted) showAppSnack(context, 'تعذر فتح الكاميرا: $e', isError: true);
    } finally {
      if (mounted) setState(() => _pickingImages = false);
    }
  }

  Future<void> _pickImagesFromGallery() async {
    if (_pickingImages) return;
    setState(() => _pickingImages = true);
    try {
      final List<XFile> files = await _imagePicker.pickMultiImage(
        maxWidth: 900,
        maxHeight: 900,
        imageQuality: 75,
      );
      if (files.isEmpty) return;
      final added = <String>[];
      for (final file in files) {
        final bytes = await file.readAsBytes();
        added.add('data:image/jpeg;base64,${base64Encode(bytes)}');
      }
      if (mounted && added.isNotEmpty) {
        setState(() => _attachedImages.addAll(added));
        showAppSnack(context, 'تم إرفاق ${added.length} صورة من المعرض', isSuccess: true);
      }
    } catch (e) {
      if (mounted) showAppSnack(context, 'تعذر فتح المعرض: $e', isError: true);
    } finally {
      if (mounted) setState(() => _pickingImages = false);
    }
  }

  Widget _buildImageThumbnail(String src) {
    if (src.startsWith('data:image')) {
      try {
        final base64Part = src.split(',').last;
        final bytes = base64Decode(base64Part);
        return Image.memory(bytes, width: 74, height: 74, fit: BoxFit.cover);
      } catch (_) {}
    }
    if (src.startsWith('http://') || src.startsWith('https://')) {
      return Image.network(src, width: 74, height: 74, fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_rounded));
    }
    return const Icon(Icons.image_rounded, size: 32);
  }

  void _openImageLightbox(String src) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(
                child: src.startsWith('data:image')
                    ? Image.memory(base64Decode(src.split(',').last), fit: BoxFit.contain)
                    : Image.network(src, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 8,
              left: 8,
              child: IconButton(
                style: IconButton.styleFrom(backgroundColor: Colors.black54),
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===== Edit Cart Item (Price, Qty, Item Discount, Item Note) =====
  Future<void> _openCartItemEditor(int index) async {
    final item = _cart[index];
    final priceCtrl = TextEditingController(text: item.unitPrice.toStringAsFixed(0));
    final qtyCtrl = TextEditingController(text: Fmt.number(item.quantity));
    final discCtrl = TextEditingController(text: item.discount > 0 ? item.discount.toStringAsFixed(0) : '0');
    final noteCtrl = TextEditingController(text: item.notes);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final p = double.tryParse(priceCtrl.text.trim()) ?? item.unitPrice;
          final q = double.tryParse(qtyCtrl.text.trim()) ?? item.quantity;
          final gross = p * q;
          final d = (double.tryParse(discCtrl.text.trim()) ?? 0).clamp(0.0, gross);
          final lineTotal = (gross - d).clamp(0.0, double.infinity);
          final netUnit = q > 0 ? (lineTotal / q) : p;
          return Padding(
            padding: EdgeInsets.fromLTRB(18, 16, 18, MediaQuery.of(ctx).viewInsets.bottom + 18),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.edit_note_rounded, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(item.productName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                      ),
                      IconButton(
                        tooltip: 'حذف المنتج من السلة',
                        onPressed: () {
                          Navigator.pop(ctx);
                          _removeCartItem(index);
                        },
                        icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: priceCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          textDirection: TextDirection.ltr,
                          onChanged: (_) => setModal(() {}),
                          decoration: const InputDecoration(labelText: 'السعر الأصلي'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: qtyCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          textDirection: TextDirection.ltr,
                          onChanged: (_) => setModal(() {}),
                          decoration: const InputDecoration(labelText: 'الكمية'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: discCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textDirection: TextDirection.ltr,
                    onChanged: (_) => setModal(() {}),
                    decoration: const InputDecoration(
                      labelText: 'خصم على الصنف (مبلغ)',
                      helperText: 'يظهر في السلة وفي فاتورة PDF (السعر السابق مشطوباً + بعد الخصم)',
                      prefixIcon: Icon(Icons.local_offer_outlined, size: 19),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظة على المنتج (تظهر في السلة والفاتورة)',
                      hintText: 'مثال: اللون أزرق، بدون كرتون، تغليف هدية...',
                      prefixIcon: Icon(Icons.sticky_note_2_outlined, size: 19),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withAlpha(14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.primary.withAlpha(55)),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('سعر الوحدة بعد الخصم:', style: TextStyle(fontSize: 12.5)),
                            Row(
                              children: [
                                if (d > 0) ...[
                                  Text(
                                    Fmt.money(p, currency: _currencySymbol),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.lightMuted,
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                Text(
                                  Fmt.money(netUnit, currency: _currencySymbol),
                                  style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('إجمالي الصنف:', style: TextStyle(fontWeight: FontWeight.w700)),
                            Text(
                              Fmt.money(lineTotal, currency: _currencySymbol),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w900, fontSize: 15, color: AppColors.primary),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: () {
                      final newP = double.tryParse(priceCtrl.text.trim()) ?? item.unitPrice;
                      final newQ = double.tryParse(qtyCtrl.text.trim()) ?? item.quantity;
                      final newD = (double.tryParse(discCtrl.text.trim()) ?? 0).clamp(0.0, newP * newQ);
                      setState(() {
                        if (newQ <= 0) {
                          _cart.removeAt(index);
                        } else {
                          _cart[index] = item.copyWith(
                            unitPrice: newP,
                            quantity: newQ,
                            discount: newD,
                            notes: noteCtrl.text.trim(),
                          );
                        }
                      });
                      Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('حفظ تعديل الصنف'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ===== Submit Order =====
  Future<void> _submitOrder() async {
    if (_submitting) return;
    if (_cart.isEmpty) {
      showAppSnack(context, 'أضف منتجاً واحداً على الأقل إلى السلة', isError: true);
      return;
    }

    final mainPhone = Fmt.cleanPhone(_phoneCtrl.text);
    final extraPhones = _extraPhoneCtrl.text
        .split(RegExp(r'[,،\s]+'))
        .map(Fmt.cleanPhone)
        .where((p) => p.isNotEmpty)
        .toList();
    final uniquePhones = <String>{if (mainPhone.isNotEmpty) mainPhone, ...extraPhones}.toList();

    final finalPm = _paymentMethod == 'مدفوع مسبقاً (مختلط)' ? 'مختلط' : _paymentMethod;
    final payload = <String, dynamic>{
      'customer_name': _nameCtrl.text.trim().isNotEmpty ? _nameCtrl.text.trim() : 'عميل عام',
      'customer_phones': uniquePhones,
      'customer_address': _addressCtrl.text.trim(),
      'governorate': _governorate,
      'delivery_type': _deliveryType,
      'delivery_fee': _deliveryFee,
      'delivery_fee_payment': _feePaidWithOrder ? 'مع الطلب' : 'عند الاستلام',
      'payment_method': finalPm,
      'prepaid_payment_method': _paymentMethod == 'مدفوع مسبقاً (نقدي)'
          ? 'نقدي'
          : (_paymentMethod == 'مدفوع مسبقاً (محفظة)' ? 'محفظة' : null),
      'prepaid_cash_amount': _paymentMethod == 'مدفوع مسبقاً (نقدي)'
          ? _grandTotal
          : (double.tryParse(_prepaidCashCtrl.text.trim()) ?? 0),
      'prepaid_wallet_amount': _paymentMethod == 'مدفوع مسبقاً (محفظة)'
          ? _grandTotal
          : (double.tryParse(_prepaidWalletCtrl.text.trim()) ?? 0),
      'prepaid_wallet_id': _selectedWalletId,
      'currency_id': _selectedCurrencyId,
      'cash_currency_id': _selectedCurrencyId,
      'wallet_currency_id': _selectedCurrencyId,
      'order_images': List<String>.from(_attachedImages),
      'items': _cart.map((e) => e.toPayload()).toList(),
      'notes': _notesCtrl.text.trim(),
      'driver_id': _selectedDriverId,
      'total_amount': _grandTotal,
      'discount': _discountType == 'percentage' ? _rawDiscount : _discountAmount,
      'discount_amount': _discountAmount,
      'discount_type': _discountType,
      if (_couponCtrl.text.trim().isNotEmpty) 'coupon_code': _couponCtrl.text.trim(),
    };

    final fp = '${payload['customer_name']}_${uniquePhones.join(',')}_${_grandTotal}_${_cart.length}';
    if (widget.editingOrder == null &&
        _lastFingerprint == fp &&
        _lastSubmitAt != null &&
        DateTime.now().difference(_lastSubmitAt!).inSeconds < 60) {
      final proceed = await showConfirmDialog(
        context,
        title: 'تنبيه: طلب مطابق',
        message: 'تم إرسال طلب مطابق خلال أقل من دقيقة. هل تريد الحفظ مرة أخرى؟',
        confirmLabel: 'متابعة الحفظ',
      );
      if (!proceed) return;
    }

    setState(() => _submitting = true);
    try {
      if (mainPhone.isNotEmpty) {
        ApiClient.instance.post('/online-customers/upsert', {
          'name': payload['customer_name'],
          'phone': mainPhone,
          'phones': uniquePhones,
          'address': payload['customer_address'],
          'governorate': _governorate,
          'delivery_type': _deliveryType,
        }).catchError((_) => null);
      }

      dynamic res;
      if (_isReservationMode) {
        payload['deposit_amount'] = double.tryParse(_depositCtrl.text.trim()) ?? 0;
        payload['customer_phone'] = mainPhone;
        res = await ApiClient.instance.post('/online-reservations', payload, pageName: 'add_order');
      } else if (widget.editingOrder != null) {
        res = await ApiClient.instance
            .put('/online-orders/${widget.editingOrder!.id}', payload, pageName: 'add_order');
      } else {
        payload['client_request_id'] = 'flt-${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(99999)}';
        res = await ApiClient.instance.post('/online-orders', payload, pageName: 'add_order');
      }

      _lastFingerprint = fp;
      _lastSubmitAt = DateTime.now();

      final createdId = (res is Map) ? asInt(res['order_id'] ?? res['id'] ?? res['reservation_id']) : 0;
      if (!mounted) return;

      final savedOrder = OrderModel(
        id: createdId > 0 ? createdId : (widget.editingOrder?.id ?? 0),
        customerName: payload['customer_name'].toString(),
        customerPhones: uniquePhones,
        customerAddress: payload['customer_address'].toString(),
        governorate: _governorate,
        deliveryType: _deliveryType,
        deliveryFee: _deliveryFee,
        deliveryFeePayment: payload['delivery_fee_payment'].toString(),
        paymentMethod: finalPm,
        totalAmount: _grandTotal,
        discountAmount: _discountAmount,
        status: 'جديد',
        notes: _notesCtrl.text.trim(),
        createdAt: DateTime.now().toIso8601String(),
        items: List<OrderItemModel>.from(_cart),
        orderImages: List<String>.from(_attachedImages),
        currencySymbol: _currencySymbol,
      );

      await _showSuccessSheet(savedOrder);
      _resetForm();
      widget.onSaved();
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _showSuccessSheet(OrderModel order) async {
    await showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: AppColors.success.withAlpha(28), shape: BoxShape.circle),
              child: const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 42),
            ),
            const SizedBox(height: 12),
            Text(
              _isReservationMode
                  ? 'تم حفظ الحجز بنجاح (#${order.id})'
                  : (widget.editingOrder != null ? 'تم تحديث الطلب بنجاح' : 'تم إنشاء الطلب بنجاح (#${order.id})'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              '${order.customerName} • الإجمالي: ${Fmt.money(order.totalAmount, currency: order.currencySymbol)}',
              style: const TextStyle(color: AppColors.lightMuted, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      try {
                        await PdfInvoiceService.printOrderInvoice(order);
                      } catch (e) {
                        if (mounted) showAppSnack(context, 'تعذر الطباعة: $e', isError: true);
                      }
                    },
                    icon: const Icon(Icons.print_rounded),
                    label: const Text('طباعة PDF'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      try {
                        await PdfInvoiceService.shareOrderInvoice(order);
                      } catch (e) {
                        if (mounted) showAppSnack(context, 'تعذر المشاركة: $e', isError: true);
                      }
                    },
                    icon: const Icon(Icons.share_rounded),
                    label: const Text('مشاركة PDF'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF16A34A)),
                onPressed: () {
                  Navigator.pop(ctx);
                  final msg =
                      'مرحباً ${order.customerName}، تم تسجيل طلبكم #${order.id} لدى ابن المختار للأدوات المنزلية بمبلغ ${Fmt.money(order.totalAmount, currency: order.currencySymbol)}. شكراً لتسوقكم معنا!';
                  Fmt.openWhatsApp(order.primaryPhone, message: msg);
                },
                icon: const Icon(Icons.chat_rounded),
                label: const Text('إرسال واتساب للعميل'),
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                widget.onOpenOrders();
              },
              child: const Text('عرض قائمة الطلبات'),
            ),
          ],
        ),
      ),
    );
  }

  void _resetForm() {
    setState(() {
      _nameCtrl.clear();
      _phoneCtrl.clear();
      _extraPhoneCtrl.clear();
      _addressCtrl.clear();
      _topSearchCtrl.clear();
      _searchQuery = '';
      _showSearchDropdown = false;
      _deliveryFeeCtrl.text = '0';
      _discountCtrl.text = '0';
      _notesCtrl.clear();
      _couponCtrl.clear();
      _depositCtrl.text = '0';
      _prepaidCashCtrl.text = '0';
      _prepaidWalletCtrl.text = '0';
      _cart.clear();
      _attachedImages.clear();
      _customerBadge = null;
      _couponMsg = null;
      _couponDiscount = 0;
      _selectedDriverId = null;
      _selectedWalletId = null;
      _paymentMethod = 'عند الاستلام';
      _feePaidWithOrder = false;
      _governorate = 'صنعاء';
      _deliveryType = 'داخل صنعاء';
    });
  }

  // ===== BUILD UI (1-to-1 with phone/add_order_ph.html) =====
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dropdownItems = _showSearchDropdown ? _searchResults : const <ProductModel>[];

    return Column(
      children: [
        // ===== TOP BAR + STICKY PRODUCT SEARCH BAR =====
        Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : Colors.white,
            border: Border(bottom: BorderSide(color: isDark ? AppColors.darkBorder : AppColors.lightBorder)),
          ),
          child: Column(
            children: [
              // Compact Mode & Tools Strip
              Row(
                children: [
                  Expanded(
                    child: SegmentedButton<bool>(
                      style: ButtonStyle(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      segments: const [
                        ButtonSegment(value: false, label: Text('طلب أونلاين', style: TextStyle(fontSize: 12))),
                        ButtonSegment(value: true, label: Text('حجز جديد', style: TextStyle(fontSize: 12))),
                      ],
                      selected: {_isReservationMode},
                      onSelectionChanged: (s) => setState(() => _isReservationMode = s.first),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.outlined(
                    tooltip: 'تحديث البيانات',
                    visualDensity: VisualDensity.compact,
                    onPressed: _loadInitialData,
                    icon: _loadingMeta
                        ? const SizedBox(
                            width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.refresh_rounded, size: 19),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filledTonal(
                    tooltip: 'إعدادات شاشة إنشاء الطلب',
                    visualDensity: VisualDensity.compact,
                    onPressed: _openSettingsModal,
                    icon: const Icon(Icons.settings_rounded, size: 19, color: AppColors.primary),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Top Search Row (exact match to #top-search-bar)
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _topSearchCtrl,
                      focusNode: _topSearchFocus,
                      onChanged: (v) => setState(() {
                        _searchQuery = v;
                        _showSearchDropdown = v.trim().isNotEmpty;
                      }),
                      onTap: () {
                        if (_products.isNotEmpty) {
                          setState(() => _showSearchDropdown = true);
                        }
                      },
                      decoration: InputDecoration(
                        hintText: 'بحث عن منتج أو باركود...',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        suffixIcon: (_searchQuery.isNotEmpty || _showSearchDropdown)
                            ? IconButton(
                                tooltip: 'إغلاق البحث',
                                onPressed: () {
                                  setState(() {
                                    _topSearchCtrl.clear();
                                    _searchQuery = '';
                                    _showSearchDropdown = false;
                                  });
                                  _topSearchFocus.unfocus();
                                },
                                icon: const Icon(Icons.close_rounded, size: 18),
                              )
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    height: 44,
                    width: 44,
                    child: FilledButton.tonal(
                      style: FilledButton.styleFrom(padding: EdgeInsets.zero),
                      onPressed: _scanTopBarcode,
                      child: const Icon(Icons.qr_code_scanner_rounded, size: 22),
                    ),
                  ),
                ],
              ),

              // Live Search Dropdown (exact match to #search-dropdown with status badges)
              if (_showSearchDropdown) ...[
                const SizedBox(height: 6),
                Container(
                  constraints: const BoxConstraints(maxHeight: 270),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.darkBg : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.primary.withAlpha(90)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(22),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: dropdownItems.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(
                            child: Text('لا توجد منتجات مطابقة (راجع فلاتر الإعدادات ⚙️)',
                                style: TextStyle(color: AppColors.lightMuted, fontSize: 12.5)),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          itemCount: dropdownItems.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (_, i) {
                            final p = dropdownItems[i];
                            final stockColor = p.stock <= 0
                                ? AppColors.danger
                                : (p.stock < 5 ? AppColors.warning : AppColors.success);
                            final rowTint = p.isArchived
                                ? const Color(0xFFF59E0B).withAlpha(20)
                                : (p.isInventoried ? const Color(0xFF0EA5E9).withAlpha(18) : Colors.transparent);
                            return InkWell(
                              onTap: () => _addProductToCart(p),
                              child: Container(
                                color: rowTint,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            p.name,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                          ),
                                          const SizedBox(height: 4),
                                          _buildProductStatusBadges(p),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          Fmt.money(p.price / _currencyRate, currency: _currencySymbol),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 12.5,
                                              color: AppColors.primary),
                                        ),
                                        const SizedBox(height: 2),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                          decoration: BoxDecoration(
                                            color: stockColor.withAlpha(24),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            p.stock <= 0 ? 'نفد' : 'مخزون: ${Fmt.number(p.stock)}',
                                            style: TextStyle(
                                                fontSize: 10.5, fontWeight: FontWeight.w800, color: stockColor),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      tooltip: 'إضافة مع تعديل السعر والخصم',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => _addProductToCart(p, openEditorAfter: true),
                                      icon: const Icon(Icons.add_circle_outline_rounded,
                                          size: 20, color: AppColors.primary),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ],
          ),
        ),

        // ===== MAIN SCROLL AREA =====
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 90),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.editingOrder != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withAlpha(26),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.warning.withAlpha(90)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.edit_note_rounded, color: AppColors.warning),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text('تعديل الطلب رقم #${widget.editingOrder!.id}',
                              style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.warning)),
                        ),
                      ],
                    ),
                  ),

                // ===== 1. COMPACT CUSTOMER ROW (opens popup modal) =====
                InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: _openCustomerModal,
                  child: AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    child: !_hasCustomer
                        ? Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withAlpha(20),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.person_add_alt_1_rounded, color: AppColors.primary),
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('تحديد عميل للطلب',
                                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                                    SizedBox(height: 2),
                                    Text('اضغط لاختيار عميل مسجل أو إدخال هاتف جديد',
                                        style: TextStyle(fontSize: 11.5, color: AppColors.lightMuted)),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withAlpha(22),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.add_rounded, size: 15, color: AppColors.primary),
                                    SizedBox(width: 2),
                                    Text('اختيار',
                                        style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.primary)),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: AppColors.success.withAlpha(24),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.how_to_reg_rounded, color: AppColors.success),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            _nameCtrl.text.trim().isNotEmpty ? _nameCtrl.text.trim() : 'عميل عام',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        StatusPill(label: _deliveryType, color: AppColors.cyan),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 2,
                                      children: [
                                        if (_phoneCtrl.text.trim().isNotEmpty)
                                          Text('📞 ${_phoneCtrl.text.trim()}',
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppColors.lightMuted)),
                                        if (_addressCtrl.text.trim().isNotEmpty)
                                          Text('📍 $_governorate - ${_addressCtrl.text.trim()}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 11.5, color: AppColors.lightMuted)),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'تعديل بيانات العميل',
                                visualDensity: VisualDensity.compact,
                                onPressed: _openCustomerModal,
                                icon: const Icon(Icons.edit_rounded, size: 19, color: AppColors.primary),
                              ),
                              IconButton(
                                tooltip: 'إزالة العميل',
                                visualDensity: VisualDensity.compact,
                                onPressed: _clearCustomer,
                                icon: const Icon(Icons.close_rounded, size: 19, color: AppColors.danger),
                              ),
                            ],
                          ),
                  ),
                ),

                const SizedBox(height: 10),

                // ===== 2. CART CARD (exact match to add_order_ph.html cart) =====
                AppCard(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Cart Header
                      Row(
                        children: [
                          const Icon(Icons.shopping_basket_rounded, color: AppColors.primary, size: 20),
                          const SizedBox(width: 6),
                          const Text('السلة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              Fmt.number(_totalCartQty),
                              style: const TextStyle(
                                  color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                            ),
                          ),
                          const Spacer(),
                          if (_cart.isNotEmpty)
                            Text('اضغط على الصنف للخصم/الملاحظة',
                                style: TextStyle(fontSize: 10.5, color: AppColors.lightMuted)),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Cart Items List
                      if (_cart.isEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          decoration: BoxDecoration(
                            color: isDark ? AppColors.darkBg : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                            ),
                          ),
                          child: Column(
                            children: [
                              const Icon(Icons.shopping_bag_outlined, size: 36, color: AppColors.lightMuted),
                              const SizedBox(height: 6),
                              const Text('السلة فارغة',
                                  style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.lightMuted)),
                              const SizedBox(height: 2),
                              const Text('ابحث عن منتج بالأعلى أو امسح الباركود لإضافته',
                                  style: TextStyle(fontSize: 11.5, color: AppColors.lightMuted)),
                            ],
                          ),
                        )
                      else
                        ..._cart.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final item = entry.value;
                          final unitDisplay = item.netUnitPrice / _currencyRate;
                          final prevUnitDisplay = item.unitPrice / _currencyRate;
                          final discDisplay = item.discount / _currencyRate;
                          final totalDisplay = item.lineTotal / _currencyRate;

                          return Dismissible(
                            key: ValueKey('cart_${item.productId}_${item.variantId}_$idx'),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              alignment: Alignment.centerLeft,
                              decoration: BoxDecoration(
                                color: AppColors.danger,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Text('حذف', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                                  SizedBox(width: 6),
                                  Icon(Icons.delete_outline_rounded, color: Colors.white),
                                ],
                              ),
                            ),
                            confirmDismiss: (_) async {
                              if (!_confirmCartRemove) return true;
                              return showConfirmDialog(
                                context,
                                title: 'حذف المنتج',
                                message: 'حذف "${item.productName}" من السلة؟',
                                confirmLabel: 'حذف',
                                isDanger: true,
                              );
                            },
                            onDismissed: (_) => setState(() => _cart.removeAt(idx)),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => _openCartItemEditor(idx),
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: isDark ? AppColors.darkBg : const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                      color: isDark ? AppColors.darkBorder : AppColors.lightBorder),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                item.productName,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontWeight: FontWeight.w800, fontSize: 13),
                                              ),
                                              const SizedBox(height: 2),
                                              Wrap(
                                                spacing: 6,
                                                crossAxisAlignment: WrapCrossAlignment.center,
                                                children: [
                                                  if (item.hasDiscount)
                                                    Text(
                                                      Fmt.money(prevUnitDisplay, currency: _currencySymbol),
                                                      style: const TextStyle(
                                                        fontSize: 11,
                                                        color: AppColors.lightMuted,
                                                        decoration: TextDecoration.lineThrough,
                                                      ),
                                                    ),
                                                  Text(
                                                    Fmt.money(unitDisplay, currency: _currencySymbol),
                                                    style: const TextStyle(
                                                        fontSize: 12,
                                                        fontWeight: FontWeight.w700,
                                                        color: AppColors.primary),
                                                  ),
                                                  if (item.hasDiscount)
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(
                                                          horizontal: 5, vertical: 1),
                                                      decoration: BoxDecoration(
                                                        color: AppColors.danger.withAlpha(24),
                                                        borderRadius: BorderRadius.circular(6),
                                                      ),
                                                      child: Text(
                                                        'خصم ${Fmt.money(discDisplay, currency: _currencySymbol)}',
                                                        style: const TextStyle(
                                                            fontSize: 10,
                                                            fontWeight: FontWeight.w800,
                                                            color: AppColors.danger),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                        // Inline Qty Stepper (- qty +)
                                        Container(
                                          decoration: BoxDecoration(
                                            color: isDark ? AppColors.darkSurface : Colors.white,
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border.all(
                                                color: isDark ? AppColors.darkBorder : AppColors.lightBorder),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              InkWell(
                                                onTap: () => setState(() {
                                                  if (item.quantity > 1) {
                                                    _cart[idx] = item.copyWith(quantity: item.quantity - 1);
                                                  } else {
                                                    _removeCartItem(idx);
                                                  }
                                                }),
                                                child: const Padding(
                                                  padding: EdgeInsets.all(6),
                                                  child: Icon(Icons.remove_rounded, size: 16),
                                                ),
                                              ),
                                              Padding(
                                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                                child: Text(Fmt.number(item.quantity),
                                                    style: const TextStyle(
                                                        fontWeight: FontWeight.w800, fontSize: 13)),
                                              ),
                                              InkWell(
                                                onTap: () => setState(() {
                                                  _cart[idx] = item.copyWith(quantity: item.quantity + 1);
                                                }),
                                                child: const Padding(
                                                  padding: EdgeInsets.all(6),
                                                  child: Icon(Icons.add_rounded, size: 16),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        // Line total + delete
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              Fmt.money(totalDisplay, currency: _currencySymbol),
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w900,
                                                  fontSize: 12.5,
                                                  color: AppColors.primary),
                                            ),
                                            InkWell(
                                              onTap: () => _removeCartItem(idx),
                                              child: const Padding(
                                                padding: EdgeInsets.only(top: 2),
                                                child: Icon(Icons.delete_outline_rounded,
                                                    size: 18, color: AppColors.danger),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                    if (item.notes.trim().isNotEmpty) ...[
                                      const SizedBox(height: 5),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: AppColors.warning.withAlpha(22),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text('📝 ${item.notes}',
                                            style: const TextStyle(
                                                fontSize: 11, fontWeight: FontWeight.w600)),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),

                      const Divider(height: 18),

                      // Currency Selector
                      if (_currencies.isNotEmpty) ...[
                        Row(
                          children: [
                            const Text('💱 العملة:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: DropdownButtonFormField<int>(
                                isExpanded: true,
                                value: _currencies.any((c) => c.id == _selectedCurrencyId)
                                    ? _selectedCurrencyId
                                    : _currencies.first.id,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                ),
                                items: _currencies
                                    .map((c) => DropdownMenuItem<int>(
                                          value: c.id,
                                          child: Text('${c.name} (${c.symbol})',
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 12.5)),
                                        ))
                                    .toList(),
                                onChanged: (v) => setState(() => _selectedCurrencyId = v),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text('سعر: ${_currencyRate.toStringAsFixed(2)}',
                                style: const TextStyle(fontSize: 11, color: AppColors.lightMuted)),
                          ],
                        ),
                        const SizedBox(height: 10),
                      ],

                      // Invoice Discount Row (toggled from Settings)
                      if (_showDiscountField) ...[
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: _discountCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                textDirection: TextDirection.ltr,
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  labelText: 'خصم الفاتورة',
                                  isDense: true,
                                  prefixIcon: Icon(Icons.discount_outlined, size: 18),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                isExpanded: true,
                                value: _discountType,
                                decoration: const InputDecoration(labelText: 'النوع', isDense: true),
                                items: const [
                                  DropdownMenuItem(value: 'fixed', child: Text('مبلغ')),
                                  DropdownMenuItem(value: 'percentage', child: Text('نسبة %')),
                                ],
                                onChanged: (v) => setState(() => _discountType = v ?? 'fixed'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                      ],

                      // Coupon Row (toggled from Settings)
                      if (_showCouponField) ...[
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _couponCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'كود كوبون الخصم',
                                  isDense: true,
                                  prefixIcon: Icon(Icons.confirmation_number_outlined, size: 18),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              height: 44,
                              child: OutlinedButton(
                                onPressed: _validateCoupon,
                                child: const Text('تطبيق'),
                              ),
                            ),
                          ],
                        ),
                        if (_couponMsg != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            _couponMsg!,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _couponDiscount > 0 ? AppColors.success : AppColors.danger,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                      ],

                      // Totals Breakdown
                      if (_itemsDiscountTotal > 0 || _discountAmount > 0 || _deliveryFee > 0) ...[
                        _summaryLine('المجموع قبل الخصم',
                            Fmt.money(_itemsGrossSubtotal / _currencyRate, currency: _currencySymbol)),
                        if (_itemsDiscountTotal > 0)
                          _summaryLine(
                            'إجمالي خصم المنتجات',
                            '- ${Fmt.money(_itemsDiscountTotal / _currencyRate, currency: _currencySymbol)}',
                            valueColor: AppColors.danger,
                          ),
                        if (_discountAmount > 0)
                          _summaryLine(
                            'خصم الفاتورة',
                            '- ${Fmt.money(_discountAmount / _currencyRate, currency: _currencySymbol)}',
                            valueColor: AppColors.danger,
                          ),
                        if (_deliveryFee > 0)
                          _summaryLine(
                            _feePaidWithOrder ? 'رسوم التوصيل (مع الطلب)' : 'رسوم التوصيل (عند الاستلام)',
                            Fmt.money(_deliveryFee / _currencyRate, currency: _currencySymbol),
                          ),
                        const SizedBox(height: 4),
                      ],

                      // Grand Total Highlight
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withAlpha(18),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.primary.withAlpha(80)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('💳 المستحق',
                                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                            Text(
                              Fmt.money(_grandTotal / _currencyRate, currency: _currencySymbol),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w900, fontSize: 17, color: AppColors.primary),
                            ),
                          ],
                        ),
                      ),

                      // Expected Profit (toggled from Settings)
                      if (_showExpectedProfit && _cart.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: AppColors.success.withAlpha(20),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.success.withAlpha(70)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('📈 الربح المتوقع',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w800, fontSize: 12.5, color: Color(0xFF047857))),
                              Text(
                                Fmt.money(_expectedProfit / _currencyRate, currency: _currencySymbol),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w900, fontSize: 13, color: Color(0xFF047857)),
                              ),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 10),

                      // Payment Method
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        value: const [
                          'عند الاستلام',
                          'مدفوع مسبقاً (نقدي)',
                          'مدفوع مسبقاً (محفظة)',
                          'مدفوع مسبقاً (مختلط)',
                        ].contains(_paymentMethod)
                            ? _paymentMethod
                            : 'عند الاستلام',
                        decoration: const InputDecoration(
                          labelText: 'طريقة الدفع',
                          isDense: true,
                          prefixIcon: Icon(Icons.payments_outlined, size: 19),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'عند الاستلام', child: Text('💰 عند الاستلام')),
                          DropdownMenuItem(value: 'مدفوع مسبقاً (نقدي)', child: Text('💵 مدفوع مسبقاً (نقدي)')),
                          DropdownMenuItem(
                              value: 'مدفوع مسبقاً (محفظة)', child: Text('💳 مدفوع مسبقاً (محفظة)')),
                          DropdownMenuItem(
                              value: 'مدفوع مسبقاً (مختلط)',
                              child: Text('🔄 مختلط (محفظة مسبق + باقي عند الاستلام)')),
                        ],
                        onChanged: (v) => setState(() => _paymentMethod = v ?? 'عند الاستلام'),
                      ),

                      if (_paymentMethod == 'مدفوع مسبقاً (محفظة)' ||
                          _paymentMethod == 'مدفوع مسبقاً (مختلط)') ...[
                        const SizedBox(height: 8),
                        DropdownButtonFormField<int?>(
                          isExpanded: true,
                          value: _wallets.any((w) => w.id == _selectedWalletId) ? _selectedWalletId : null,
                          decoration: const InputDecoration(labelText: 'اختر المحفظة', isDense: true),
                          items: [
                            const DropdownMenuItem<int?>(value: null, child: Text('بدون تحديد محفظة')),
                            ..._wallets.map((w) => DropdownMenuItem<int?>(
                                  value: w.id,
                                  child: Text('${w.name} (${Fmt.money(w.balance)})',
                                      overflow: TextOverflow.ellipsis),
                                )),
                          ],
                          onChanged: (v) => setState(() => _selectedWalletId = v),
                        ),
                      ],

                      if (_paymentMethod == 'مدفوع مسبقاً (مختلط)') ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _prepaidWalletCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                textDirection: TextDirection.ltr,
                                decoration: const InputDecoration(labelText: 'مبلغ المحفظة المسبق', isDense: true),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _prepaidCashCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                textDirection: TextDirection.ltr,
                                decoration: const InputDecoration(labelText: 'الباقي عند الاستلام', isDense: true),
                              ),
                            ),
                          ],
                        ),
                      ],

                      if (_isReservationMode) ...[
                        const SizedBox(height: 8),
                        TextField(
                          controller: _depositCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(
                            labelText: 'العربون المدفوع (للحجز)',
                            isDense: true,
                            prefixIcon: Icon(Icons.savings_outlined, size: 18),
                          ),
                        ),
                      ],

                      if (_drivers.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        DropdownButtonFormField<int?>(
                          isExpanded: true,
                          value: _drivers.any((d) => d.id == _selectedDriverId) ? _selectedDriverId : null,
                          decoration: const InputDecoration(
                            labelText: 'تعيين موصل (اختياري)',
                            isDense: true,
                            prefixIcon: Icon(Icons.delivery_dining_outlined, size: 19),
                          ),
                          items: [
                            const DropdownMenuItem<int?>(value: null, child: Text('بدون موصل حالياً')),
                            ..._drivers.map((d) => DropdownMenuItem<int?>(
                                  value: d.id,
                                  child: Text(d.name, overflow: TextOverflow.ellipsis),
                                )),
                          ],
                          onChanged: (v) => setState(() => _selectedDriverId = v),
                        ),
                      ],

                      const SizedBox(height: 8),
                      TextField(
                        controller: _notesCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'ملاحظات الطلب (اختياري)',
                          isDense: true,
                          prefixIcon: Icon(Icons.notes_rounded, size: 19),
                        ),
                      ),

                      const SizedBox(height: 10),

                      // ===== ORDER IMAGES (CAMERA + GALLERY) =====
                      Row(
                        children: [
                          const Icon(Icons.photo_library_outlined, size: 18, color: AppColors.primary),
                          const SizedBox(width: 6),
                          Text('صور الطلب (${_attachedImages.length})',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                          const Spacer(),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            ),
                            onPressed: _pickingImages ? null : _pickImageFromCamera,
                            icon: const Icon(Icons.camera_alt_rounded, size: 16),
                            label: const Text('كاميرا', style: TextStyle(fontSize: 12)),
                          ),
                          const SizedBox(width: 6),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            ),
                            onPressed: _pickingImages ? null : _pickImagesFromGallery,
                            icon: const Icon(Icons.photo_outlined, size: 16),
                            label: const Text('معرض', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                      if (_attachedImages.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 80,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _attachedImages.length,
                            separatorBuilder: (_, __) => const SizedBox(width: 8),
                            itemBuilder: (_, idx) {
                              final imgSrc = _attachedImages[idx];
                              return Stack(
                                children: [
                                  GestureDetector(
                                    onTap: () => _openImageLightbox(imgSrc),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: Container(
                                        decoration: BoxDecoration(
                                          border: Border.all(color: AppColors.lightBorder),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: _buildImageThumbnail(imgSrc),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    top: 2,
                                    right: 2,
                                    child: GestureDetector(
                                      onTap: () => setState(() => _attachedImages.removeAt(idx)),
                                      child: Container(
                                        padding: const EdgeInsets.all(3),
                                        decoration: const BoxDecoration(
                                          color: Colors.black87,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(Icons.close_rounded, color: Colors.white, size: 13),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 10),

                // ===== 3. COLLAPSIBLE PRODUCTS GRID (matching #products-section) =====
                AppCard(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InkWell(
                        onTap: () => setState(() => _showProductsGrid = !_showProductsGrid),
                        child: Row(
                          children: [
                            const Icon(Icons.grid_view_rounded, size: 18, color: AppColors.primary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'تصفح المنتجات (${_gridProducts.length})',
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                              ),
                            ),
                            Icon(_showProductsGrid
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded),
                          ],
                        ),
                      ),
                      if (_showProductsGrid) ...[
                        const SizedBox(height: 8),
                        if (_categories.isNotEmpty) ...[
                          SizedBox(
                            height: 34,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              children: [
                                ChoiceChip(
                                  label: const Text('الكل', style: TextStyle(fontSize: 11.5)),
                                  selected: _selectedCategoryId == null,
                                  onSelected: (_) => setState(() => _selectedCategoryId = null),
                                ),
                                ..._categories.map((c) => Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: ChoiceChip(
                                        label: Text(c.name, style: const TextStyle(fontSize: 11.5)),
                                        selected: _selectedCategoryId == c.id,
                                        onSelected: (_) => setState(() => _selectedCategoryId = c.id),
                                      ),
                                    )),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 8,
                            mainAxisSpacing: 8,
                            childAspectRatio: 1.28,
                          ),
                          itemCount: _gridProducts.length,
                          itemBuilder: (_, i) {
                            final p = _gridProducts[i];
                            final stockColor = p.stock <= 0
                                ? AppColors.danger
                                : (p.stock < 5 ? AppColors.warning : AppColors.success);
                            return InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => _addProductToCart(p),
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: p.isArchived
                                      ? const Color(0xFFF59E0B).withAlpha(16)
                                      : (isDark ? AppColors.darkBg : const Color(0xFFF8FAFC)),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                      color: p.isArchived
                                          ? const Color(0xFFF59E0B)
                                          : (isDark ? AppColors.darkBorder : AppColors.lightBorder)),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                                    ),
                                    const SizedBox(height: 4),
                                    Expanded(child: SingleChildScrollView(child: _buildProductStatusBadges(p))),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            Fmt.money(p.price / _currencyRate, currency: _currencySymbol),
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w900,
                                                fontSize: 12,
                                                color: AppColors.primary),
                                          ),
                                        ),
                                        Text(
                                          p.stock <= 0 ? 'نفد' : Fmt.number(p.stock),
                                          style: TextStyle(
                                              fontSize: 11, fontWeight: FontWeight.w800, color: stockColor),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // ===== BOTTOM STICKY ACTION BAR =====
        Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : Colors.white,
            border: Border(top: BorderSide(color: isDark ? AppColors.darkBorder : AppColors.lightBorder)),
          ),
          child: Row(
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  side: BorderSide(color: AppColors.danger.withAlpha(110)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                ),
                onPressed: _submitting ? null : _resetForm,
                icon: const Icon(Icons.restart_alt_rounded, size: 19),
                label: const Text('مسح'),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 13)),
                  onPressed: _submitting ? null : _submitOrder,
                  icon: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                      : const Icon(Icons.check_circle_rounded),
                  label: Text(
                    _isReservationMode
                        ? 'حفظ الحجز (${Fmt.money(_grandTotal / _currencyRate, currency: _currencySymbol)})'
                        : (widget.editingOrder != null
                            ? 'حفظ التعديلات (${Fmt.money(_grandTotal / _currencyRate, currency: _currencySymbol)})'
                            : 'حفظ الطلب (${Fmt.money(_grandTotal / _currencyRate, currency: _currencySymbol)})'),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _summaryLine(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: AppColors.lightMuted)),
          Text(value,
              style: TextStyle(
                  fontSize: 12.5, fontWeight: FontWeight.w800, color: valueColor)),
        ],
      ),
    );
  }
}
