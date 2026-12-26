import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'app_theme.dart';

class Fmt {
  static final NumberFormat _numFmt = NumberFormat('#,##0.##', 'en_US');

  static String money(num? value, {String currency = 'ر.ي'}) {
    final v = value ?? 0;
    return '${_numFmt.format(v)} $currency';
  }

  static String number(num? value) => _numFmt.format(value ?? 0);

  static String dateTime(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '—';
    try {
      final dt = DateTime.parse(raw).toLocal();
      return DateFormat('yyyy/MM/dd  hh:mm a', 'ar').format(dt);
    } catch (_) {
      return raw.length > 16 ? raw.substring(0, 16) : raw;
    }
  }

  static String dateOnly(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '—';
    try {
      final dt = DateTime.parse(raw).toLocal();
      return DateFormat('yyyy/MM/dd', 'en_US').format(dt);
    } catch (_) {
      return raw.length >= 10 ? raw.substring(0, 10) : raw;
    }
  }

  static String cleanPhone(String raw) {
    var s = raw.replaceAll(RegExp(r'[^\d+]'), '');
    if (s.startsWith('00967')) s = s.substring(5);
    if (s.startsWith('+967')) s = s.substring(4);
    if (s.startsWith('967') && s.length > 9) s = s.substring(3);
    if (s.startsWith('0') && s.length == 10 && s[1] == '7') s = s.substring(1);
    return s;
  }

  static Future<void> callPhone(String phone) async {
    final cleaned = cleanPhone(phone);
    if (cleaned.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: cleaned);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  static Future<void> openWhatsApp(String phone, {String? message}) async {
    var cleaned = cleanPhone(phone);
    if (cleaned.isEmpty) return;
    if (cleaned.length == 9 && cleaned.startsWith('7')) {
      cleaned = '967$cleaned';
    }
    final encoded = message != null && message.isNotEmpty
        ? '?text=${Uri.encodeComponent(message)}'
        : '';
    final uri = Uri.parse('https://wa.me/$cleaned$encoded');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  static Color statusColor(String status) {
    final s = status.trim().toLowerCase();
    if (s.contains('تم التسليم') || s.contains('تم التوصيل') || s == 'delivered' || s == 'confirmed' || s == 'converted') {
      return AppColors.success;
    }
    if (s.contains('قيد التوصيل') || s.contains('مُسند') || s.contains('مسند') || s.contains('جاهز')) {
      return AppColors.primary;
    }
    if (s.contains('ملغي') || s.contains('فشل') || s.contains('cancel') || s.contains('fail') || s == 'expired') {
      return AppColors.danger;
    }
    if (s.contains('مدفوع') || s.contains('جزئي') || s == 'partial_converted') {
      return AppColors.purple;
    }
    return AppColors.warning;
  }

  static Color statusBg(String status) {
    final c = statusColor(status);
    return c.withAlpha(28);
  }

  static String reservationStatusLabel(String status) {
    switch (status.trim()) {
      case 'pending_reserve':
        return 'بانتظار التأكيد';
      case 'confirmed':
        return 'حجز مؤكد';
      case 'partial_converted':
        return 'تحويل جزئي';
      case 'converted':
      case 'delivered':
        return 'تم التسليم';
      case 'cancelled':
        return 'ملغي';
      case 'expired':
        return 'منتهي';
      default:
        return status.isEmpty ? 'حجز' : status;
    }
  }

  static const List<String> yemeniGovernorates = [
    'صنعاء',
    'عدن',
    'تعز',
    'الحديدة',
    'إب',
    'ذمار',
    'حضرموت',
    'مأرب',
    'عمران',
    'صعدة',
    'حجة',
    'البيضاء',
    'المحويت',
    'ريمة',
    'لحج',
    'أبين',
    'شبوة',
    'الضالع',
    'الجوف',
    'المهرة',
    'سقطرى',
  ];

  /// Smart parser for Arabic WhatsApp customer messages
  static Map<String, String> parseWhatsAppOrderText(String raw) {
    final result = <String, String>{};
    final normalized = raw
        .replaceAll('٠', '0')
        .replaceAll('١', '1')
        .replaceAll('٢', '2')
        .replaceAll('٣', '3')
        .replaceAll('٤', '4')
        .replaceAll('٥', '5')
        .replaceAll('٦', '6')
        .replaceAll('٧', '7')
        .replaceAll('٨', '8')
        .replaceAll('٩', '9');

    final phoneMatches = RegExp(r'(?:\+?967|00967)?\s*0?(7[01378]\d[\s\-]?\d{3}[\s\-]?\d{3})')
        .allMatches(normalized)
        .map((m) => cleanPhone(m.group(0) ?? ''))
        .where((p) => p.length == 9)
        .toSet()
        .toList();

    if (phoneMatches.isNotEmpty) {
      result['phone'] = phoneMatches.first;
      if (phoneMatches.length > 1) {
        result['extraPhones'] = phoneMatches.skip(1).join(',');
      }
    }

    for (final gov in yemeniGovernorates) {
      if (normalized.contains(gov)) {
        result['governorate'] = gov;
        result['deliveryType'] = gov == 'صنعاء' ? 'داخل صنعاء' : 'محافظات';
        break;
      }
    }

    final lines = normalized
        .split(RegExp(r'[\n\r]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    for (final line in lines) {
      final cleanLine = line
          .replaceAll(RegExp(r'^(الاسم|العميل|اسم العميل)\s*[:：\-]?\s*'), '')
          .trim();
      if (line.startsWith('الاسم') || line.startsWith('العميل') || line.startsWith('اسم')) {
        result['name'] = cleanLine;
      } else if (line.startsWith('العنوان') || line.startsWith('الموقع') || line.startsWith('الحي')) {
        result['address'] = line.replaceAll(RegExp(r'^(العنوان|الموقع|الحي)\s*[:：\-]?\s*'), '').trim();
      }
    }

    if (!result.containsKey('name')) {
      for (final line in lines) {
        if (!RegExp(r'\d{7,}').hasMatch(line) && line.length >= 3 && line.length <= 40) {
          result['name'] = line;
          break;
        }
      }
    }

    if (!result.containsKey('address')) {
      final remaining = lines.where((l) => l != result['name'] && !RegExp(r'^\+?[\d\s\-]+$').hasMatch(l)).toList();
      if (remaining.isNotEmpty) {
        result['address'] = remaining.join(' - ');
      }
    }

    return result;
  }
}

// Defensive JSON parsers so backend type variations never crash the UI
int asInt(dynamic v, [int fallback = 0]) {
  if (v == null) return fallback;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString().trim()) ?? double.tryParse(v.toString().trim())?.toInt() ?? fallback;
}

double asDouble(dynamic v, [double fallback = 0.0]) {
  if (v == null) return fallback;
  if (v is double) return v;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString().trim()) ?? fallback;
}

String asStr(dynamic v, [String fallback = '']) {
  if (v == null) return fallback;
  return v.toString();
}

bool asBool(dynamic v, [bool fallback = false]) {
  if (v == null) return fallback;
  if (v is bool) return v;
  if (v is num) return v != 0;
  final s = v.toString().trim().toLowerCase();
  return s == 'true' || s == '1' || s == 'yes';
}
