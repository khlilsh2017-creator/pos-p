import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/app_theme.dart';
import '../core/formatters.dart';
import '../models/models.dart';
import '../widgets/common_widgets.dart';

class PrepScreen extends StatefulWidget {
  const PrepScreen({super.key});

  @override
  State<PrepScreen> createState() => _PrepScreenState();
}

class _PrepScreenState extends State<PrepScreen> {
  List<OrderModel> _orders = [];
  bool _loading = true;
  String _range = 'today';
  final Map<int, Map<String, bool>> _prepMaps = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      String dateQuery = '';
      final now = DateTime.now();
      String fmtDate(DateTime d) =>
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

      if (_range == 'today') {
        final d = fmtDate(now);
        dateQuery = '&date_from=$d&date_to=$d';
      } else if (_range == '3days') {
        dateQuery = '&date_from=${fmtDate(now.subtract(const Duration(days: 3)))}&date_to=${fmtDate(now)}';
      }

      final res = await ApiClient.instance.get('/online-orders?limit=50&include_items=1$dateQuery', pageName: 'prep');
      final rawList = (res is Map ? (res['orders'] ?? res['data'] ?? []) : []);
      if (rawList is List && mounted) {
        final list = rawList
            .whereType<Map<String, dynamic>>()
            .map(OrderModel.fromJson)
            .where((o) => !o.isDelivered && !o.isReopenable)
            .toList();
        for (final o in list) {
          _prepMaps[o.id] = Map<String, bool>.from(o.preparedItems);
        }
        setState(() => _orders = list);
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleItem(OrderModel order, int itemIndex) async {
    final map = _prepMaps.putIfAbsent(order.id, () => {});
    final key = '$itemIndex';
    setState(() {
      map[key] = !(map[key] ?? false);
    });
    try {
      await ApiClient.instance.post('/online-orders/update-status', {
        'order_id': order.id,
        'prepared_items': map,
      }, pageName: 'prep');
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    }
  }

  Future<void> _markReady(OrderModel order) async {
    final map = _prepMaps.putIfAbsent(order.id, () => {});
    for (var i = 0; i < order.items.length; i++) {
      map['$i'] = true;
    }
    try {
      await ApiClient.instance.post('/online-orders/update-status', {
        'order_id': order.id,
        'prepared_items': map,
        'prep_status': 'ready',
        'new_status': 'جاهز للتوصيل',
      }, pageName: 'prep');
      if (mounted) showAppSnack(context, 'تم تأكيد جاهزية الطلب #${order.id} للتوصيل', isSuccess: true);
      _load();
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'today', label: Text('اليوم')),
              ButtonSegment(value: '3days', label: Text('آخر 3 أيام')),
              ButtonSegment(value: 'all', label: Text('الكل')),
            ],
            selected: {_range},
            onSelectionChanged: (s) {
              setState(() => _range = s.first);
              _load();
            },
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _orders.isEmpty
                  ? EmptyStateView(
                      icon: Icons.inventory_2_outlined,
                      title: 'لا توجد طلبات للتجهيز',
                      subtitle: 'جميع الطلبات في هذه الفترة جاهزة أو مُسلّمة',
                      onRetry: _load,
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: _orders.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (_, idx) {
                          final o = _orders[idx];
                          final map = _prepMaps[o.id] ?? {};
                          final totalItems = o.items.length;
                          final checked = o.items.asMap().keys.where((k) => map['$k'] == true).length;
                          final progress = totalItems > 0 ? checked / totalItems : 0.0;
                          final isReady = o.status == 'جاهز للتوصيل' || o.prepStatus == 'ready';

                          return AppCard(
                            borderColor: isReady ? AppColors.success : null,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '#${o.id} • ${o.customerName}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    StatusPill(
                                      label: 'مُجهز $checked من $totalItems',
                                      color: progress >= 1.0 ? AppColors.success : AppColors.warning,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: LinearProgressIndicator(
                                    value: progress,
                                    minHeight: 7,
                                    color: progress >= 1.0 ? AppColors.success : AppColors.warning,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                ...List.generate(o.items.length, (i) {
                                  final it = o.items[i];
                                  final done = map['$i'] == true;
                                  return CheckboxListTile(
                                    value: done,
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    controlAffinity: ListTileControlAffinity.leading,
                                    title: Text(
                                      it.variantLabel.isNotEmpty
                                          ? '${it.productName} (${it.variantLabel})'
                                          : it.productName,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                        decoration: done ? TextDecoration.lineThrough : null,
                                      ),
                                    ),
                                    subtitle: Text('الكمية: ${Fmt.number(it.quantity)}${it.notes.isNotEmpty ? " • ${it.notes}" : ""}'),
                                    onChanged: (_) => _toggleItem(o, i),
                                  );
                                }),
                                const SizedBox(height: 8),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: isReady ? AppColors.success : AppColors.primary,
                                  ),
                                  onPressed: () => _markReady(o),
                                  icon: Icon(isReady ? Icons.verified_rounded : Icons.check_box_rounded),
                                  label: Text(isReady ? 'تم التجهيز — جاهز للتوصيل' : 'تأكيد اكتمال التجهيز والتغليف'),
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
}
