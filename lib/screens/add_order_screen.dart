import 'dart:convert';
import 'dart:math';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _extraPhoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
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
  bool _lookingUpCustomer = false;
  String? _customerBadge;
  String? _couponMsg;
  double _couponDiscount = 0;

  String? _lastFingerprint;
  DateTime? _lastSubmitAt;

  @override
  void initState() {
    super.initState();
    _prefillIfEditing();
    _loadInitialData();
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
    _deliveryType = const ['داخل صنعاء', 'محافظات', 'استلام من المحل'].contains(o.deliveryType) ? o.deliveryType : 'داخل صنعاء';
    _deliveryFeeCtrl.text = o.deliveryFee.toStringAsFixed(0);
    _feePaidWithOrder = o.deliveryFeePayment == 'مع الطلب';
    _paymentMethod = const [
      'عند الاستلام',
      'مدفوع مسبقاً (نقدي)',
      'مدفوع مسبقاً (محفظة)',
      'مدفوع مسبقاً (مختلط)',
    ].contains(o.paymentMethod)
        ? o.paymentMethod
        : (o.paymentMethod == 'مختلط' ? 'مدفوع مسبقاً (مختلط)' : 'عند الاستلام');
    _discountCtrl.text = o.discountAmount.toStringAsFixed(0);
    _notesCtrl.text = o.notes;
    _selectedDriverId = o.driverId;
    _cart.addAll(o.items);
    _attachedImages.addAll(o.orderImages);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _extraPhoneCtrl.dispose();
    _addressCtrl.dispose();
    _deliveryFeeCtrl.dispose();
    _discountCtrl.dispose();
    _notesCtrl.dispose();
    _couponCtrl.dispose();
    _depositCtrl.dispose();
    _prepaidCashCtrl.dispose();
    _prepaidWalletCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    setState(() => _loadingMeta = true);
    try {
      final results = await Future.wait([
        ApiClient.instance.get('/products?limit=250', pageName: 'add_order').catchError((_) => null),
        ApiClient.instance.get('/categories?flat=1', pageName: 'add_order').catchError((_) => null),
        ApiClient.instance.get('/drivers', pageName: 'add_order').catchError((_) => null),
        ApiClient.instance.get('/wallets', pageName: 'add_order').catchError((_) => null),
        ApiClient.instance.get('/currencies', pageName: 'add_order').catchError((_) => null),
      ]);

      final pRaw = results[0];
      if (pRaw is Map && pRaw['products'] is List) {
        _products = (pRaw['products'] as List)
            .whereType<Map<String, dynamic>>()
            .map(ProductModel.fromJson)
            .where((p) => !p.isArchived)
            .toList();
      } else if (pRaw is List) {
        _products = pRaw.whereType<Map<String, dynamic>>().map(ProductModel.fromJson).toList();
      }

      final cRaw = results[1];
      final cList = cRaw is List ? cRaw : (cRaw is Map ? (cRaw['categories'] ?? cRaw['data'] ?? []) : []);
      if (cList is List) {
        _categories = cList.whereType<Map<String, dynamic>>().map(CategoryModel.fromJson).toList();
      }

      final dRaw = results[2];
      final dList = dRaw is List ? dRaw : (dRaw is Map ? (dRaw['drivers'] ?? dRaw['data'] ?? []) : []);
      if (dList is List) {
        _drivers = dList.whereType<Map<String, dynamic>>().map(DriverModel.fromJson).toList();
      }

      final wRaw = results[3];
      final wList = wRaw is List ? wRaw : (wRaw is Map ? (wRaw['wallets'] ?? wRaw['data'] ?? []) : []);
      if (wList is List) {
        _wallets = wList.whereType<Map<String, dynamic>>().map(WalletModel.fromJson).toList();
      }

      final curRaw = results[4];
      final curList = curRaw is List ? curRaw : (curRaw is Map ? (curRaw['currencies'] ?? curRaw['data'] ?? []) : []);
      if (curList is List) {
        _currencies = curList.whereType<Map<String, dynamic>>().map(CurrencyModel.fromJson).toList();
        final baseMatches = _currencies.where((c) => c.isBase);
        final baseCur = baseMatches.isNotEmpty ? baseMatches.first : (_currencies.isNotEmpty ? _currencies.first : null);
        _selectedCurrencyId ??= baseCur?.id;
      }
    } finally {
      if (mounted) setState(() => _loadingMeta = false);
    }
  }

  double get _itemsSubtotal => _cart.fold(0, (s, it) => s + it.lineTotal);
  double get _deliveryFee => double.tryParse(_deliveryFeeCtrl.text.trim()) ?? 0;
  double get _rawDiscount => double.tryParse(_discountCtrl.text.trim()) ?? 0;

  double get _discountAmount {
    final base = _discountType == 'percentage'
        ? (_itemsSubtotal * (_rawDiscount.clamp(0, 100) / 100))
        : _rawDiscount;
    return base + _couponDiscount;
  }

  double get _grandTotal {
    final sum = _itemsSubtotal - _discountAmount + (_feePaidWithOrder ? _deliveryFee : 0);
    return sum < 0 ? 0 : sum;
  }

  String get _currencySymbol {
    final matches = _currencies.where((e) => e.id == _selectedCurrencyId);
    final c = matches.isNotEmpty ? matches.first : null;
    return c?.symbol ?? 'ر.ي';
  }

  Future<void> _lookupCustomerByPhone() async {
    final phone = Fmt.cleanPhone(_phoneCtrl.text);
    if (phone.length < 7) return;
    setState(() {
      _lookingUpCustomer = true;
      _customerBadge = null;
    });
    try {
      final res = await ApiClient.instance.get(
        '/online-customers/by-phone?phone=${Uri.encodeComponent(phone)}',
        pageName: 'add_order',
      );
      if (res is Map<String, dynamic>) {
        final cust = res['customer'] is Map<String, dynamic> ? res['customer'] as Map<String, dynamic> : res;
        final name = asStr(cust['name']).trim();
        if (name.isNotEmpty) {
          _nameCtrl.text = name;
          if (asStr(cust['address']).isNotEmpty) _addressCtrl.text = asStr(cust['address']);
          final gov = asStr(cust['governorate']);
          if (Fmt.yemeniGovernorates.contains(gov)) _governorate = gov;
          final pts = asInt(cust['loyalty_points'] ?? cust['points']);
          setState(() => _customerBadge = 'عميل مسجل • نقاط الولاء: $pts');
        }
      }
    } catch (_) {
      // New customer
    } finally {
      if (mounted) setState(() => _lookingUpCustomer = false);
    }
  }

  Future<void> _smartPasteFromClipboard() async {
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    final text = clip?.text?.trim() ?? '';
    if (text.isEmpty) {
      showAppSnack(context, 'الحافظة فارغة — انسخ رسالة العميل من واتساب أولاً', isError: true);
      return;
    }
    final parsed = Fmt.parseWhatsAppOrderText(text);
    setState(() {
      if ((parsed['name'] ?? '').isNotEmpty) _nameCtrl.text = parsed['name']!;
      if ((parsed['phone'] ?? '').isNotEmpty) _phoneCtrl.text = parsed['phone']!;
      if ((parsed['extraPhones'] ?? '').isNotEmpty) _extraPhoneCtrl.text = parsed['extraPhones']!;
      if ((parsed['address'] ?? '').isNotEmpty) _addressCtrl.text = parsed['address']!;
      if ((parsed['governorate'] ?? '').isNotEmpty) _governorate = parsed['governorate']!;
      if ((parsed['deliveryType'] ?? '').isNotEmpty) _deliveryType = parsed['deliveryType']!;
    });
    showAppSnack(context, 'تم تحليل بيانات الرسالة وتعبئة الحقول تلقائياً', isSuccess: true);
    if (_phoneCtrl.text.isNotEmpty) _lookupCustomerByPhone();
  }

  Future<void> _validateCoupon() async {
    final code = _couponCtrl.text.trim();
    if (code.isEmpty) return;
    try {
      final res = await ApiClient.instance.post('/coupons/validate', {
        'code': code,
        'total_amount': _itemsSubtotal,
        'customer_phone': Fmt.cleanPhone(_phoneCtrl.text),
      });
      if (res is Map<String, dynamic> && asBool(res['valid'], true)) {
        final disc = asDouble(res['discount_amount'] ?? res['discount']);
        setState(() {
          _couponDiscount = disc;
          _couponMsg = 'تم تطبيق الكوبون بخصم ${Fmt.money(disc, currency: _currencySymbol)}';
        });
      } else {
        setState(() {
          _couponDiscount = 0;
          _couponMsg = asStr(res is Map ? res['error'] : null, 'الكوبون غير صالح');
        });
      }
    } catch (e) {
      setState(() {
        _couponDiscount = 0;
        _couponMsg = e.toString();
      });
    }
  }

  Future<void> _openProductPicker() async {
    String query = '';
    int? catId;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final filtered = _products.where((p) {
            final matchCat = catId == null || p.categoryId == catId;
            if (!matchCat) return false;
            if (query.trim().isEmpty) return true;
            final q = query.trim().toLowerCase();
            return p.name.toLowerCase().contains(q) ||
                p.sku.toLowerCase().contains(q) ||
                p.barcode.toLowerCase().contains(q);
          }).toList();

          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.85,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text('إضافة منتج إلى السلة', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      ),
                      IconButton(
                        tooltip: 'مسح باركود',
                        icon: const Icon(Icons.qr_code_scanner_rounded, color: AppColors.primary),
                        onPressed: () async {
                          final code = await scanBarcodeDialog(ctx);
                          if (code != null) {
                            setSheetState(() => query = code);
                          }
                        },
                      ),
                      IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    autofocus: false,
                    decoration: const InputDecoration(
                      hintText: 'ابحث بالاسم أو الكود أو الباركود...',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                    onChanged: (v) => setSheetState(() => query = v),
                  ),
                ),
                if (_categories.isNotEmpty)
                  SizedBox(
                    height: 46,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: ChoiceChip(
                            label: const Text('الكل'),
                            selected: catId == null,
                            onSelected: (_) => setSheetState(() => catId = null),
                          ),
                        ),
                        ..._categories.map((c) => Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: ChoiceChip(
                                label: Text(c.name),
                                selected: catId == c.id,
                                onSelected: (_) => setSheetState(() => catId = c.id),
                              ),
                            )),
                      ],
                    ),
                  ),
                const SizedBox(height: 6),
                Expanded(
                  child: filtered.isEmpty
                      ? const EmptyStateView(
                          icon: Icons.search_off_rounded,
                          title: 'لا توجد منتجات مطابقة',
                          subtitle: 'جرّب كلمة بحث أخرى أو امسح الباركود',
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final p = filtered[idx];
                            return AppCard(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              onTap: () async {
                                Navigator.pop(ctx);
                                await _addProductToCart(p);
                              },
                              child: Row(
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: AppColors.primary.withAlpha(22),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Icon(Icons.shopping_bag_rounded, color: AppColors.primary),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(p.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                                        const SizedBox(height: 2),
                                        Text(
                                          'السعر: ${Fmt.money(p.price, currency: _currencySymbol)} • المخزون: ${Fmt.number(p.stock)}',
                                          style: const TextStyle(fontSize: 11.5, color: AppColors.lightMuted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.add_circle_rounded, color: AppColors.primary, size: 26),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _addProductToCart(ProductModel p) async {
    ProductVariantModel? chosenVariant;
    if (p.hasVariants) {
      try {
        final raw = await ApiClient.instance.get('/products/${p.id}/variants', pageName: 'add_order');
        final list = raw is List ? raw : (raw is Map ? (raw['variants'] ?? raw['data'] ?? []) : []);
        final variants = (list is List)
            ? list.whereType<Map<String, dynamic>>().map(ProductVariantModel.fromJson).toList()
            : <ProductVariantModel>[];
        if (variants.isNotEmpty && mounted) {
          chosenVariant = await showModalBottomSheet<ProductVariantModel>(
            context: context,
            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
            builder: (ctx) => Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('اختر الموديل / المقاس — ${p.name}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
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

    setState(() {
      final idx = _cart.indexWhere((it) => it.productId == p.id && it.variantId == chosenVariant?.id);
      if (idx != -1) {
        final cur = _cart[idx];
        _cart[idx] = OrderItemModel(
          productId: cur.productId,
          productName: cur.productName,
          quantity: cur.quantity + 1,
          unitPrice: cur.unitPrice,
          discount: cur.discount,
          notes: cur.notes,
          variantId: cur.variantId,
          variantLabel: cur.variantLabel,
        );
      } else {
        _cart.add(OrderItemModel(
          productId: p.id,
          productName: p.name,
          quantity: 1,
          unitPrice: (chosenVariant != null && chosenVariant.price > 0) ? chosenVariant.price : p.price,
          variantId: chosenVariant?.id,
          variantLabel: chosenVariant?.label ?? '',
        ));
      }
    });
  }


  Future<void> _pickImageFromCamera() async {
    if (_pickingImages) return;
    setState(() => _pickingImages = true);
    try {
      final XFile? photo = await _imagePicker.pickImage(
        source: ImageSource.camera,
        maxWidth: 900,
        maxHeight: 900,
        imageQuality: 75,
      );
      if (photo != null) {
        final bytes = await photo.readAsBytes();
        final dataUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}';
        setState(() => _attachedImages.add(dataUrl));
        if (mounted) showAppSnack(context, 'تم إرفاق الصورة من الكاميرا بنجاح', isSuccess: true);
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
      if (files.isNotEmpty) {
        for (final f in files) {
          final bytes = await f.readAsBytes();
          _attachedImages.add('data:image/jpeg;base64,${base64Encode(bytes)}');
        }
        setState(() {});
        if (mounted) showAppSnack(context, 'تم إرفاق ${files.length} صور من المعرض', isSuccess: true);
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
        final b64 = src.split(',').last;
        return Image.memory(base64Decode(b64), fit: BoxFit.cover);
      } catch (_) {}
    }
    if (src.startsWith('http://') || src.startsWith('https://')) {
      return Image.network(src, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined));
    }
    return const Icon(Icons.image_outlined);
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
              child: Center(child: _buildImageThumbnail(src)),
            ),
            Positioned(
              top: 8,
              left: 8,
              child: IconButton.filled(
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCartItemEditor(int index) async {
    final item = _cart[index];
    final qtyCtrl = TextEditingController(text: Fmt.number(item.quantity));
    final priceCtrl = TextEditingController(text: item.unitPrice.toStringAsFixed(0));
    final discCtrl = TextEditingController(text: item.discount.toStringAsFixed(0));
    final noteCtrl = TextEditingController(text: item.notes);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final q = double.tryParse(qtyCtrl.text.trim()) ?? item.quantity;
          final p = double.tryParse(priceCtrl.text.trim()) ?? item.unitPrice;
          final d = double.tryParse(discCtrl.text.trim()) ?? 0;
          final gross = q * p;
          final net = (gross - d).clamp(0.0, double.infinity);

          return Padding(
            padding: EdgeInsets.only(
              right: 18,
              left: 18,
              top: 18,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'تعديل الصنف: ${item.productName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: qtyCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setS(() {}),
                          decoration: const InputDecoration(labelText: 'الكمية'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: priceCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setS(() {}),
                          decoration: const InputDecoration(labelText: 'سعر الوحدة'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: discCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setS(() {}),
                    decoration: const InputDecoration(
                      labelText: 'خصم على هذا المنتج (مبلغ)',
                      prefixIcon: Icon(Icons.discount_outlined, color: AppColors.success),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظة على المنتج (اللون، المقاس، الشكل...)',
                      prefixIcon: Icon(Icons.sticky_note_2_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withAlpha(18),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (d > 0)
                          Text(
                            'قبل الخصم: ${Fmt.money(gross, currency: _currencySymbol)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.lightMuted,
                              decoration: TextDecoration.lineThrough,
                            ),
                          )
                        else
                          const Text('الإجمالي بعد التعديل:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                        Text(
                          Fmt.money(net, currency: _currencySymbol),
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.primary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                        onPressed: () {
                          setState(() => _cart.removeAt(index));
                          Navigator.pop(ctx);
                        },
                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                        label: const Text('حذف'),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            final newQty = (double.tryParse(qtyCtrl.text.trim()) ?? item.quantity).clamp(0.1, 99999.0);
                            final newPrice = (double.tryParse(priceCtrl.text.trim()) ?? item.unitPrice).clamp(0.0, 99999999.0);
                            final newDisc = (double.tryParse(discCtrl.text.trim()) ?? 0.0).clamp(0.0, newQty * newPrice);
                            setState(() {
                              _cart[index] = OrderItemModel(
                                productId: item.productId,
                                productName: item.productName,
                                quantity: newQty,
                                unitPrice: newPrice,
                                discount: newDisc,
                                notes: noteCtrl.text.trim(),
                                variantId: item.variantId,
                                variantLabel: item.variantLabel,
                                saleMode: item.saleMode,
                              );
                            });
                            Navigator.pop(ctx);
                          },
                          icon: const Icon(Icons.check_rounded),
                          label: const Text('حفظ الخصم والملاحظة'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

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

    // Duplicate protection (60s window)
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
      // Save/upsert customer profile silently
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
        res = await ApiClient.instance.put('/online-orders/${widget.editingOrder!.id}', payload, pageName: 'add_order');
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
                    icon: const Icon(Icons.picture_as_pdf_rounded),
                    label: const Text('فاتورة PDF'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF16A34A)),
                    onPressed: () {
                      Navigator.pop(ctx);
                      final msg = 'مرحباً ${order.customerName}، تم تسجيل طلبكم #${order.id} لدى ابن المختار للأدوات المنزلية بمبلغ ${Fmt.money(order.totalAmount, currency: order.currencySymbol)}. شكراً لتسوقكم معنا!';
                      Fmt.openWhatsApp(order.primaryPhone, message: msg);
                    },
                    icon: const Icon(Icons.chat_rounded),
                    label: const Text('إرسال واتساب'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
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
      _isReservationMode = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 108),
          children: [
            // Mode Switch + Smart Paste Bar
            Row(
              children: [
                Expanded(
                  child: SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('طلب توصيل'), icon: Icon(Icons.local_shipping_outlined, size: 17)),
                      ButtonSegment(value: true, label: Text('حجز بعربون'), icon: Icon(Icons.bookmark_added_outlined, size: 17)),
                    ],
                    selected: {_isReservationMode},
                    onSelectionChanged: (s) => setState(() => _isReservationMode = s.first),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'لصق ذكي من واتساب',
                  onPressed: _smartPasteFromClipboard,
                  icon: const Icon(Icons.auto_fix_high_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Customer Card
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Row(
                          children: [
                            Icon(Icons.person_pin_rounded, color: AppColors.primary, size: 20),
                            SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'بيانات العميل والتوصيل',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_customerBadge != null)
                        StatusPill(label: _customerBadge!, color: AppColors.purple),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _phoneCtrl,
                          keyboardType: TextInputType.phone,
                          textDirection: TextDirection.ltr,
                          onSubmitted: (_) => _lookupCustomerByPhone(),
                          decoration: InputDecoration(
                            labelText: 'رقم الجوال الأساسي',
                            prefixIcon: const Icon(Icons.phone_android_rounded),
                            suffixIcon: _lookingUpCustomer
                                ? const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                                  )
                                : IconButton(
                                    tooltip: 'بحث عن العميل',
                                    icon: const Icon(Icons.search_rounded),
                                    onPressed: _lookupCustomerByPhone,
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم العميل',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                    isExpanded: true,
                          value: _governorate,
                          decoration: const InputDecoration(labelText: 'المحافظة'),
                          items: Fmt.yemeniGovernorates
                              .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                              .toList(),
                          onChanged: (v) {
                            if (v == null) return;
                            setState(() {
                              _governorate = v;
                              _deliveryType = v == 'صنعاء' ? 'داخل صنعاء' : 'محافظات';
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                    isExpanded: true,
                          value: _deliveryType,
                          decoration: const InputDecoration(labelText: 'نوع التوصيل'),
                          items: const [
                            DropdownMenuItem(value: 'داخل صنعاء', child: Text('داخل صنعاء')),
                            DropdownMenuItem(value: 'محافظات', child: Text('محافظات')),
                            DropdownMenuItem(value: 'استلام من المحل', child: Text('استلام من المحل')),
                          ],
                          onChanged: (v) => setState(() => _deliveryType = v ?? 'داخل صنعاء'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _addressCtrl,
                    decoration: const InputDecoration(
                      labelText: 'العنوان التفصيلي / الحي / المعلم القريب',
                      prefixIcon: Icon(Icons.location_on_outlined),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _extraPhoneCtrl,
                          keyboardType: TextInputType.phone,
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(labelText: 'أرقام إضافية (اختياري)'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _deliveryFeeCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(labelText: 'رسوم التوصيل'),
                        ),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    value: _feePaidWithOrder,
                    onChanged: (v) => setState(() => _feePaidWithOrder = v),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('إضافة رسوم التوصيل مع فاتورة الطلب', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Cart Card
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.shopping_cart_rounded, color: AppColors.primary, size: 20),
                          const SizedBox(width: 6),
                          Text('الأصناف (${_cart.length})', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                        ],
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _loadingMeta ? null : _openProductPicker,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('إضافة منتج'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_cart.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withAlpha(14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Text(
                        'السلة فارغة — اضغط على "إضافة منتج" للبحث أو مسح الباركود',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12.5, color: AppColors.lightMuted, fontWeight: FontWeight.w600),
                      ),
                    )
                  else
                    ...List.generate(_cart.length, (i) {
                      final it = _cart[i];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: it.hasDiscount ? AppColors.success.withAlpha(110) : Theme.of(context).dividerColor,
                          ),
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
                                        it.variantLabel.isNotEmpty ? '${it.productName} (${it.variantLabel})' : it.productName,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                                      ),
                                      const SizedBox(height: 3),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          if (it.hasDiscount)
                                            Text(
                                              Fmt.money(it.grossTotal, currency: _currencySymbol),
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                color: AppColors.lightMuted,
                                                decoration: TextDecoration.lineThrough,
                                              ),
                                            ),
                                          Text(
                                            Fmt.money(it.lineTotal, currency: _currencySymbol),
                                            style: const TextStyle(fontSize: 13, color: AppColors.primary, fontWeight: FontWeight.w800),
                                          ),
                                          if (it.hasDiscount)
                                            StatusPill(
                                              label: 'خصم ${Fmt.number(it.discount)}',
                                              color: AppColors.success,
                                            ),
                                        ],
                                      ),
                                      if (it.notes.trim().isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          'ملاحظة: ${it.notes.trim()}',
                                          style: const TextStyle(fontSize: 11.5, color: AppColors.warning, fontWeight: FontWeight.w700),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.remove_circle_outline_rounded, color: AppColors.danger),
                                  onPressed: () {
                                    setState(() {
                                      if (it.quantity > 1) {
                                        _cart[i] = OrderItemModel(
                                          productId: it.productId,
                                          productName: it.productName,
                                          quantity: it.quantity - 1,
                                          unitPrice: it.unitPrice,
                                          discount: it.discount,
                                          notes: it.notes,
                                          variantId: it.variantId,
                                          variantLabel: it.variantLabel,
                                        );
                                      } else {
                                        _cart.removeAt(i);
                                      }
                                    });
                                  },
                                ),
                                Text(Fmt.number(it.quantity), style: const TextStyle(fontWeight: FontWeight.w800)),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.add_circle_outline_rounded, color: AppColors.success),
                                  onPressed: () {
                                    setState(() {
                                      _cart[i] = OrderItemModel(
                                        productId: it.productId,
                                        productName: it.productName,
                                        quantity: it.quantity + 1,
                                        unitPrice: it.unitPrice,
                                        discount: it.discount,
                                        notes: it.notes,
                                        variantId: it.variantId,
                                        variantLabel: it.variantLabel,
                                      );
                                    });
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 34),
                                      padding: const EdgeInsets.symmetric(horizontal: 10),
                                    ),
                                    onPressed: () => _openCartItemEditor(i),
                                    icon: const Icon(Icons.discount_outlined, size: 15, color: AppColors.primary),
                                    label: Text(
                                      it.hasDiscount || it.notes.isNotEmpty ? 'تعديل الخصم / الملاحظة' : 'خصم وملاحظة على المنتج',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                IconButton(
                                  tooltip: 'حذف المنتج',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger, size: 20),
                                  onPressed: () => setState(() => _cart.removeAt(i)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
            const SizedBox(height: 12),


            // Attached Order Images Card (Camera + Gallery)
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.photo_library_rounded, color: AppColors.purple, size: 20),
                          const SizedBox(width: 6),
                          Text('صور الطلب التوضيحية (${_attachedImages.length})',
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                        ],
                      ),
                      if (_pickingImages)
                        const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: _pickingImages ? null : _pickImageFromCamera,
                          icon: const Icon(Icons.camera_alt_rounded, size: 18),
                          label: const Text('الكاميرا'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: _pickingImages ? null : _pickImagesFromGallery,
                          icon: const Icon(Icons.photo_library_outlined, size: 18),
                          label: const Text('من المعرض'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_attachedImages.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.purple.withAlpha(14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'لم يتم إرفاق صور بعد — يمكنك التقاط صورة بالكاميرا أو اختيار صور من المعرض',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: AppColors.lightMuted, fontWeight: FontWeight.w600),
                      ),
                    )
                  else
                    SizedBox(
                      height: 92,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _attachedImages.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (_, idx) {
                          final src = _attachedImages[idx];
                          return Stack(
                            children: [
                              GestureDetector(
                                onTap: () => _openImageLightbox(src),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: SizedBox(width: 92, height: 92, child: _buildImageThumbnail(src)),
                                ),
                              ),
                              Positioned(
                                top: 4,
                                left: 4,
                                child: GestureDetector(
                                  onTap: () => setState(() => _attachedImages.removeAt(idx)),
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: const BoxDecoration(color: Colors.black87, shape: BoxShape.circle),
                                    child: const Icon(Icons.close_rounded, color: Colors.white, size: 14),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Payment, Discount, Driver & Notes Card
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.payments_outlined, color: AppColors.success, size: 20),
                      SizedBox(width: 6),
                      Text('الدفع والخصم والمندوب', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_currencies.isNotEmpty) ...[
                    DropdownButtonFormField<int>(
                    isExpanded: true,
                      value: _currencies.any((c) => c.id == _selectedCurrencyId) ? _selectedCurrencyId : null,
                      decoration: const InputDecoration(labelText: 'عملة الطلب'),
                      items: _currencies.map((c) => DropdownMenuItem(value: c.id, child: Text('${c.name} (${c.symbol})'))).toList(),
                      onChanged: (v) => setState(() => _selectedCurrencyId = v),
                    ),
                    const SizedBox(height: 10),
                  ],
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    value: _paymentMethod,
                    decoration: const InputDecoration(labelText: 'طريقة الدفع'),
                    items: const [
                      DropdownMenuItem(value: 'عند الاستلام', child: Text('الدفع عند الاستلام')),
                      DropdownMenuItem(value: 'مدفوع مسبقاً (نقدي)', child: Text('مدفوع مسبقاً (نقدي)')),
                      DropdownMenuItem(value: 'مدفوع مسبقاً (محفظة)', child: Text('مدفوع مسبقاً (محفظة)')),
                      DropdownMenuItem(value: 'مدفوع مسبقاً (مختلط)', child: Text('مدفوع مسبقاً (مختلط)')),
                    ],
                    onChanged: (v) => setState(() => _paymentMethod = v ?? 'عند الاستلام'),
                  ),
                  if (_paymentMethod.contains('محفظة') || _paymentMethod.contains('مختلط')) ...[
                    const SizedBox(height: 10),
                    if (_wallets.isNotEmpty)
                      DropdownButtonFormField<int>(
                    isExpanded: true,
                        value: _wallets.any((w) => w.id == _selectedWalletId) ? _selectedWalletId : null,
                        decoration: const InputDecoration(labelText: 'المحفظة الإلكترونية'),
                        items: _wallets
                            .map((w) => DropdownMenuItem(value: w.id, child: Text(w.name)))
                            .toList(),
                        onChanged: (v) => setState(() => _selectedWalletId = v),
                      ),
                    if (_paymentMethod.contains('مختلط')) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _prepaidCashCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: 'المدفوع نقداً'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _prepaidWalletCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: 'المدفوع بالمحفظة'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                  if (_isReservationMode) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: _depositCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'مبلغ العربون المدفوع',
                        prefixIcon: Icon(Icons.savings_outlined),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _discountCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(labelText: 'خصم يدوي'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                    isExpanded: true,
                          value: _discountType,
                          decoration: const InputDecoration(labelText: 'نوع الخصم'),
                          items: const [
                            DropdownMenuItem(value: 'fixed', child: Text('مبلغ ثابت')),
                            DropdownMenuItem(value: 'percentage', child: Text('نسبة مئوية %')),
                          ],
                          onChanged: (v) => setState(() => _discountType = v ?? 'fixed'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _couponCtrl,
                          decoration: const InputDecoration(labelText: 'كود كوبون خصم (اختياري)'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(onPressed: _validateCoupon, child: const Text('تطبيق')),
                    ],
                  ),
                  if (_couponMsg != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _couponMsg!,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _couponDiscount > 0 ? AppColors.success : AppColors.danger,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  if (_drivers.isNotEmpty)
                    DropdownButtonFormField<int?>(
                    isExpanded: true,
                      value: _drivers.any((d) => d.id == _selectedDriverId) ? _selectedDriverId : null,
                      decoration: const InputDecoration(labelText: 'إسناد إلى مندوب (اختياري)'),
                      items: [
                        const DropdownMenuItem<int?>(value: null, child: Text('بدون إسناد حالياً')),
                        ..._drivers.map((d) => DropdownMenuItem<int?>(value: d.id, child: Text(d.name))),
                      ],
                      onChanged: (v) => setState(() => _selectedDriverId = v),
                    ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات الطلب والتوصيل',
                      prefixIcon: Icon(Icons.notes_rounded),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        // Sticky Bottom Checkout Bar
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
              boxShadow: [
                BoxShadow(color: Colors.black.withAlpha(20), blurRadius: 12, offset: const Offset(0, -4)),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('الإجمالي النهائي', style: TextStyle(fontSize: 11.5, color: AppColors.lightMuted)),
                      Text(
                        Fmt.money(_grandTotal, currency: _currencySymbol),
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.primary),
                      ),
                    ],
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: _submitting ? null : _submitOrder,
                  icon: _submitting
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Icon(_isReservationMode ? Icons.bookmark_added_rounded : Icons.check_circle_rounded),
                  label: Text(
                    _isReservationMode
                        ? 'حفظ الحجز'
                        : (widget.editingOrder != null ? 'حفظ التعديلات' : 'تأكيد وحفظ الطلب'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
