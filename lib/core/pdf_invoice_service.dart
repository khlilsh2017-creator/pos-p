import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/models.dart';
import 'formatters.dart';

class PdfInvoiceService {
  static Future<void> printOrderInvoice(OrderModel order) async {
    final fontRegular = await PdfGoogleFonts.cairoRegular();
    final fontBold = await PdfGoogleFonts.cairoBold();

    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(18),
        theme: pw.ThemeData.withFont(base: fontRegular, bold: fontBold),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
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
                          style: pw.TextStyle(color: PdfColors.white, fontSize: 15, fontWeight: pw.FontWeight.bold),
                        ),
                        pw.Text(
                          'فاتورة طلب إنترنت #${order.invoiceNumber.isNotEmpty ? order.invoiceNumber : order.id}',
                          style: pw.TextStyle(color: PdfColors.grey200, fontSize: 10),
                        ),
                      ],
                    ),
                    pw.Text(
                      Fmt.dateOnly(order.createdAt),
                      style: pw.TextStyle(color: PdfColors.white, fontSize: 10),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 12),
              pw.Container(
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey300),
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('العميل: ${order.customerName}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
                    if (order.customerPhones.isNotEmpty)
                      pw.Text('الهاتف: ${order.customerPhones.join(" / ")}', style: const pw.TextStyle(fontSize: 10)),
                    pw.Text('العنوان: ${order.governorate} - ${order.customerAddress}', style: const pw.TextStyle(fontSize: 10)),
                    pw.Text('الدفع: ${order.paymentMethod} | التوصيل: ${order.deliveryType}', style: const pw.TextStyle(fontSize: 10)),
                    if (order.driverName.isNotEmpty)
                      pw.Text('المندوب: ${order.driverName}', style: const pw.TextStyle(fontSize: 10)),
                  ],
                ),
              ),
              pw.SizedBox(height: 12),
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.5, color: PdfColors.white),
                headerDecoration: pw.BoxDecoration(color: PdfColor.fromHex('#1D63C6')),
                cellStyle: const pw.TextStyle(fontSize: 9.5),
                cellAlignment: pw.Alignment.centerRight,
                headers: const ['الصنف', 'الكمية', 'السعر', 'الإجمالي'],
                data: order.items.map((it) {
                  final label = it.variantLabel.isNotEmpty
                      ? '${it.productName} (${it.variantLabel})'
                      : it.productName;
                  return [
                    label,
                    Fmt.number(it.quantity),
                    Fmt.number(it.unitPrice),
                    Fmt.number(it.lineTotal),
                  ];
                }).toList(),
              ),
              pw.SizedBox(height: 12),
              pw.Container(
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  color: PdfColor.fromHex('#F2F7FD'),
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: pw.Column(
                  children: [
                    if (order.discountAmount > 0)
                      _summaryRow('الخصم', Fmt.money(order.discountAmount, currency: order.currencySymbol)),
                    if (order.deliveryFee > 0)
                      _summaryRow('رسوم التوصيل (${order.deliveryFeePayment})', Fmt.money(order.deliveryFee, currency: order.currencySymbol)),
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
                pw.SizedBox(height: 10),
                pw.Text('ملاحظات: ${order.notes}', style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700)),
              ],
              pw.Spacer(),
              pw.Center(
                child: pw.Text(
                  'شكراً لتسوقكم من ابن المختار للأدوات المنزلية • واتساب: 773266534',
                  style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600),
                ),
              ),
            ],
          );
        },
      ),
    );

    await Printing.layoutPdf(
      name: 'invoice_${order.id}.pdf',
      onLayout: (_) async => doc.save(),
    );
  }

  static Future<void> printReservationReceipt(ReservationModel rsv) async {
    final fontRegular = await PdfGoogleFonts.cairoRegular();
    final fontBold = await PdfGoogleFonts.cairoBold();

    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(18),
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
                      style: pw.TextStyle(color: PdfColors.white, fontSize: 14, fontWeight: pw.FontWeight.bold)),
                  pw.Text('رقم الحجز: ${rsv.number} • الحالة: ${Fmt.reservationStatusLabel(rsv.status)}',
                      style: const pw.TextStyle(color: PdfColors.white, fontSize: 10)),
                ],
              ),
            ),
            pw.SizedBox(height: 12),
            pw.Text('العميل: ${rsv.customerName}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
            pw.Text('الهاتف: ${rsv.customerPhone}', style: const pw.TextStyle(fontSize: 10)),
            pw.Text('تاريخ الإنشاء: ${Fmt.dateTime(rsv.createdAt)}', style: const pw.TextStyle(fontSize: 10)),
            if (rsv.expiresAt.isNotEmpty)
              pw.Text('صلاحية الحجز حتى: ${Fmt.dateOnly(rsv.expiresAt)}', style: const pw.TextStyle(fontSize: 10)),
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

    await Printing.layoutPdf(
      name: 'reservation_${rsv.id}.pdf',
      onLayout: (_) async => doc.save(),
    );
  }

  static pw.Widget _summaryRow(String label, String value, {bool bold = false}) {
    final style = pw.TextStyle(
      fontSize: bold ? 11.5 : 10,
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
