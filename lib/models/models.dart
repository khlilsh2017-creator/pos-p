import 'dart:convert';
import '../core/formatters.dart';

class UserModel {
  final int id;
  final String username;
  final String name;
  final String role;
  final int? driverId;
  final List<String> permissions;

  const UserModel({
    required this.id,
    required this.username,
    required this.name,
    required this.role,
    this.driverId,
    this.permissions = const [],
  });

  bool get isDriver =>
      role.toLowerCase().contains('driver') ||
      role.contains('مندوب') ||
      (driverId != null && driverId! > 0 && !isAdmin);

  bool get isAdmin =>
      role.toLowerCase() == 'admin' ||
      role.toLowerCase() == 'superadmin' ||
      role.contains('مدير');

  bool can(String perm) {
    if (isAdmin || permissions.isEmpty) return true;
    return permissions.contains(perm) || permissions.contains('*');
  }

  factory UserModel.fromJson(Map<String, dynamic> j) {
    final rawPerms = j['permissions'];
    final perms = <String>[];
    if (rawPerms is List) {
      for (final p in rawPerms) {
        perms.add(p.toString());
      }
    }
    final dId = j['driver_id'] != null ? asInt(j['driver_id']) : null;
    return UserModel(
      id: asInt(j['id']),
      username: asStr(j['username']),
      name: asStr(j['name'], asStr(j['username'], 'مستخدم POS')),
      role: asStr(j['role'], 'موظف'),
      driverId: dId,
      permissions: perms,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'name': name,
        'role': role,
        'driver_id': driverId,
        'permissions': permissions,
      };
}

class SavedAccount {
  final String username;
  final String password;
  final String name;
  final String role;

  const SavedAccount({
    required this.username,
    required this.password,
    required this.name,
    required this.role,
  });

  factory SavedAccount.fromJson(Map<String, dynamic> j) => SavedAccount(
        username: asStr(j['username']),
        password: asStr(j['password']),
        name: asStr(j['name'], asStr(j['username'])),
        role: asStr(j['role'], 'موظف'),
      );

  Map<String, dynamic> toJson() => {
        'username': username,
        'password': password,
        'name': name,
        'role': role,
      };
}

class CurrencyModel {
  final int id;
  final String name;
  final String code;
  final String symbol;
  final double exchangeRate;
  final bool isBase;

  const CurrencyModel({
    required this.id,
    required this.name,
    required this.code,
    required this.symbol,
    required this.exchangeRate,
    required this.isBase,
  });

  factory CurrencyModel.fromJson(Map<String, dynamic> j) => CurrencyModel(
        id: asInt(j['id']),
        name: asStr(j['name'], 'ريال يمني'),
        code: asStr(j['code'], 'YER'),
        symbol: asStr(j['symbol'], asStr(j['code'], 'ر.ي')),
        exchangeRate: asDouble(j['exchange_rate'], 1.0),
        isBase: asBool(j['is_base']),
      );
}

class WalletModel {
  final int id;
  final String name;
  final int? currencyId;
  final double balance;

  const WalletModel({
    required this.id,
    required this.name,
    this.currencyId,
    required this.balance,
  });

  factory WalletModel.fromJson(Map<String, dynamic> j) => WalletModel(
        id: asInt(j['id']),
        name: asStr(j['name'], 'محفظة'),
        currencyId: j['currency_id'] != null ? asInt(j['currency_id']) : null,
        balance: asDouble(j['balance']),
      );
}

class DriverModel {
  final int id;
  final String name;
  final String phone;
  final double balance;
  final int pendingCount;
  final double pendingTotal;
  final int deliveredCount;
  final int failedCount;
  final bool isActive;

  const DriverModel({
    required this.id,
    required this.name,
    required this.phone,
    this.balance = 0,
    this.pendingCount = 0,
    this.pendingTotal = 0,
    this.deliveredCount = 0,
    this.failedCount = 0,
    this.isActive = true,
  });

  factory DriverModel.fromJson(Map<String, dynamic> j) => DriverModel(
        id: asInt(j['id'] ?? j['driver_id']),
        name: asStr(j['name'] ?? j['driver_name'], 'مندوب'),
        phone: asStr(j['phone'] ?? j['driver_phone']),
        balance: asDouble(j['balance'] ?? j['current_balance']),
        pendingCount: asInt(j['pending_count'] ?? j['unreceived_count']),
        pendingTotal: asDouble(j['pending_total'] ?? j['unreceived_total']),
        deliveredCount: asInt(j['delivered_count']),
        failedCount: asInt(j['failed_count']),
        isActive: j['is_active'] == null ? true : asBool(j['is_active']),
      );
}

class CategoryModel {
  final int id;
  final String name;
  final int? parentId;

  const CategoryModel({required this.id, required this.name, this.parentId});

  factory CategoryModel.fromJson(Map<String, dynamic> j) => CategoryModel(
        id: asInt(j['id']),
        name: asStr(j['name'], 'قسم'),
        parentId: j['parent_id'] != null ? asInt(j['parent_id']) : null,
      );
}

class ProductVariantModel {
  final int id;
  final String label;
  final double price;
  final double stock;
  final String sku;

  const ProductVariantModel({
    required this.id,
    required this.label,
    required this.price,
    required this.stock,
    required this.sku,
  });

  factory ProductVariantModel.fromJson(Map<String, dynamic> j) => ProductVariantModel(
        id: asInt(j['id']),
        label: asStr(j['label'] ?? j['name'] ?? j['variant_name'], 'موديل'),
        price: asDouble(j['price'] ?? j['sale_price']),
        stock: asDouble(j['stock'] ?? j['quantity']),
        sku: asStr(j['sku']),
      );
}

class ProductModel {
  final int id;
  final String name;
  final String sku;
  final String barcode;
  final double price;
  final double cost;
  final double stock;
  final int? categoryId;
  final String categoryName;
  final String imageUrl;
  final bool isArchived;
  final bool isInventoried;
  final bool isVerified;
  final bool isBundle;
  final bool hasVariants;

  const ProductModel({
    required this.id,
    required this.name,
    this.sku = '',
    this.barcode = '',
    required this.price,
    this.cost = 0,
    this.stock = 0,
    this.categoryId,
    this.categoryName = '',
    this.imageUrl = '',
    this.isArchived = false,
    this.isInventoried = false,
    this.isVerified = false,
    this.isBundle = false,
    this.hasVariants = false,
  });

  static bool _parseInventoried(Map<String, dynamic> j) {
    final flags = [
      j['is_inventoried'],
      j['is_audited'],
      j['is_counted'],
      j['is_stock_checked'],
      j['is_inventory_checked'],
      j['is_majrood'],
      j['inventoried'],
      j['audited'],
    ];
    if (flags.any((v) => asBool(v))) return true;
    final st = asStr(j['inventory_status'] ?? j['audit_status']).trim().toLowerCase();
    return const ['inventoried', 'audited', 'counted', 'checked', 'مجرود', 'تم الجرد'].contains(st);
  }

  static bool _parseVerified(Map<String, dynamic> j) {
    final flags = [
      j['is_verified'],
      j['verified'],
      j['inventory_verified'],
      j['is_documented'],
      j['documented'],
      j['is_confirmed'],
      j['is_synced'],
      j['store_verified'],
    ];
    if (flags.any((v) => asBool(v))) return true;
    final st = asStr(j['verification_status'] ?? j['doc_status']).trim().toLowerCase();
    return const ['verified', 'documented', 'confirmed', 'موثق', 'تم التوثيق'].contains(st);
  }

  factory ProductModel.fromJson(Map<String, dynamic> j) {
    final bundle = asBool(j['is_bundle']);
    final rawStock = bundle
        ? (j['available_bundle_qty'] ?? j['stock_quantity'] ?? j['stock'] ?? j['quantity'])
        : (j['stock_quantity'] ?? j['stock'] ?? j['quantity']);
    return ProductModel(
      id: asInt(j['id']),
      name: asStr(j['name'], 'منتج'),
      sku: asStr(j['sku'] ?? j['product_code']),
      barcode: asStr(j['barcode']),
      price: asDouble(j['price'] ?? j['sale_price']),
      cost: asDouble(j['cost'] ?? j['cost_price']),
      stock: asDouble(rawStock),
      categoryId: j['category_id'] != null ? asInt(j['category_id']) : null,
      categoryName: asStr(j['category_name']),
      imageUrl: asStr(j['image_url'] ?? j['image']),
      isArchived: asBool(j['is_archived']),
      isInventoried: _parseInventoried(j),
      isVerified: _parseVerified(j),
      isBundle: bundle,
      hasVariants: asBool(j['has_variants']) || asInt(j['variants_count']) > 0,
    );
  }
}

class OrderItemModel {
  final int? productId;
  final String productName;
  final double quantity;
  final double unitPrice;
  final double discount;
  final String notes;
  final int? variantId;
  final String variantLabel;
  final String saleMode;

  const OrderItemModel({
    this.productId,
    required this.productName,
    required this.quantity,
    required this.unitPrice,
    this.discount = 0,
    this.notes = '',
    this.variantId,
    this.variantLabel = '',
    this.saleMode = 'size',
  });

  double get grossTotal => quantity * unitPrice;
  double get lineTotal => ((quantity * unitPrice) - discount).clamp(0, double.infinity);
  bool get hasDiscount => discount > 0;
  double get netUnitPrice => quantity > 0 ? (lineTotal / quantity) : unitPrice;

  OrderItemModel copyWith({
    int? productId,
    String? productName,
    double? quantity,
    double? unitPrice,
    double? discount,
    String? notes,
    int? variantId,
    String? variantLabel,
    String? saleMode,
  }) =>
      OrderItemModel(
        productId: productId ?? this.productId,
        productName: productName ?? this.productName,
        quantity: quantity ?? this.quantity,
        unitPrice: unitPrice ?? this.unitPrice,
        discount: discount ?? this.discount,
        notes: notes ?? this.notes,
        variantId: variantId ?? this.variantId,
        variantLabel: variantLabel ?? this.variantLabel,
        saleMode: saleMode ?? this.saleMode,
      );

  factory OrderItemModel.fromJson(Map<String, dynamic> j) => OrderItemModel(
        productId: j['product_id'] != null ? asInt(j['product_id']) : null,
        productName: asStr(j['product_name'] ?? j['name'], 'صنف'),
        quantity: asDouble(j['quantity'], 1),
        unitPrice: asDouble(j['unit_price'] ?? j['price']),
        discount: asDouble(j['discount']),
        notes: asStr(j['notes']),
        variantId: j['variant_id'] != null ? asInt(j['variant_id']) : null,
        variantLabel: asStr(j['variant_label']),
        saleMode: asStr(j['sale_mode'], 'size'),
      );

  Map<String, dynamic> toPayload() => {
        'product_id': productId,
        'product_name': productName,
        'quantity': quantity,
        'unit_price': unitPrice,
        'discount': discount,
        'notes': notes,
        'variant_id': variantId,
        'variant_label': variantLabel,
        'sale_mode': saleMode,
      };
}

class OrderModel {
  final int id;
  final String invoiceNumber;
  final String customerName;
  final List<String> customerPhones;
  final String customerAddress;
  final String governorate;
  final String deliveryType;
  final double deliveryFee;
  final String deliveryFeePayment;
  final String paymentMethod;
  final double totalAmount;
  final double discountAmount;
  final String status;
  final String prepStatus;
  final Map<String, bool> preparedItems;
  final int? driverId;
  final String driverName;
  final String notes;
  final String createdAt;
  final List<OrderItemModel> items;
  final List<String> orderImages;
  final double cashCollected;
  final double walletCollected;
  final String currencySymbol;

  const OrderModel({
    required this.id,
    this.invoiceNumber = '',
    required this.customerName,
    this.customerPhones = const [],
    this.customerAddress = '',
    this.governorate = 'صنعاء',
    this.deliveryType = 'داخل صنعاء',
    this.deliveryFee = 0,
    this.deliveryFeePayment = 'عند الاستلام',
    this.paymentMethod = 'عند الاستلام',
    required this.totalAmount,
    this.discountAmount = 0,
    required this.status,
    this.prepStatus = '',
    this.preparedItems = const {},
    this.driverId,
    this.driverName = '',
    this.notes = '',
    this.createdAt = '',
    this.items = const [],
    this.orderImages = const [],
    this.cashCollected = 0,
    this.walletCollected = 0,
    this.currencySymbol = 'ر.ي',
  });

  String get primaryPhone => customerPhones.isNotEmpty ? customerPhones.first : '';
  double get itemsGrossSubtotal => items.fold(0.0, (s, it) => s + it.grossTotal);
  double get itemsDiscountTotal => items.fold(0.0, (s, it) => s + it.discount);
  double get itemsNetSubtotal => items.fold(0.0, (s, it) => s + it.lineTotal);

  static const Set<String> operationalStatuses = {
    'pending',
    'جديد',
    'مدفوع مسبقاً',
    'مُسند لمندوب',
    'قيد التوصيل',
    'جاهز للتوصيل',
  };

  static const Set<String> reopenableStatuses = {
    'ملغي',
    'فشل التسليم',
    'فشل',
    'failed',
    'failed_delivery',
    'delivery_failed',
  };

  static const Set<String> deliveredStatuses = {
    'تم التسليم',
    'تم التوصيل',
    'delivered',
  };

  bool get isOperational => operationalStatuses.contains(status.trim());
  bool get isReopenable => reopenableStatuses.contains(status.trim());
  bool get isDelivered => deliveredStatuses.contains(status.trim());

  factory OrderModel.fromJson(Map<String, dynamic> j) {
    final phones = <String>[];
    final rawPhones = j['customer_phones'] ?? j['phones'];
    if (rawPhones is List) {
      for (final p in rawPhones) {
        final s = p.toString().trim();
        if (s.isNotEmpty) phones.add(s);
      }
    } else if (rawPhones is String && rawPhones.trim().isNotEmpty) {
      for (final p in rawPhones.split(RegExp(r'[,،\s]+'))) {
        if (p.trim().isNotEmpty) phones.add(p.trim());
      }
    }
    final singlePhone = asStr(j['customer_phone'] ?? j['phone']).trim();
    if (singlePhone.isNotEmpty && !phones.contains(singlePhone)) {
      phones.insert(0, singlePhone);
    }

    final parsedItems = <OrderItemModel>[];
    if (j['items'] is List) {
      for (final it in j['items'] as List) {
        if (it is Map<String, dynamic>) {
          parsedItems.add(OrderItemModel.fromJson(it));
        }
      }
    }

    final prepMap = <String, bool>{};
    if (j['prepared_items'] is Map) {
      (j['prepared_items'] as Map).forEach((k, v) {
        prepMap[k.toString()] = asBool(v);
      });
    }

    final parsedImages = <String>[];
    final rawImgs = j['order_images'];
    if (rawImgs is List) {
      for (final img in rawImgs) {
        final s = img.toString().trim();
        if (s.isNotEmpty) parsedImages.add(s);
      }
    } else if (rawImgs is String && rawImgs.trim().startsWith('[')) {
      try {
        final dec = jsonDecode(rawImgs);
        if (dec is List) {
          for (final img in dec) {
            final s = img.toString().trim();
            if (s.isNotEmpty) parsedImages.add(s);
          }
        }
      } catch (_) {}
    }

    return OrderModel(
      id: asInt(j['id'] ?? j['order_id']),
      invoiceNumber: asStr(j['invoice_number']),
      customerName: asStr(j['customer_name'], 'عميل عام'),
      customerPhones: phones,
      customerAddress: asStr(j['customer_address'] ?? j['address']),
      governorate: asStr(j['governorate'], 'صنعاء'),
      deliveryType: asStr(j['delivery_type'], 'داخل صنعاء'),
      deliveryFee: asDouble(j['delivery_fee']),
      deliveryFeePayment: asStr(j['delivery_fee_payment'], 'عند الاستلام'),
      paymentMethod: asStr(j['payment_method'], 'عند الاستلام'),
      totalAmount: asDouble(j['total_amount'] ?? j['total']),
      discountAmount: asDouble(j['discount_amount'] ?? j['discount']),
      status: asStr(j['status'], 'جديد'),
      prepStatus: asStr(j['prep_status']),
      preparedItems: prepMap,
      driverId: j['driver_id'] != null ? asInt(j['driver_id']) : null,
      driverName: asStr(j['driver_name']),
      notes: asStr(j['notes']),
      createdAt: asStr(j['created_at'] ?? j['order_date']),
      items: parsedItems,
      orderImages: parsedImages,
      cashCollected: asDouble(j['cash_collected']),
      walletCollected: asDouble(j['wallet_collected']),
      currencySymbol: asStr(j['currency_symbol'], 'ر.ي'),
    );
  }
}

class ReservationModel {
  final int id;
  final String number;
  final int? onlineCustomerId;
  final String customerName;
  final String customerPhone;
  final double totalAmount;
  final double depositAmount;
  final String status;
  final String expiresAt;
  final String createdAt;
  final String notes;
  final List<OrderItemModel> items;
  final List<String> orderImages;

  const ReservationModel({
    required this.id,
    required this.number,
    this.onlineCustomerId,
    required this.customerName,
    required this.customerPhone,
    required this.totalAmount,
    required this.depositAmount,
    required this.status,
    this.expiresAt = '',
    this.createdAt = '',
    this.notes = '',
    this.items = const [],
    this.orderImages = const [],
  });

  double get remaining => (totalAmount - depositAmount).clamp(0, double.infinity);
  bool get isOpen => const ['pending_reserve', 'confirmed', 'partial_converted'].contains(status);

  factory ReservationModel.fromJson(Map<String, dynamic> j) {
    final list = <OrderItemModel>[];
    if (j['items'] is List) {
      for (final it in j['items'] as List) {
        if (it is Map<String, dynamic>) list.add(OrderItemModel.fromJson(it));
      }
    }
    return ReservationModel(
      id: asInt(j['id']),
      number: asStr(j['reservation_number'], '#${asInt(j['id'])}'),
      onlineCustomerId: j['online_customer_id'] != null ? asInt(j['online_customer_id']) : null,
      customerName: asStr(j['customer_name'], 'عميل'),
      customerPhone: asStr(j['customer_phone'] ?? j['phone']),
      totalAmount: asDouble(j['total_amount']),
      depositAmount: asDouble(j['deposit_amount']),
      status: asStr(j['status'], 'pending_reserve'),
      expiresAt: asStr(j['expires_at']),
      createdAt: asStr(j['created_at']),
      notes: asStr(j['notes']),
      items: list,
    );
  }
}

class VoucherModel {
  final int id;
  final String voucherNumber;
  final String customerName;
  final double amount;
  final String paymentMethod;
  final String note;
  final String createdAt;

  const VoucherModel({
    required this.id,
    required this.voucherNumber,
    required this.customerName,
    required this.amount,
    required this.paymentMethod,
    this.note = '',
    this.createdAt = '',
  });

  factory VoucherModel.fromJson(Map<String, dynamic> j) => VoucherModel(
        id: asInt(j['id']),
        voucherNumber: asStr(j['voucher_number'], '#${asInt(j['id'])}'),
        customerName: asStr(j['customer_name'], 'عميل'),
        amount: asDouble(j['amount']),
        paymentMethod: asStr(j['payment_method'], 'cash'),
        note: asStr(j['note'] ?? j['notes']),
        createdAt: asStr(j['created_at']),
      );
}

class CouponModel {
  final int id;
  final String code;
  final String title;
  final String discountType;
  final double discountValue;
  final bool isActive;
  final int usedCount;
  final int? maxUses;

  const CouponModel({
    required this.id,
    required this.code,
    required this.title,
    required this.discountType,
    required this.discountValue,
    required this.isActive,
    this.usedCount = 0,
    this.maxUses,
  });

  factory CouponModel.fromJson(Map<String, dynamic> j) => CouponModel(
        id: asInt(j['id']),
        code: asStr(j['code']),
        title: asStr(j['title'], asStr(j['code'])),
        discountType: asStr(j['discount_type'], 'fixed'),
        discountValue: asDouble(j['discount_value']),
        isActive: asBool(j['is_active'], true),
        usedCount: asInt(j['used_count']),
        maxUses: j['max_uses'] != null ? asInt(j['max_uses']) : null,
      );
}

class CustomerModel {
  final int id;
  final String name;
  final String phone;
  final String address;
  final String governorate;
  final String deliveryType;
  final int loyaltyPoints;
  final double totalSpent;

  const CustomerModel({
    required this.id,
    required this.name,
    required this.phone,
    this.address = '',
    this.governorate = 'صنعاء',
    this.deliveryType = 'داخل صنعاء',
    this.loyaltyPoints = 0,
    this.totalSpent = 0,
  });

  factory CustomerModel.fromJson(Map<String, dynamic> j) => CustomerModel(
        id: asInt(j['id']),
        name: asStr(j['name'], 'عميل'),
        phone: asStr(j['phone'] ?? j['primary_phone']),
        address: asStr(j['address']),
        governorate: asStr(j['governorate'], 'صنعاء'),
        deliveryType: asStr(j['delivery_type'], 'داخل صنعاء'),
        loyaltyPoints: asInt(j['loyalty_points'] ?? j['points']),
        totalSpent: asDouble(j['total_spent']),
      );
}
