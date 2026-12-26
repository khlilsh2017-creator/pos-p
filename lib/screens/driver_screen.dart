import 'dart:math';
import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/app_theme.dart';
import '../core/formatters.dart';
import '../models/models.dart';
import '../widgets/common_widgets.dart';

class DriverScreen extends StatefulWidget {
  final UserModel user;
  const DriverScreen({super.key, required this.user});

  @override
  State<DriverScreen> createState() => _DriverScreenState();
}

class _DriverScreenState extends State<DriverScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  List<OrderModel> _orders = [];
  List<Map<String, dynamic>> _returns = [];
  List<WalletModel> _wallets = [];
  List<CurrencyModel> _currencies = [];
  Map<String, dynamic> _summary = {};

  bool _loading = true;
  String _period = 'today';

  int get _driverId => widget.user.driverId ?? widget.user.id;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        ApiClient.instance.get('/driver/orders?driver_id=$_driverId&page=1&limit=50', pageName: 'driver').catchError((_) => null),
        ApiClient.instance.get('/driver/summary?driver_id=$_driverId&period=$_period', pageName: 'driver').catchError((_) => null),
        ApiClient.instance.get('/driver/return-requests?driver_id=$_driverId', pageName: 'driver').catchError((_) => null),
        ApiClient.instance.get('/wallets', pageName: 'driver').catchError((_) => null),
        ApiClient.instance.get('/currencies', pageName: 'driver').catchError((_) => null),
      ]);

      final oRaw = results[0];
      final oList = oRaw is Map ? (oRaw['orders'] ?? oRaw['data'] ?? []) : (oRaw is List ? oRaw : []);
      if (oList is List) {
        _orders = oList.whereType<Map<String, dynamic>>().map(OrderModel.fromJson).toList();
        await ApiClient.instance.saveCache('driver_orders', oList);
      }

      if (results[1] is Map<String, dynamic>) {
        _summary = results[1] as Map<String, dynamic>;
      }

      final rRaw = results[2];
      final rList = rRaw is List ? rRaw : (rRaw is Map ? (rRaw['returns'] ?? rRaw['requests'] ?? rRaw['data'] ?? []) : []);
      if (rList is List) {
        _returns = rList.whereType<Map<String, dynamic>>().toList();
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
      }
    } catch (e) {
      final cached = await ApiClient.instance.readCache('driver_orders');
      if (cached is List && _orders.isEmpty) {
        _orders = cached.whereType<Map<String, dynamic>>().map(OrderModel.fromJson).toList();
      }
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openDeliveryUpdateSheet(OrderModel order) async {
    String status = 'تم التوصيل';
    String paymentMethod = 'نقدي';
    int? walletId;
    final cashCtrl = TextEditingController(text: order.totalAmount.toStringAsFixed(0));
    final walletCtrl = TextEditingController(text: '0');
    final notesCtrl = TextEditingController();
    final baseMatches = _currencies.where((c) => c.isBase);
    final baseCur = baseMatches.isNotEmpty ? baseMatches.first : (_currencies.isNotEmpty ? _currencies.first : null);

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
                Text('تحديث توصيل الطلب #${order.id}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                Text('${order.customerName} • ${Fmt.money(order.totalAmount)}',
                    style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: status,
                  decoration: const InputDecoration(labelText: 'حالة التوصيل'),
                  items: const [
                    DropdownMenuItem(value: 'تم التوصيل', child: Text('تم التوصيل بنجاح')),
                    DropdownMenuItem(value: 'قيد التوصيل', child: Text('قيد التوصيل')),
                    DropdownMenuItem(value: 'فشل', child: Text('فشل التسليم / لم يرد')),
                  ],
                  onChanged: (v) => setS(() => status = v ?? status),
                ),
                if (status == 'تم التوصيل') ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: paymentMethod,
                    decoration: const InputDecoration(labelText: 'طريقة التحصيل'),
                    items: const [
                      DropdownMenuItem(value: 'نقدي', child: Text('نقدي')),
                      DropdownMenuItem(value: 'محفظة', child: Text('محفظة إلكترونية')),
                      DropdownMenuItem(value: 'مختلط', child: Text('مختلط (نقدي + محفظة)')),
                    ],
                    onChanged: (v) {
                      setS(() {
                        paymentMethod = v ?? 'نقدي';
                        if (paymentMethod == 'نقدي') {
                          cashCtrl.text = order.totalAmount.toStringAsFixed(0);
                          walletCtrl.text = '0';
                        } else if (paymentMethod == 'محفظة') {
                          cashCtrl.text = '0';
                          walletCtrl.text = order.totalAmount.toStringAsFixed(0);
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (paymentMethod != 'محفظة')
                        Expanded(
                          child: TextField(
                            controller: cashCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'المحصّل نقداً'),
                          ),
                        ),
                      if (paymentMethod == 'مختلط') const SizedBox(width: 10),
                      if (paymentMethod != 'نقدي')
                        Expanded(
                          child: TextField(
                            controller: walletCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'المحصّل بالمحفظة'),
                          ),
                        ),
                    ],
                  ),
                  if (paymentMethod != 'نقدي' && _wallets.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int>(
                      value: walletId,
                      decoration: const InputDecoration(labelText: 'المحفظة'),
                      items: _wallets.map((w) => DropdownMenuItem(value: w.id, child: Text(w.name))).toList(),
                      onChanged: (v) => setS(() => walletId = v),
                    ),
                  ],
                ],
                const SizedBox(height: 10),
                TextField(controller: notesCtrl, decoration: const InputDecoration(labelText: 'ملاحظات المندوب')),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: () async {
                    final opId = 'op-${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(9999)}';
                    final isDelivered = status == 'تم التوصيل';
                    final payload = {
                      'operation_id': opId,
                      'order_id': order.id,
                      'delivery_status': status,
                      'payment_method': isDelivered ? paymentMethod : order.paymentMethod,
                      'cash_collected': isDelivered ? (double.tryParse(cashCtrl.text.trim()) ?? 0) : 0,
                      'wallet_collected': isDelivered ? (double.tryParse(walletCtrl.text.trim()) ?? 0) : 0,
                      'wallet_id': isDelivered ? walletId : null,
                      'cash_currency_id': baseCur?.id,
                      'wallet_currency_id': baseCur?.id,
                      'notes': notesCtrl.text.trim(),
                    };
                    try {
                      await ApiClient.instance.post('/driver/update-delivery', payload, pageName: 'driver');
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (mounted) showAppSnack(context, 'تم تحديث حالة التوصيل بنجاح', isSuccess: true);
                      _loadAll();
                    } catch (e) {
                      if (mounted) showAppSnack(context, e.toString(), isError: true);
                    }
                  },
                  icon: const Icon(Icons.check_circle_rounded),
                  label: const Text('تأكيد وحفظ'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final balance = asDouble(_summary['balance'] ?? _summary['account']?['balance']);
    final deliveredCount = asInt(_summary['delivered_count'] ?? _summary['delivered']);
    final pendingCount = asInt(_summary['pending_count'] ?? _orders.where((o) => o.isOperational).length);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Row(
            children: [
              Expanded(child: KpiTile(label: 'العهدة / الرصيد', value: Fmt.money(balance), icon: Icons.account_balance_wallet_rounded, color: AppColors.primary)),
              const SizedBox(width: 8),
              Expanded(child: KpiTile(label: 'تم التسليم', value: '$deliveredCount', icon: Icons.check_circle_rounded, color: AppColors.success)),
              const SizedBox(width: 8),
              Expanded(child: KpiTile(label: 'قيد التوصيل', value: '$pendingCount', icon: Icons.local_shipping_rounded, color: AppColors.warning)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'today', label: Text('اليوم')),
              ButtonSegment(value: 'week', label: Text('الأسبوع')),
              ButtonSegment(value: 'month', label: Text('الشهر')),
            ],
            selected: {_period},
            onSelectionChanged: (s) {
              setState(() => _period = s.first);
              _loadAll();
            },
          ),
        ),
        TabBar(
          controller: _tabCtrl,
          tabs: [
            Tab(text: 'طلباتي (${_orders.length})'),
            Tab(text: 'المرتجعات (${_returns.length})'),
          ],
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                  controller: _tabCtrl,
                  children: [
                    _orders.isEmpty
                        ? EmptyStateView(icon: Icons.delivery_dining_rounded, title: 'لا توجد طلبات مسندة حالياً', onRetry: _loadAll)
                        : RefreshIndicator(
                            onRefresh: _loadAll,
                            child: ListView.separated(
                              padding: const EdgeInsets.all(14),
                              itemCount: _orders.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 10),
                              itemBuilder: (_, i) {
                                final o = _orders[i];
                                return AppCard(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text('#${o.id} • ${o.customerName}',
                                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                          StatusPill(label: o.status, color: Fmt.statusColor(o.status)),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text('${o.governorate} - ${o.customerAddress}',
                                          style: const TextStyle(fontSize: 12.5, color: AppColors.lightMuted)),
                                      const SizedBox(height: 6),
                                      Text(
                                        'المبلغ: ${Fmt.money(o.totalAmount, currency: o.currencySymbol)} • ${o.paymentMethod}',
                                        style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary),
                                      ),
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          if (o.primaryPhone.isNotEmpty) ...[
                                            IconButton.outlined(
                                              tooltip: 'اتصال',
                                              onPressed: () => Fmt.callPhone(o.primaryPhone),
                                              icon: const Icon(Icons.call_rounded, size: 19),
                                            ),
                                            const SizedBox(width: 6),
                                            IconButton.outlined(
                                              tooltip: 'واتساب',
                                              onPressed: () => Fmt.openWhatsApp(o.primaryPhone),
                                              icon: const Icon(Icons.chat_rounded, color: AppColors.success, size: 19),
                                            ),
                                            const SizedBox(width: 8),
                                          ],
                                          Expanded(
                                            child: ElevatedButton.icon(
                                              onPressed: () => _openDeliveryUpdateSheet(o),
                                              icon: const Icon(Icons.task_alt_rounded, size: 18),
                                              label: const Text('تحديث التسليم'),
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

                    // Return Requests
                    _returns.isEmpty
                        ? EmptyStateView(icon: Icons.assignment_return_outlined, title: 'لا توجد طلبات مرتجع', onRetry: _loadAll)
                        : RefreshIndicator(
                            onRefresh: _loadAll,
                            child: ListView.separated(
                              padding: const EdgeInsets.all(14),
                              itemCount: _returns.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 8),
                              itemBuilder: (_, i) {
                                final r = _returns[i];
                                final rid = asInt(r['id'] ?? r['return_id']);
                                return AppCard(
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text('مرتجع #$rid • ${asStr(r['customer_name'], "عميل")}',
                                                style: const TextStyle(fontWeight: FontWeight.w800)),
                                            Text(asStr(r['reason'] ?? r['notes'], 'طلب إرجاع'),
                                                style: const TextStyle(fontSize: 12, color: AppColors.lightMuted)),
                                          ],
                                        ),
                                      ),
                                      ElevatedButton(
                                        onPressed: () async {
                                          try {
                                            await ApiClient.instance.post('/driver/confirm-return', {
                                              'return_id': rid,
                                              'operation_id': 'ret-${DateTime.now().millisecondsSinceEpoch}',
                                            });
                                            if (mounted) showAppSnack(context, 'تم تأكيد استلام المرتجع', isSuccess: true);
                                            _loadAll();
                                          } catch (e) {
                                            if (mounted) showAppSnack(context, e.toString(), isError: true);
                                          }
                                        },
                                        child: const Text('تأكيد'),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                  ],
                ),
        ),
      ],
    );
  }
}
