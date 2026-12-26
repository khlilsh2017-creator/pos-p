import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/models.dart';
import 'formatters.dart';

class PdfInvoiceService {
  static pw.Font? _cachedRegular;
  static pw.Font? _cachedBold;

  static Future<(pw.Font, pw.Font)> _loadArabicFonts() async {
    if (_cachedRegular != null && _cachedBold != null) {
      return (_cachedRegular!, _cachedBold!);
    }
    final regData = await rootBundle.load('assets/fonts/NotoSansArabic-Regular.ttf');
    final boldData = await rootBundle.load('assets/fonts/NotoSansArabic-Bold.ttf');
    _cachedRegular = pw.Font.ttf(regData);
    _cachedBold = pw.Font.ttf(boldData);
    return (_cachedRegular!, _cachedBold!);
  }

  static Future<Uint8List> buildOrderInvoiceBytes(OrderModel order) async {
    final (fontRegular, fontBold) = await _loadArabicFonts();
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a5,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(16),
        theme: pw.ThemeData.withFont(base: fontRegular, bold: fontBold),
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#123B72'),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'ابن المختار للأدوات المنزلية',
                      style: pw.TextStyle(color: PdfColors.white, fontSize: 14, fontWeight: pw.FontWeight.bold),
                    ),
                    pw.Text(
                      'فاتورة طلب إنترنت #${order.invoiceNumber.isNotEmpty ? order.invoiceNumber : order.id}',
                      style: const pw.TextStyle(color: PdfColors.grey200, fontSize: 9.5),
                    ),
                  ],
                ),
                pw.Text(Fmt.dateOnly(order.createdAt), style: const pw.TextStyle(color: PdfColors.white, fontSize: 9.5)),
              ],
            ),
          ),
          pw.SizedBox(height: 10),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('العميل: ${order.customerName}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10.5)),
                if (order.customerPhones.isNotEmpty)
                  pw.Text('الهاتف: ${order.customerPhones.join(" / ")}', style: const pw.TextStyle(fontSize: 9.5)),
                pw.Text('العنوان: ${order.governorate} - ${order.customerAddress}', style: const pw.TextStyle(fontSize: 9.5)),
                pw.Text('الدفع: ${order.paymentMethod} | التوصيل: ${order.deliveryType}', style: const pw.TextStyle(fontSize: 9.5)),
                if (order.driverName.isNotEmpty)
                  pw.Text('المندوب: ${order.driverName}', style: const pw.TextStyle(fontSize: 9.5)),
              ],
            ),
          ),
          pw.SizedBox(height: 10),
          if (order.items.isNotEmpty)
            _buildItemsTable(order),
          pw.SizedBox(height: 10),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#F2F7FD'),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Column(
              children: [
                if (order.itemsDiscountTotal > 0 || order.discountAmount > 0)
                  _summaryRow(
                    'المجموع قبل الخصم',
                    Fmt.money(order.itemsGrossSubtotal, currency: order.currencySymbol),
                  ),
                if (order.itemsDiscountTotal > 0)
                  _summaryRow(
                    'إجمالي خصم المنتجات',
                    '- ${Fmt.money(order.itemsDiscountTotal, currency: order.currencySymbol)}',
                  ),
                if (order.discountAmount > 0)
                  _summaryRow(
                    'خصم الفاتورة',
                    '- ${Fmt.money(order.discountAmount, currency: order.currencySymbol)}',
                  ),
                if (order.deliveryFee > 0)
                  _summaryRow(
                    'رسوم التوصيل (${order.deliveryFeePayment})',
                    Fmt.money(order.deliveryFee, currency: order.currencySymbol),
                  ),
                pw.Divider(color: PdfColors.grey400),
                _summaryRow(
                  'الإجمالي النهائي',
                  Fmt.money(order.totalAmount, currency: order.currencySymbol),
                  bold: true,
                ),
              ],
            ),
          ),
          if (order.notes.isNotEmpty) ...[
            pw.SizedBox(height: 8),
            pw.Text('ملاحظات: ${order.notes}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
          ],
          pw.SizedBox(height: 14),
          pw.Center(
            child: pw.Text(
              'شكراً لتسوقكم من ابن المختار للأدوات المنزلية • واتساب: 773266534',
              style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600),
            ),
          ),
        ],
      ),
    );
    return doc.save();
  }

  static Future<void> printOrderInvoice(OrderModel order) async {
    final bytes = await buildOrderInvoiceBytes(order);
    await Printing.layoutPdf(name: 'invoice_${order.id}.pdf', onLayout: (_) async => bytes);
  }

  static Future<void> shareOrderInvoice(OrderModel order) async {
    final bytes = await buildOrderInvoiceBytes(order);
    await Printing.sharePdf(bytes: bytes, filename: 'invoice_${order.id}.pdf');
  }

  static Future<Uint8List> buildReservationBytes(ReservationModel rsv) async {
    final (fontRegular, fontBold) = await _loadArabicFonts();
    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(16),
        theme: pw.ThemeData.withFont(base: fontRegular, bold: fontBold),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#7C3AED'),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('إيصال حجز وعربون — ابن المختار',
                      style: pw.TextStyle(color: PdfColors.white, fontSize: 13.5, fontWeight: pw.FontWeight.bold)),
                  pw.Text('رقم الحجز: ${rsv.number} • الحالة: ${Fmt.reservationStatusLabel(rsv.status)}',
                      style: const pw.TextStyle(color: PdfColors.white, fontSize: 9.5)),
                ],
              ),
            ),
            pw.SizedBox(height: 12),
            pw.Text('العميل: ${rsv.customerName}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10.5)),
            pw.Text('الهاتف: ${rsv.customerPhone}', style: const pw.TextStyle(fontSize: 9.5)),
            pw.Text('تاريخ الإنشاء: ${Fmt.dateTime(rsv.createdAt)}', style: const pw.TextStyle(fontSize: 9.5)),
            if (rsv.expiresAt.isNotEmpty)
              pw.Text('صلاحية الحجز حتى: ${Fmt.dateOnly(rsv.expiresAt)}', style: const pw.TextStyle(fontSize: 9.5)),
            pw.SizedBox(height: 12),
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#F5F3FF'),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Column(
                children: [
                  _summaryRow('إجمالي الحجز', Fmt.money(rsv.totalAmount)),
                  _summaryRow('العربون المدفوع', Fmt.money(rsv.depositAmount)),
                  pw.Divider(),
                  _summaryRow('المتبقي عند الاستلام', Fmt.money(rsv.remaining), bold: true),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return doc.save();
  }

  static Future<void> printReservationReceipt(ReservationModel rsv) async {
    final bytes = await buildReservationBytes(rsv);
    await Printing.layoutPdf(name: 'reservation_${rsv.id}.pdf', onLayout: (_) async => bytes);
  }

  static Future<void> shareReservationReceipt(ReservationModel rsv) async {
    final bytes = await buildReservationBytes(rsv);
    await Printing.sharePdf(bytes: bytes, filename: 'reservation_${rsv.id}.pdf');
  }

  static Future<void> printVoucherReceipt(VoucherModel v) async {
    final (fontRegular, fontBold) = await _loadArabicFonts();
    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(16),
        theme: pw.ThemeData.withFont(base: fontRegular, bold: fontBold),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#16A34A'),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Text('سند قبض عربون ${v.voucherNumber} — ابن المختار',
                  style: pw.TextStyle(color: PdfColors.white, fontSize: 13.5, fontWeight: pw.FontWeight.bold)),
            ),
            pw.SizedBox(height: 12),
            pw.Text('العميل: ${v.customerName}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
            pw.Text('المبلغ: ${Fmt.money(v.amount)}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
            pw.Text('طريقة الدفع: ${v.paymentMethod == "wallet" ? "محفظة إلكترونية" : "نقداً"}', style: const pw.TextStyle(fontSize: 10)),
            pw.Text('التاريخ: ${Fmt.dateTime(v.createdAt)}', style: const pw.TextStyle(fontSize: 10)),
            if (v.note.isNotEmpty) pw.Text('ملاحظة: ${v.note}', style: const pw.TextStyle(fontSize: 10)),
          ],
        ),
      ),
    );
    await Printing.layoutPdf(name: 'voucher_${v.id}.pdf', onLayout: (_) async => doc.save());
  }

  static Future<void> printDriverStatement(DriverModel driver, List<Map<String, dynamic>> txns) async {
    final (fontRegular, fontBold) = await _loadArabicFonts();
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(20),
        theme: pw.ThemeData.withFont(base: fontRegular, bold: fontBold),
        build: (_) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#123B72'),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('كشف حساب المندوب: ${driver.name}',
                    style: pw.TextStyle(color: PdfColors.white, fontSize: 14, fontWeight: pw.FontWeight.bold)),
                pw.Text('الرصيد: ${Fmt.money(driver.balance)}',
                    style: pw.TextStyle(color: PdfColors.white, fontSize: 12, fontWeight: pw.FontWeight.bold)),
              ],
            ),
          ),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.5, color: PdfColors.white),
            headerDecoration: pw.BoxDecoration(color: PdfColor.fromHex('#1D63C6')),
            cellStyle: const pw.TextStyle(fontSize: 9),
            cellAlignment: pw.Alignment.centerRight,
            headers: const ['التاريخ', 'البيان', 'المبلغ'],
            data: txns.map((t) => [
              Fmt.dateOnly(asStr(t['created_at'] ?? t['date'])),
              asStr(t['notes'] ?? t['description'] ?? t['type'], 'حركة مالية'),
              Fmt.money(asDouble(t['amount'])),
            ]).toList(),
          ),
        ],
      ),
    );
    await Printing.layoutPdf(name: 'driver_statement_${driver.id}.pdf', onLayout: (_) async => doc.save());
  }


  static pw.Widget _buildItemsTable(OrderModel order) {
    final hasItemDiscount = order.items.any((it) => it.hasDiscount);
    final headerStyle = pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5, color: PdfColors.white);
    final cellStyle = const pw.TextStyle(fontSize: 8.5);
    final noteStyle = const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700);
    final strikeStyle = const pw.TextStyle(
      fontSize: 7.8,
      color: PdfColors.grey600,
      decoration: pw.TextDecoration.lineThrough,
    );

    final rows = <pw.TableRow>[
      pw.TableRow(
        decoration: pw.BoxDecoration(color: PdfColor.fromHex('#1D63C6')),
        children: [
          _cell(pw.Text('الصنف', style: headerStyle)),
          _cell(pw.Text('الكمية', style: headerStyle), align: pw.Alignment.center),
          if (hasItemDiscount) ...[
            _cell(pw.Text('السعر السابق', style: headerStyle), align: pw.Alignment.center),
            _cell(pw.Text('بعد الخصم', style: headerStyle), align: pw.Alignment.center),
          ] else
            _cell(pw.Text('السعر', style: headerStyle), align: pw.Alignment.center),
          _cell(pw.Text('الإجمالي', style: headerStyle), align: pw.Alignment.centerLeft),
        ],
      ),
    ];

    for (final it in order.items) {
      final label = it.variantLabel.isNotEmpty ? '${it.productName} (${it.variantLabel})' : it.productName;
      rows.add(
        pw.TableRow(
          decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5)),
          ),
          children: [
            _cell(
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(label, style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                  if (it.notes.trim().isNotEmpty)
                    pw.Text('ملاحظة: ${it.notes.trim()}', style: noteStyle),
                ],
              ),
            ),
            _cell(pw.Text(Fmt.number(it.quantity), style: cellStyle), align: pw.Alignment.center),
            if (hasItemDiscount) ...[
              _cell(
                pw.Text(
                  Fmt.number(it.unitPrice),
                  style: it.hasDiscount ? strikeStyle : cellStyle,
                ),
                align: pw.Alignment.center,
              ),
              _cell(
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Text(Fmt.number(it.netUnitPrice), style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                    if (it.hasDiscount)
                      pw.Text('خصم ${Fmt.number(it.discount)}', style: pw.TextStyle(fontSize: 7, color: PdfColor.fromHex('#16A34A'))),
                  ],
                ),
                align: pw.Alignment.center,
              ),
            ] else
              _cell(pw.Text(Fmt.number(it.unitPrice), style: cellStyle), align: pw.Alignment.center),
            _cell(
              pw.Text(Fmt.number(it.lineTotal), style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
              align: pw.Alignment.centerLeft,
            ),
          ],
        ),
      );
    }

    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
      children: rows,
    );
  }

  static pw.Widget _cell(pw.Widget child, {pw.Alignment align = pw.Alignment.centerRight}) {
    return pw.Container(
      alignment: align,
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
      child: child,
    );
  }

  static pw.Widget _summaryRow(String label, String value, {bool bold = false}) {
    final style = pw.TextStyle(
      fontSize: bold ? 11 : 9.5,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: style),
          pw.Text(value, style: style),
        ],
      ),
    );
  }
}
