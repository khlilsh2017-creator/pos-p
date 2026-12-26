import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/app_theme.dart';
import '../core/formatters.dart';
import '../core/pdf_invoice_service.dart';
import '../models/models.dart';
import '../widgets/common_widgets.dart';

class RlvScreen extends StatefulWidget {
  const RlvScreen({super.key});

  @override
  State<RlvScreen> createState() => _RlvScreenState();
}

class _RlvScreenState extends State<RlvScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  List<ReservationModel> _reservations = [];
  List<VoucherModel> _vouchers = [];
  List<CustomerModel> _customers = [];
  List<CouponModel> _coupons = [];

  bool _loading = true;
  String _rsvStatus = 'all';

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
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
        ApiClient.instance.get('/online-reservations?status=$_rsvStatus', pageName: 'rlv').catchError((_) => null),
        ApiClient.instance.get('/online-vouchers?limit=120', pageName: 'rlv').catchError((_) => null),
        ApiClient.instance.get('/online-customers?limit=250', pageName: 'rlv').catchError((_) => null),
        ApiClient.instance.get('/coupons', pageName: 'rlv').catchError((_) => null),
      ]);

      final rRaw = results[0];
      final rList = rRaw is Map ? (rRaw['reservations'] ?? rRaw['data'] ?? []) : (rRaw is List ? rRaw : []);
      if (rList is List) {
        _reservations = rList.whereType<Map<String, dynamic>>().map(ReservationModel.fromJson).toList();
      }

      final vRaw = results[1];
      final vList = vRaw is List ? vRaw : (vRaw is Map ? (vRaw['vouchers'] ?? vRaw['rows'] ?? vRaw['data'] ?? []) : []);
      if (vList is List) {
        _vouchers = vList.whereType<Map<String, dynamic>>().map(VoucherModel.fromJson).toList();
      }

      final cRaw = results[2];
      final cList = cRaw is List ? cRaw : (cRaw is Map ? (cRaw['customers'] ?? cRaw['rows'] ?? cRaw['data'] ?? []) : []);
      if (cList is List) {
        _customers = cList.whereType<Map<String, dynamic>>().map(CustomerModel.fromJson).toList();
      }

      final cpRaw = results[3];
      final cpList = cpRaw is List ? cpRaw : (cpRaw is Map ? (cpRaw['coupons'] ?? cpRaw['rows'] ?? cpRaw['data'] ?? []) : []);
      if (cpList is List) {
        _coupons = cpList.whereType<Map<String, dynamic>>().map(CouponModel.fromJson).toList();
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _deliverReservation(ReservationModel rsv) async {
    bool useDeposit = true;
    String pm = 'cash';
    final nameCtrl = TextEditingController(text: rsv.customerName);
    final phoneCtrl = TextEditingController(text: rsv.customerPhone);

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('تسليم الحجز ${rsv.number}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('المتبقي بعد العربون: ${Fmt.money(rsv.remaining)}',
                  style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary)),
              const SizedBox(height: 10),
              SwitchListTile(
                value: useDeposit,
                onChanged: (v) => setD(() => useDeposit = v),
                contentPadding: EdgeInsets.zero,
                title: const Text('خصم العربون من الفاتورة', style: TextStyle(fontSize: 13)),
              ),
              DropdownButtonFormField<String>(
                    isExpanded: true,
                value: pm,
                decoration: const InputDecoration(labelText: 'طريقة تحصيل المتبقي'),
                items: const [
                  DropdownMenuItem(value: 'cash', child: Text('نقداً')),
                  DropdownMenuItem(value: 'wallet', child: Text('محفظة إلكترونية')),
                ],
                onChanged: (v) => setD(() => pm = v ?? 'cash'),
              ),
              const SizedBox(height: 8),
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'اسم المستلم')),
              const SizedBox(height: 8),
              TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'هاتف المستلم')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: () async {
                try {
                  await ApiClient.instance.post('/online-reservations/${rsv.id}/deliver', {
                    'use_deposit': useDeposit,
                    'payment_method': pm,
                    'recipient_name': nameCtrl.text.trim(),
                    'recipient_phone': phoneCtrl.text.trim(),
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) showAppSnack(context, 'تم تسليم الحجز وتحويله بنجاح', isSuccess: true);
                  _loadAll();
                } catch (e) {
                  if (mounted) showAppSnack(context, e.toString(), isError: true);
                }
              },
              child: const Text('تأكيد التسليم'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createCouponDialog() async {
    final codeCtrl = TextEditingController();
    final valCtrl = TextEditingController();
    String type = 'percent';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('إنشاء كوبون خصم جديد', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: codeCtrl, decoration: const InputDecoration(labelText: 'كود الكوبون (مثل: EID20)')),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                    isExpanded: true,
                value: type,
                decoration: const InputDecoration(labelText: 'نوع الخصم'),
                items: const [
                  DropdownMenuItem(value: 'percent', child: Text('نسبة مئوية %')),
                  DropdownMenuItem(value: 'fixed', child: Text('مبلغ ثابت')),
                ],
                onChanged: (v) => setD(() => type = v ?? 'percent'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: valCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'قيمة الخصم'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: () async {
                final code = codeCtrl.text.trim().toUpperCase();
                final val = double.tryParse(valCtrl.text.trim()) ?? 0;
                if (code.isEmpty || val <= 0) return;
                try {
                  await ApiClient.instance.post('/coupons', {
                    'code': code,
                    'title': code,
                    'discount_type': type,
                    'discount_value': val,
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) showAppSnack(context, 'تم إنشاء الكوبون $code', isSuccess: true);
                  _loadAll();
                } catch (e) {
                  if (mounted) showAppSnack(context, e.toString(), isError: true);
                }
              },
              child: const Text('إنشاء'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TabBar(
          controller: _tabCtrl,
          isScrollable: true,
          tabs: [
            Tab(text: 'الحجوزات (${_reservations.length})'),
            Tab(text: 'السندات (${_vouchers.length})'),
            Tab(text: 'العملاء (${_customers.length})'),
            Tab(text: 'الكوبونات (${_coupons.length})'),
          ],
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                  controller: _tabCtrl,
                  children: [
                    // 1. Reservations
                    RefreshIndicator(
                      onRefresh: _loadAll,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: _reservations.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final r = _reservations[i];
                          return AppCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${r.number} • ${r.customerName}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    StatusPill(
                                      label: Fmt.reservationStatusLabel(r.status),
                                      color: Fmt.statusColor(r.status),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'الإجمالي: ${Fmt.money(r.totalAmount)} • العربون: ${Fmt.money(r.depositAmount)} • المتبقي: ${Fmt.money(r.remaining)}',
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.primary),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () async {
                                        try {
                                          await PdfInvoiceService.printReservationReceipt(r);
                                        } catch (e) {
                                          if (mounted) showAppSnack(context, 'تعذر الطباعة: $e', isError: true);
                                        }
                                      },
                                      icon: const Icon(Icons.print_rounded, size: 17),
                                      label: const Text('طباعة'),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: () async {
                                        try {
                                          await PdfInvoiceService.shareReservationReceipt(r);
                                        } catch (e) {
                                          if (mounted) showAppSnack(context, 'تعذرت المشاركة: $e', isError: true);
                                        }
                                      },
                                      icon: const Icon(Icons.share_rounded, size: 17),
                                      label: const Text('مشاركة PDF'),
                                    ),
                                    if (r.status == 'pending_reserve')
                                      FilledButton.tonal(
                                        onPressed: () async {
                                          await ApiClient.instance.post('/online-reservations/${r.id}/confirm', {});
                                          _loadAll();
                                        },
                                        child: const Text('تأكيد الحجز'),
                                      ),
                                    if (r.isOpen) ...[
                                      ElevatedButton(
                                        onPressed: () => _deliverReservation(r),
                                        child: const Text('تسليم الحجز'),
                                      ),
                                      TextButton(
                                        onPressed: () async {
                                          final ok = await showConfirmDialog(
                                            context,
                                            title: 'إلغاء الحجز',
                                            message: 'هل تريد إلغاء الحجز ${r.number}؟',
                                            isDanger: true,
                                          );
                                          if (!ok) return;
                                          await ApiClient.instance.post('/online-reservations/${r.id}/cancel', {});
                                          _loadAll();
                                        },
                                        child: const Text('إلغاء', style: TextStyle(color: AppColors.danger)),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),

                    // 2. Vouchers
                    RefreshIndicator(
                      onRefresh: _loadAll,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: _vouchers.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final v = _vouchers[i];
                          return AppCard(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('${v.voucherNumber} • ${v.customerName}',
                                          style: const TextStyle(fontWeight: FontWeight.w800)),
                                      Text(
                                        '${v.paymentMethod == "wallet" ? "محفظة" : "نقداً"} • ${Fmt.dateOnly(v.createdAt)}',
                                        style: const TextStyle(fontSize: 12, color: AppColors.lightMuted),
                                      ),
                                      if (v.note.isNotEmpty)
                                        Text(v.note, style: const TextStyle(fontSize: 12, color: AppColors.lightMuted)),
                                    ],
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    StatusPill(label: Fmt.money(v.amount), color: AppColors.success),
                                    IconButton(
                                      tooltip: 'طباعة السند PDF',
                                      icon: const Icon(Icons.print_rounded, size: 19, color: AppColors.primary),
                                      onPressed: () async {
                                        try {
                                          await PdfInvoiceService.printVoucherReceipt(v);
                                        } catch (e) {
                                          if (mounted) showAppSnack(context, 'تعذر الطباعة: $e', isError: true);
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),

                    // 3. Loyalty Customers
                    RefreshIndicator(
                      onRefresh: _loadAll,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: _customers.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final c = _customers[i];
                          return AppCard(
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(c.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                                      Text('${c.phone} • ${c.governorate}',
                                          style: const TextStyle(fontSize: 12, color: AppColors.lightMuted)),
                                    ],
                                  ),
                                ),
                                StatusPill(
                                  label: '${c.loyaltyPoints} نقطة',
                                  color: AppColors.purple,
                                  icon: Icons.stars_rounded,
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),

                    // 4. Coupons
                    RefreshIndicator(
                      onRefresh: _loadAll,
                      child: ListView(
                        padding: const EdgeInsets.all(14),
                        children: [
                          ElevatedButton.icon(
                            onPressed: _createCouponDialog,
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('إنشاء كوبون خصم جديد'),
                          ),
                          const SizedBox(height: 12),
                          ..._coupons.map((cp) => AppCard(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(cp.code, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                        Text(
                                          cp.discountType == 'percent'
                                              ? 'خصم ${Fmt.number(cp.discountValue)}%'
                                              : 'خصم ${Fmt.money(cp.discountValue)}',
                                          style: const TextStyle(fontSize: 12.5, color: AppColors.primary, fontWeight: FontWeight.w700),
                                        ),
                                      ],
                                    ),
                                    StatusPill(
                                      label: cp.isActive ? 'فعّال' : 'متوقف',
                                      color: cp.isActive ? AppColors.success : AppColors.danger,
                                    ),
                                  ],
                                ),
                              )),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}
