import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/app_theme.dart';
import '../core/formatters.dart';
import '../models/models.dart';
import '../widgets/common_widgets.dart';

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  final _searchCtrl = TextEditingController();

  List<ProductModel> _products = [];
  List<CategoryModel> _categories = [];
  List<Map<String, dynamic>> _pending = [];
  bool _loading = true;
  String _stockFilter = 'all';
  int? _catFilter;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        ApiClient.instance.get('/products?page=1&limit=300', pageName: 'products').catchError((_) => null),
        ApiClient.instance.get('/categories?flat=1', pageName: 'products').catchError((_) => null),
        ApiClient.instance.get('/api/pending-products', pageName: 'products').catchError((_) => null),
      ]);

      final pRaw = results[0];
      if (pRaw is Map && pRaw['products'] is List) {
        _products = (pRaw['products'] as List)
            .whereType<Map<String, dynamic>>()
            .map(ProductModel.fromJson)
            .toList();
      }

      final cRaw = results[1];
      final cList = cRaw is List ? cRaw : (cRaw is Map ? (cRaw['categories'] ?? cRaw['data'] ?? []) : []);
      if (cList is List) {
        _categories = cList.whereType<Map<String, dynamic>>().map(CategoryModel.fromJson).toList();
      }

      final pendRaw = results[2];
      final pendList = pendRaw is List
          ? pendRaw
          : (pendRaw is Map ? (pendRaw['products'] ?? pendRaw['pending'] ?? pendRaw['data'] ?? []) : []);
      if (pendList is List) {
        _pending = pendList.whereType<Map<String, dynamic>>().toList();
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<ProductModel> get _filteredProducts {
    final q = _searchCtrl.text.trim().toLowerCase();
    return _products.where((p) {
      if (_catFilter != null && p.categoryId != _catFilter) return false;
      if (_stockFilter == 'low' && (p.stock > 5 || p.stock <= 0)) return false;
      if (_stockFilter == 'out' && p.stock > 0) return false;
      if (_stockFilter == 'archived' && !p.isArchived) return false;
      if (_stockFilter != 'archived' && p.isArchived) return false;
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.sku.toLowerCase().contains(q) ||
          p.barcode.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _openProductEditor([ProductModel? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final priceCtrl = TextEditingController(text: existing != null ? existing.price.toStringAsFixed(0) : '');
    final costCtrl = TextEditingController(text: existing != null ? existing.cost.toStringAsFixed(0) : '0');
    final skuCtrl = TextEditingController(text: existing?.sku ?? '');
    final barcodeCtrl = TextEditingController(text: existing?.barcode ?? '');
    final initQtyCtrl = TextEditingController(text: '0');
    int? catId = existing?.categoryId;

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
                Text(existing == null ? 'إضافة منتج جديد' : 'تعديل: ${existing.name}',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'اسم المنتج *')),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: priceCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'سعر البيع *'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: costCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'سعر التكلفة'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(controller: skuCtrl, decoration: const InputDecoration(labelText: 'SKU')),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () async {
                        try {
                          final res = await ApiClient.instance.get('/products/generate-sku');
                          if (res is Map && res['sku'] != null) {
                            setS(() => skuCtrl.text = res['sku'].toString());
                          }
                        } catch (_) {}
                      },
                      child: const Text('توليد'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: barcodeCtrl,
                  decoration: InputDecoration(
                    labelText: 'الباركود',
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      onPressed: () async {
                        final code = await scanBarcodeDialog(ctx);
                        if (code != null) setS(() => barcodeCtrl.text = code);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (_categories.isNotEmpty)
                  DropdownButtonFormField<int?>(
                    isExpanded: true,
                    value: _categories.any((c) => c.id == catId) ? catId : null,
                    decoration: const InputDecoration(labelText: 'القسم'),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('بدون قسم')),
                      ..._categories.map((c) => DropdownMenuItem<int?>(value: c.id, child: Text(c.name))),
                    ],
                    onChanged: (v) => setS(() => catId = v),
                  ),
                if (existing == null) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: initQtyCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'الكمية الابتدائية في المخزون'),
                  ),
                ],
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: () async {
                    final name = nameCtrl.text.trim();
                    final price = double.tryParse(priceCtrl.text.trim()) ?? 0;
                    if (name.isEmpty || price <= 0) {
                      showAppSnack(ctx, 'أدخل اسم المنتج وسعر البيع', isError: true);
                      return;
                    }
                    final body = {
                      'name': name,
                      'price': price,
                      'cost': double.tryParse(costCtrl.text.trim()) ?? 0,
                      'sku': skuCtrl.text.trim(),
                      'barcode': barcodeCtrl.text.trim(),
                      'category_id': catId,
                    };
                    try {
                      if (existing == null) {
                        final res = await ApiClient.instance.post('/products', body);
                        final newId = res is Map ? asInt(res['id']) : 0;
                        final qty = double.tryParse(initQtyCtrl.text.trim()) ?? 0;
                        if (newId > 0 && qty > 0) {
                          await ApiClient.instance.post('/inventory/adjust', {
                            'adjustment_date': DateTime.now().toIso8601String().substring(0, 10),
                            'items': [
                              {'product_id': newId, 'new_quantity': qty}
                            ],
                            'note': 'كمية ابتدائية عند إنشاء المنتج: $name',
                          });
                        }
                      } else {
                        await ApiClient.instance.put('/products/${existing.id}', body);
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (mounted) showAppSnack(context, 'تم حفظ المنتج بنجاح', isSuccess: true);
                      _loadAll();
                    } catch (e) {
                      if (mounted) showAppSnack(context, e.toString(), isError: true);
                    }
                  },
                  icon: const Icon(Icons.save_rounded),
                  label: const Text('حفظ المنتج'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openStockAdjustDialog(ProductModel p) async {
    final qtyCtrl = TextEditingController(text: p.stock.toStringAsFixed(0));
    final noteCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('تسوية مخزون: ${p.name}', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('الرصيد الحالي: ${Fmt.number(p.stock)}', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            TextField(
              controller: qtyCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'الكمية الجديدة الفعلية'),
            ),
            const SizedBox(height: 10),
            TextField(controller: noteCtrl, decoration: const InputDecoration(labelText: 'سبب التسوية')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () async {
              final newQty = double.tryParse(qtyCtrl.text.trim());
              if (newQty == null) return;
              try {
                await ApiClient.instance.post('/inventory/adjust', {
                  'adjustment_date': DateTime.now().toIso8601String().substring(0, 10),
                  'items': [
                    {'product_id': p.id, 'new_quantity': newQty}
                  ],
                  'note': noteCtrl.text.trim().isNotEmpty ? noteCtrl.text.trim() : 'تسوية مخزون من الجوال',
                });
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) showAppSnack(context, 'تم تحديث المخزون بنجاح', isSuccess: true);
                _loadAll();
              } catch (e) {
                if (mounted) showAppSnack(context, e.toString(), isError: true);
              }
            },
            child: const Text('تحديث المخزون'),
          ),
        ],
      ),
    );
  }

  Future<void> _showMovements(ProductModel p) async {
    try {
      final res = await ApiClient.instance.get('/products/${p.id}/stock-movements?limit=15');
      final raw = res is List ? res : (res is Map ? (res['movements'] ?? res['data'] ?? []) : []);
      final list = raw is List ? raw.whereType<Map<String, dynamic>>().toList() : <Map<String, dynamic>>[];
      if (!mounted) return;
      await showModalBottomSheet(
        context: context,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
        builder: (_) => Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('آخر حركات المخزون — ${p.name}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              if (list.isEmpty)
                const Padding(padding: EdgeInsets.all(20), child: Text('لا توجد حركات مسجلة', textAlign: TextAlign.center))
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final m = list[i];
                      final qty = asDouble(m['quantity'] ?? m['change'] ?? m['qty']);
                      return ListTile(
                        dense: true,
                        title: Text(asStr(m['reason'] ?? m['type'] ?? m['note'], 'حركة مخزون'),
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(Fmt.dateTime(asStr(m['created_at']))),
                        trailing: StatusPill(
                          label: '${qty >= 0 ? "+" : ""}${Fmt.number(qty)}',
                          color: qty >= 0 ? AppColors.success : AppColors.danger,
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

  Future<void> _addCategoryDialog() async {
    final ctrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('إضافة قسم جديد', style: TextStyle(fontWeight: FontWeight.w800)),
        content: TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'اسم القسم')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () async {
              if (ctrl.text.trim().isEmpty) return;
              try {
                await ApiClient.instance.post('/categories', {'name': ctrl.text.trim()});
                if (ctx.mounted) Navigator.pop(ctx);
                _loadAll();
              } catch (e) {
                if (mounted) showAppSnack(context, e.toString(), isError: true);
              }
            },
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lowCount = _products.where((p) => !p.isArchived && p.stock > 0 && p.stock <= 5).length;
    final outCount = _products.where((p) => !p.isArchived && p.stock <= 0).length;

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openProductEditor(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('منتج جديد'),
      ),
      body: Column(
        children: [
          TabBar(
            controller: _tabCtrl,
            tabs: [
              Tab(text: 'المنتجات (${_products.length})'),
              Tab(text: 'الأقسام (${_categories.length})'),
              Tab(text: 'معلقة (${_pending.length})'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabCtrl,
              children: [
                // Tab 1: Products
                Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                      child: Row(
                        children: [
                          Expanded(child: KpiTile(label: 'الإجمالي', value: '${_products.length}', icon: Icons.inventory_2_rounded, color: AppColors.primary)),
                          const SizedBox(width: 8),
                          Expanded(child: KpiTile(label: 'منخفض', value: '$lowCount', icon: Icons.warning_amber_rounded, color: AppColors.warning)),
                          const SizedBox(width: 8),
                          Expanded(child: KpiTile(label: 'نفد / سالب', value: '$outCount', icon: Icons.error_outline_rounded, color: AppColors.danger)),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'بحث بالاسم أو SKU أو الباركود...',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.qr_code_scanner_rounded, color: AppColors.primary),
                            onPressed: () async {
                              final code = await scanBarcodeDialog(context);
                              if (code != null) setState(() => _searchCtrl.text = code);
                            },
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 42,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        children: [
                          _filterChip('الكل', 'all'),
                          _filterChip('منخفض المخزون', 'low'),
                          _filterChip('نفد / سالب', 'out'),
                          _filterChip('مؤرشف', 'archived'),
                        ],
                      ),
                    ),
                    Expanded(
                      child: _loading
                          ? const Center(child: CircularProgressIndicator())
                          : RefreshIndicator(
                              onRefresh: _loadAll,
                              child: ListView.separated(
                                padding: const EdgeInsets.fromLTRB(14, 8, 14, 88),
                                itemCount: _filteredProducts.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 8),
                                itemBuilder: (_, i) {
                                  final p = _filteredProducts[i];
                                  return AppCard(
                                    onTap: () => _openProductEditor(p),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(p.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                                              const SizedBox(height: 3),
                                              Text(
                                                '${Fmt.money(p.price)}${p.sku.isNotEmpty ? " • ${p.sku}" : ""}',
                                                style: const TextStyle(fontSize: 12.5, color: AppColors.primary, fontWeight: FontWeight.w700),
                                              ),
                                            ],
                                          ),
                                        ),
                                        StatusPill(
                                          label: 'المخزون: ${Fmt.number(p.stock)}',
                                          color: p.stock <= 0
                                              ? AppColors.danger
                                              : (p.stock <= 5 ? AppColors.warning : AppColors.success),
                                        ),
                                        PopupMenuButton<String>(
                                          onSelected: (act) {
                                            if (act == 'adjust') _openStockAdjustDialog(p);
                                            if (act == 'moves') _showMovements(p);
                                            if (act == 'edit') _openProductEditor(p);
                                          },
                                          itemBuilder: (_) => const [
                                            PopupMenuItem(value: 'adjust', child: Text('تسوية المخزون')),
                                            PopupMenuItem(value: 'moves', child: Text('سجل الحركات')),
                                            PopupMenuItem(value: 'edit', child: Text('تعديل المنتج')),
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
                ),

                // Tab 2: Categories
                RefreshIndicator(
                  onRefresh: _loadAll,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 88),
                    children: [
                      OutlinedButton.icon(
                        onPressed: _addCategoryDialog,
                        icon: const Icon(Icons.create_new_folder_outlined),
                        label: const Text('إضافة قسم جديد'),
                      ),
                      const SizedBox(height: 10),
                      ..._categories.map((c) => AppCard(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800))),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
                                  onPressed: () async {
                                    final ok = await showConfirmDialog(
                                      context,
                                      title: 'حذف القسم',
                                      message: 'هل تريد حذف القسم "${c.name}"؟',
                                      confirmLabel: 'حذف',
                                      isDanger: true,
                                    );
                                    if (!ok) return;
                                    try {
                                      await ApiClient.instance.delete('/categories/${c.id}');
                                      _loadAll();
                                    } catch (e) {
                                      if (mounted) showAppSnack(context, e.toString(), isError: true);
                                    }
                                  },
                                ),
                              ],
                            ),
                          )),
                    ],
                  ),
                ),

                // Tab 3: Pending products
                _pending.isEmpty
                    ? EmptyStateView(
                        icon: Icons.check_circle_outline_rounded,
                        title: 'لا توجد منتجات معلقة',
                        onRetry: _loadAll,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: _pending.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final item = _pending[i];
                          return AppCard(
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(asStr(item['name'], 'منتج معلق'), style: const TextStyle(fontWeight: FontWeight.w800)),
                                      Text(Fmt.money(asDouble(item['price'])), style: const TextStyle(color: AppColors.primary)),
                                    ],
                                  ),
                                ),
                                TextButton(
                                  onPressed: () async {
                                    try {
                                      await ApiClient.instance.post('/api/skip-pending-product', {'id': item['id']});
                                      _loadAll();
                                    } catch (e) {
                                      if (mounted) showAppSnack(context, e.toString(), isError: true);
                                    }
                                  },
                                  child: const Text('تخطي'),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String label, String key) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: _stockFilter == key,
        onSelected: (_) => setState(() => _stockFilter = key),
      ),
    );
  }
}
