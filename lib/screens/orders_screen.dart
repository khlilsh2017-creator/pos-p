import 'dart:convert';
import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/app_theme.dart';
import '../core/formatters.dart';
import '../core/pdf_invoice_service.dart';
import '../models/models.dart';
import '../widgets/common_widgets.dart';

class OrdersScreen extends StatefulWidget {
  final void Function(OrderModel order) onEditOrder;
  const OrdersScreen({super.key, required this.onEditOrder});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  final _searchCtrl = TextEditingController();

  List<OrderModel> _orders = [];
  List<DriverModel> _drivers = [];
  List<WalletModel> _wallets = [];
  bool _loadingOrders = true;
  bool _loadingDrivers = false;
  String _statusFilter = 'الكل';
  int _page = 1;
  int _totalPages = 1;

  static const _statusOptions = [
    'الكل',
    'جديد',
    'جاهز للتوصيل',
    'مُسند لمندوب',
    'قيد التوصيل',
    'تم التسليم',
    'فشل التسليم',
    'ملغي',
  ];

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _loadOrders();
    _loadDriversSummary();
    _loadWallets();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadWallets() async {
    try {
      final raw = await ApiClient.instance.get('/wallets', pageName: 'orders');
      final list = raw is List ? raw : (raw is Map ? (raw['wallets'] ?? raw['data'] ?? []) : []);
      if (list is List && mounted) {
        setState(() {
          _wallets = list.whereType<Map<String, dynamic>>().map(WalletModel.fromJson).toList();
        });
      }
    } catch (_) {}
  }

  Future<void> _loadOrders({int page = 1}) async {
    setState(() => _loadingOrders = true);
    try {
      final params = <String, String>{
        'page': '$page',
        'limit': '30',
        'include_items': '1',
      };
      if (_searchCtrl.text.trim().isNotEmpty) {
        params['search'] = _searchCtrl.text.trim();
      }
      if (_statusFilter != 'الكل') {
        params['status'] = _statusFilter;
      }
      final query = Uri(queryParameters: params).query;
      final res = await ApiClient.instance.get('/online-orders?$query', pageName: 'orders');
      if (res is Map) {
        final rawList = (res['orders'] ?? res['data'] ?? []) as List;
        final parsed = rawList.whereType<Map<String, dynamic>>().map(OrderModel.fromJson).toList();
        final pag = res['pagination'] is Map ? res['pagination'] as Map : {};
        await ApiClient.instance.saveCache('orders_latest', rawList);
        if (mounted) {
          setState(() {
            _orders = parsed;
            _page = page;
            _totalPages = asInt(pag['total_pages'] ?? pag['pages'], 1).clamp(1, 999);
          });
        }
      }
    } catch (e) {
      final cached = await ApiClient.instance.readCache('orders_latest');
      if (cached is List && mounted && _orders.isEmpty) {
        setState(() {
          _orders = cached.whereType<Map<String, dynamic>>().map(OrderModel.fromJson).toList();
        });
      }
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loadingOrders = false);
    }
  }

  Future<void> _loadDriversSummary() async {
    setState(() => _loadingDrivers = true);
    try {
      final res = await ApiClient.instance.get('/drivers/summary', pageName: 'orders');
      final rawList = (res is Map ? (res['drivers'] ?? res['data'] ?? []) : (res is List ? res : []));
      if (rawList is List && mounted) {
        setState(() {
          _drivers = rawList.whereType<Map<String, dynamic>>().map(DriverModel.fromJson).toList();
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingDrivers = false);
    }
  }

  Future<void> _openOrderDetails(OrderModel order) async {
    OrderModel detail = order;
    if (order.items.isEmpty) {
      try {
        final res = await ApiClient.instance.get('/online-orders/${order.id}', pageName: 'orders');
        if (res is Map<String, dynamic>) {
          detail = OrderModel.fromJson(res['order'] is Map<String, dynamic> ? res['order'] as Map<String, dynamic> : res);
        }
      } catch (_) {}
    }
    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        maxChildSize: 0.94,
        builder: (ctx, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.all(18),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'طلب #${detail.invoiceNumber.isNotEmpty ? detail.invoiceNumber : detail.id}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 8),
                StatusPill(label: detail.status, color: Fmt.statusColor(detail.status)),
              ],
            ),
            const SizedBox(height: 10),
            AppCard(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(detail.customerName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text('${detail.governorate} • ${detail.customerAddress}',
                      style: const TextStyle(fontSize: 12.5, color: AppColors.lightMuted)),
                  const SizedBox(height: 4),
                  Text('الدفع: ${detail.paymentMethod} • التاريخ: ${Fmt.dateTime(detail.createdAt)}',
                      style: const TextStyle(fontSize: 12, color: AppColors.lightMuted)),
                  if (detail.driverName.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text('المندوب: ${detail.driverName}',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.primary)),
                  ],
                  if (detail.primaryPhone.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => Fmt.callPhone(detail.primaryPhone),
                            icon: const Icon(Icons.call_rounded, size: 17),
                            label: Text(detail.primaryPhone),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF16A34A)),
                            onPressed: () => Fmt.openWhatsApp(detail.primaryPhone),
                            icon: const Icon(Icons.chat_rounded, size: 17),
                            label: const Text('واتساب'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text('الأصناف', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            ...detail.items.map((it) => ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                  title: Text(
                    it.variantLabel.isNotEmpty ? '${it.productName} (${it.variantLabel})' : it.productName,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${Fmt.number(it.quantity)} × ${Fmt.money(it.unitPrice, currency: detail.currencySymbol)}${it.hasDiscount ? " • خصم ${Fmt.number(it.discount)}" : ""}',
                      ),
                      if (it.notes.trim().isNotEmpty)
                        Text('ملاحظة: ${it.notes.trim()}', style: const TextStyle(color: AppColors.warning, fontSize: 11.5)),
                    ],
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (it.hasDiscount)
                        Text(
                          Fmt.money(it.grossTotal, currency: detail.currencySymbol),
                          style: const TextStyle(fontSize: 10.5, color: AppColors.lightMuted, decoration: TextDecoration.lineThrough),
                        ),
                      Text(
                        Fmt.money(it.lineTotal, currency: detail.currencySymbol),
                        style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary),
                      ),
                    ],
                  ),
                )),
            if (detail.orderImages.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('الصور المرفقة (${detail.orderImages.length})', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              SizedBox(
                height: 86,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: detail.orderImages.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final src = detail.orderImages[idx];
                    Widget imgWidget;
                    if (src.startsWith('data:image')) {
                      try {
                        imgWidget = Image.memory(base64Decode(src.split(',').last), fit: BoxFit.cover);
                      } catch (_) {
                        imgWidget = const Icon(Icons.broken_image_outlined);
                      }
                    } else {
                      imgWidget = Image.network(src, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined));
                    }
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(width: 86, height: 86, child: imgWidget),
                    );
                  },
                ),
              ),
            ],
            const Divider(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('الإجمالي النهائي', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                Text(
                  Fmt.money(detail.totalAmount, currency: detail.currencySymbol),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: AppColors.primary),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    try {
                      await PdfInvoiceService.printOrderInvoice(detail);
                    } catch (e) {
                      if (mounted) showAppSnack(context, 'تعذر الطباعة: $e', isError: true);
                    }
                  },
                  icon: const Icon(Icons.print_rounded, size: 18),
                  label: const Text('طباعة PDF'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    try {
                      await PdfInvoiceService.shareOrderInvoice(detail);
                    } catch (e) {
                      if (mounted) showAppSnack(context, 'تعذرت مشاركة PDF: $e', isError: true);
                    }
                  },
                  icon: const Icon(Icons.share_rounded, size: 18),
                  label: const Text('مشاركة PDF'),
                ),
                if (detail.isOperational) ...[
                  FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openAssignDriverDialog(detail);
                    },
                    icon: const Icon(Icons.delivery_dining_rounded, size: 18),
                    label: const Text('إسناد لمندوب'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openStatusDialog(detail);
                    },
                    icon: const Icon(Icons.sync_alt_rounded, size: 18),
                    label: const Text('تغيير الحالة'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      widget.onEditOrder(detail);
                    },
                    icon: const Icon(Icons.edit_rounded, size: 18),
                    label: const Text('تعديل'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                    onPressed: () async {
                      final ok = await showConfirmDialog(
                        ctx,
                        title: 'إلغاء الطلب',
                        message: 'هل تريد إلغاء الطلب #${detail.id}؟',
                        confirmLabel: 'إلغاء الطلب',
                        isDanger: true,
                      );
                      if (!ok) return;
                      try {
                        await ApiClient.instance.post('/online-orders/cancel', {'order_id': detail.id});
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) showAppSnack(context, 'تم إلغاء الطلب بنجاح', isSuccess: true);
                        _loadOrders(page: _page);
                      } catch (e) {
                        if (mounted) showAppSnack(context, e.toString(), isError: true);
                      }
                    },
                    icon: const Icon(Icons.cancel_outlined, size: 18),
                    label: const Text('إلغاء'),
                  ),
                ],
                if (detail.isReopenable)
                  ElevatedButton.icon(
                    onPressed: () async {
                      try {
                        await ApiClient.instance.post('/online-orders/reopen', {
                          'order_id': detail.id,
                          'reason': 'إعادة تفعيل من تطبيق الجوال',
                        });
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) showAppSnack(context, 'تمت إعادة تفعيل الطلب', isSuccess: true);
                        _loadOrders(page: _page);
                      } catch (e) {
                        if (mounted) showAppSnack(context, e.toString(), isError: true);
                      }
                    },
                    icon: const Icon(Icons.restore_rounded, size: 18),
                    label: const Text('إعادة تفعيل'),
                  ),
                if (detail.isDelivered)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: AppColors.warning),
                    onPressed: () async {
                      final ok = await showConfirmDialog(
                        ctx,
                        title: 'التراجع عن التسليم',
                        message: 'سيتم إعادة فتح الطلب #${detail.id} والتراجع عن حالة التسليم. هل أنت متأكد؟',
                        confirmLabel: 'تراجع',
                        isDanger: true,
                      );
                      if (!ok) return;
                      try {
                        await ApiClient.instance.post('/online-orders/undo-delivery', {
                          'order_id': detail.id,
                          'reason': 'تراجع من تطبيق الجوال',
                        });
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) showAppSnack(context, 'تم التراجع عن التسليم', isSuccess: true);
                        _loadOrders(page: _page);
                      } catch (e) {
                        if (mounted) showAppSnack(context, e.toString(), isError: true);
                      }
                    },
                    icon: const Icon(Icons.undo_rounded, size: 18),
                    label: const Text('تراجع عن التسليم'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAssignDriverDialog(OrderModel order) async {
    int? chosenId = order.driverId;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('إسناد الطلب #${order.id} لمندوب', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          content: DropdownButtonFormField<int>(
                    isExpanded: true,
            value: _drivers.any((d) => d.id == chosenId) ? chosenId : null,
            decoration: const InputDecoration(labelText: 'اختر المندوب'),
            items: _drivers.map((d) => DropdownMenuItem(value: d.id, child: Text(d.name))).toList(),
            onChanged: (v) => setD(() => chosenId = v),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: chosenId == null
                  ? null
                  : () async {
                      try {
                        await ApiClient.instance.post('/online-orders/assign-driver', {
                          'order_id': order.id,
                          'driver_id': chosenId,
                        });
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) showAppSnack(context, 'تم إسناد الطلب للمندوب', isSuccess: true);
                        _loadOrders(page: _page);
                      } catch (e) {
                        if (mounted) showAppSnack(context, e.toString(), isError: true);
                      }
                    },
              child: const Text('حفظ الإسناد'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openStatusDialog(OrderModel order) async {
    String selected = const ['جديد', 'جاهز للتوصيل', 'مُسند لمندوب', 'قيد التوصيل'].contains(order.status)
        ? order.status
        : 'جديد';
    final noteCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('تحديث حالة الطلب #${order.id}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                    isExpanded: true,
                value: selected,
                decoration: const InputDecoration(labelText: 'الحالة الجديدة'),
                items: const [
                  DropdownMenuItem(value: 'جديد', child: Text('جديد')),
                  DropdownMenuItem(value: 'جاهز للتوصيل', child: Text('جاهز للتوصيل')),
                  DropdownMenuItem(value: 'مُسند لمندوب', child: Text('مُسند لمندوب')),
                  DropdownMenuItem(value: 'قيد التوصيل', child: Text('قيد التوصيل')),
                ],
                onChanged: (v) => setD(() => selected = v ?? selected),
              ),
              const SizedBox(height: 10),
              TextField(controller: noteCtrl, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: () async {
                try {
                  await ApiClient.instance.post('/online-orders/update-status', {
                    'order_id': order.id,
                    'new_status': selected,
                    if (noteCtrl.text.trim().isNotEmpty) 'notes': noteCtrl.text.trim(),
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) showAppSnack(context, 'تم تحديث الحالة بنجاح', isSuccess: true);
                  _loadOrders(page: _page);
                } catch (e) {
                  if (mounted) showAppSnack(context, e.toString(), isError: true);
                }
              },
              child: const Text('تحديث'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openSettlementSheet(DriverModel driver) async {
    String type = 'driver_pays_shop';
    String method = 'cash';
    int? walletId;
    final amountCtrl = TextEditingController(text: driver.balance.abs().toStringAsFixed(0));
    final cashCtrl = TextEditingController(text: '0');
    final walletCtrl = TextEditingController(text: '0');
    final noteCtrl = TextEditingController();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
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
                Text('تسوية حساب المندوب — ${driver.name}',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                Text('الرصيد الحالي: ${Fmt.money(driver.balance)}',
                    style: const TextStyle(fontSize: 12.5, color: AppColors.primary, fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                    isExpanded: true,
                  value: type,
                  decoration: const InputDecoration(labelText: 'نوع التسوية'),
                  items: const [
                    DropdownMenuItem(value: 'driver_pays_shop', child: Text('المندوب يدفع للمحل (توريد)')),
                    DropdownMenuItem(value: 'shop_pays_driver', child: Text('المحل يدفع للمندوب (صرف)')),
                    DropdownMenuItem(value: 'adjustment', child: Text('تعديل رصيد')),
                  ],
                  onChanged: (v) => setS(() => type = v ?? type),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                    isExpanded: true,
                  value: method,
                  decoration: const InputDecoration(labelText: 'طريقة الدفع'),
                  items: const [
                    DropdownMenuItem(value: 'cash', child: Text('نقداً')),
                    DropdownMenuItem(value: 'wallet', child: Text('محفظة إلكترونية')),
                    DropdownMenuItem(value: 'mixed', child: Text('مختلط (نقدي + محفظة)')),
                  ],
                  onChanged: (v) => setS(() => method = v ?? method),
                ),
                const SizedBox(height: 10),
                if (method != 'mixed')
                  TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'المبلغ'),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: cashCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'المبلغ النقدي'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: walletCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'مبلغ المحفظة'),
                        ),
                      ),
                    ],
                  ),
                if ((method == 'wallet' || method == 'mixed') && _wallets.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    value: _wallets.any((w) => w.id == walletId) ? walletId : null,
                    decoration: const InputDecoration(labelText: 'المحفظة'),
                    items: _wallets.map((w) => DropdownMenuItem(value: w.id, child: Text(w.name))).toList(),
                    onChanged: (v) => setS(() => walletId = v),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(controller: noteCtrl, decoration: const InputDecoration(labelText: 'ملاحظات')),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: () async {
                    double cash = 0, wallet = 0, total = 0;
                    if (method == 'mixed') {
                      cash = double.tryParse(cashCtrl.text.trim()) ?? 0;
                      wallet = double.tryParse(walletCtrl.text.trim()) ?? 0;
                      total = cash + wallet;
                    } else {
                      total = double.tryParse(amountCtrl.text.trim()) ?? 0;
                      if (method == 'cash') cash = total;
                      if (method == 'wallet') wallet = total;
                    }
                    if (total <= 0) {
                      showAppSnack(ctx, 'أدخل مبلغاً صحيحاً أكبر من صفر', isError: true);
                      return;
                    }
                    final finalAmt = type == 'driver_pays_shop' ? total : -total;
                    try {
                      await ApiClient.instance.post('/drivers/payment', {
                        'driver_id': driver.id,
                        'amount': finalAmt,
                        'payment_method': method,
                        'wallet_id': walletId,
                        'cash_amount': cash,
                        'wallet_amount': wallet,
                        'notes': noteCtrl.text.trim().isNotEmpty ? noteCtrl.text.trim() : 'تسوية من تطبيق الجوال',
                      });
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (mounted) showAppSnack(context, 'تم تسجيل تسوية المندوب بنجاح', isSuccess: true);
                      _loadDriversSummary();
                    } catch (e) {
                      if (mounted) showAppSnack(context, e.toString(), isError: true);
                    }
                  },
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('تأكيد التسوية'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openUnreceivedOrders(DriverModel driver) async {
    try {
      final res = await ApiClient.instance.get('/drivers/unreceived-orders?driver_id=${driver.id}', pageName: 'orders');
      final raw = (res is Map ? (res['orders'] ?? res['data'] ?? []) : (res is List ? res : []));
      final list = (raw is List) ? raw.whereType<Map<String, dynamic>>().map(OrderModel.fromJson).toList() : <OrderModel>[];
      if (!mounted) return;
      await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (ctx) => Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('طلبات غير مستلمة من ${driver.name} (${list.length})',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('لا توجد طلبات معلقة للاستلام', textAlign: TextAlign.center),
                )
              else ...[
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final o = list[i];
                      return ListTile(
                        title: Text('#${o.id} — ${o.customerName}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text('${o.status} • ${Fmt.money(o.totalAmount)}'),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  onPressed: () async {
                    try {
                      await ApiClient.instance.post('/drivers/receive-orders', {
                        'driver_id': driver.id,
                        'order_ids': list.map((e) => e.id).toList(),
                      });
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (mounted) showAppSnack(context, 'تم استلام جميع الطلبات بنجاح', isSuccess: true);
                      _loadDriversSummary();
                    } catch (e) {
                      if (mounted) showAppSnack(context, e.toString(), isError: true);
                    }
                  },
                  icon: const Icon(Icons.done_all_rounded),
                  label: Text('استلام الكل (${list.length})'),
                ),
              ],
            ],
          ),
        ),
      );
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    }
  }


  Future<void> _openDriverStatement(DriverModel driver) async {
    try {
      final res = await ApiClient.instance.get('/drivers/transactions?driver_id=${driver.id}&limit=50', pageName: 'orders');
      final raw = res is List ? res : (res is Map ? (res['transactions'] ?? res['rows'] ?? res['data'] ?? []) : []);
      final list = raw is List ? raw.whereType<Map<String, dynamic>>().toList() : <Map<String, dynamic>>[];
      if (!mounted) return;
      await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (ctx) => Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text('كشف حساب: ${driver.name}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      try {
                        await PdfInvoiceService.printDriverStatement(driver, list);
                      } catch (e) {
                        if (mounted) showAppSnack(context, 'تعذر طباعة الكشف: $e', isError: true);
                      }
                    },
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                    label: const Text('PDF'),
                  ),
                ],
              ),
              Text('الرصيد الحالي: ${Fmt.money(driver.balance)}',
                  style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              if (list.isEmpty)
                const Padding(padding: EdgeInsets.all(20), child: Text('لا توجد حركات مسجلة', textAlign: TextAlign.center))
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final t = list[i];
                      final amt = asDouble(t['amount']);
                      return ListTile(
                        dense: true,
                        title: Text(asStr(t['notes'] ?? t['description'] ?? t['type'], 'حركة مالية'),
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                        subtitle: Text(Fmt.dateTime(asStr(t['created_at'] ?? t['date']))),
                        trailing: StatusPill(
                          label: Fmt.money(amt),
                          color: amt >= 0 ? AppColors.success : AppColors.danger,
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TabBar(
          controller: _tabCtrl,
          tabs: const [
            Tab(text: 'الطلبات', icon: Icon(Icons.receipt_long_rounded, size: 19)),
            Tab(text: 'تسويات المندوبين', icon: Icon(Icons.delivery_dining_rounded, size: 19)),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              _buildOrdersTab(),
              _buildDriversTab(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOrdersTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: TextField(
            controller: _searchCtrl,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _loadOrders(page: 1),
            decoration: InputDecoration(
              hintText: 'ابحث برقم الطلب أو اسم العميل أو الجوال...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: IconButton(
                icon: const Icon(Icons.refresh_rounded),
                onPressed: () => _loadOrders(page: 1),
              ),
            ),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            itemCount: _statusOptions.length,
            separatorBuilder: (_, __) => const SizedBox(width: 6),
            itemBuilder: (_, i) {
              final st = _statusOptions[i];
              return ChoiceChip(
                label: Text(st),
                selected: _statusFilter == st,
                onSelected: (_) {
                  setState(() => _statusFilter = st);
                  _loadOrders(page: 1);
                },
              );
            },
          ),
        ),
        Expanded(
          child: _loadingOrders
              ? const Center(child: CircularProgressIndicator())
              : _orders.isEmpty
                  ? EmptyStateView(
                      icon: Icons.inbox_rounded,
                      title: 'لا توجد طلبات',
                      subtitle: 'جرّب تغيير الفلتر أو اسحب للتحديث',
                      onRetry: () => _loadOrders(page: 1),
                    )
                  : RefreshIndicator(
                      onRefresh: () => _loadOrders(page: 1),
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
                        itemCount: _orders.length + (_totalPages > 1 ? 1 : 0),
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          if (idx == _orders.length) {
                            return Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                OutlinedButton(
                                  onPressed: _page > 1 ? () => _loadOrders(page: _page - 1) : null,
                                  child: const Text('السابق'),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 14),
                                  child: Text('صفحة $_page من $_totalPages', style: const TextStyle(fontWeight: FontWeight.w700)),
                                ),
                                OutlinedButton(
                                  onPressed: _page < _totalPages ? () => _loadOrders(page: _page + 1) : null,
                                  child: const Text('التالي'),
                                ),
                              ],
                            );
                          }
                          final o = _orders[idx];
                          return AppCard(
                            onTap: () => _openOrderDetails(o),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '#${o.invoiceNumber.isNotEmpty ? o.invoiceNumber : o.id} • ${o.customerName}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    StatusPill(label: o.status, color: Fmt.statusColor(o.status)),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${o.governorate}${o.customerAddress.isNotEmpty ? " - ${o.customerAddress}" : ""}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12.5, color: AppColors.lightMuted),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      Fmt.money(o.totalAmount, currency: o.currencySymbol),
                                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.primary),
                                    ),
                                    Flexible(
                                      child: Text(
                                        o.driverName.isNotEmpty ? 'المندوب: ${o.driverName}' : Fmt.dateOnly(o.createdAt),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11.5, color: AppColors.lightMuted, fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _buildDriversTab() {
    if (_loadingDrivers) return const Center(child: CircularProgressIndicator());
    if (_drivers.isEmpty) {
      return EmptyStateView(
        icon: Icons.delivery_dining_rounded,
        title: 'لا يوجد مندوبون',
        onRetry: _loadDriversSummary,
      );
    }
    return RefreshIndicator(
      onRefresh: _loadDriversSummary,
      child: ListView.separated(
        padding: const EdgeInsets.all(14),
        itemCount: _drivers.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, idx) {
          final d = _drivers[idx];
          return AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: AppColors.primary.withAlpha(24),
                          child: const Icon(Icons.person_rounded, color: AppColors.primary),
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(d.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                            if (d.phone.isNotEmpty)
                              Text(d.phone, style: const TextStyle(fontSize: 12, color: AppColors.lightMuted)),
                          ],
                        ),
                      ],
                    ),
                    StatusPill(
                      label: Fmt.money(d.balance),
                      color: d.balance >= 0 ? AppColors.primary : AppColors.danger,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _openUnreceivedOrders(d),
                      icon: const Icon(Icons.inventory_rounded, size: 16),
                      label: Text('استلام (${d.pendingCount})'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _openDriverStatement(d),
                      icon: const Icon(Icons.receipt_long_rounded, size: 16),
                      label: const Text('كشف حساب'),
                    ),
                    ElevatedButton.icon(
                      onPressed: () => _openSettlementSheet(d),
                      icon: const Icon(Icons.payments_rounded, size: 16),
                      label: const Text('تسوية مالية'),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
