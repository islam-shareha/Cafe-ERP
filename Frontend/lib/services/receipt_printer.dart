import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../config.dart';
import '../models.dart';

pw.Font? _cachedArabicFont;

/// تحميل خط Amiri المدمج لتوليد كل تقارير وفواتير الـ PDF بنسبة 100% بدون إنترنت
Future<pw.Font> loadOfflineArabicFont() async {
  if (_cachedArabicFont != null) return _cachedArabicFont!;
  final fontData = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
  _cachedArabicFont = pw.Font.ttf(fontData);
  return _cachedArabicFont!;
}

/// طباعة الفاتورة (رول 80mm) بخط عربي أوفلاين بالكامل
Future<void> printReceipt(Order o) async {
  final font = await loadOfflineArabicFont();
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font));

  pw.Widget row(String a, String b, {bool isBold = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(a, style: pw.TextStyle(fontSize: 10, fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal)),
            pw.Text(b, style: pw.TextStyle(fontSize: 10, fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal)),
          ],
        ),
      );

  final divider = pw.Divider(borderStyle: pw.BorderStyle.dashed, height: 8);
  final isCredit = o.paymentType == 'آجل' || o.paymentType.toUpperCase() == 'CREDIT';

  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.roll80,
    textDirection: pw.TextDirection.rtl,
    build: (ctx) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Center(child: pw.Text(AppConfig.cafeName, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold))),
        divider,
        row('فاتورة رقم:', '${o.shiftOrderNumber ?? o.orderId}', isBold: true),
        row('الطاولة / الطلب:', o.table),
        if (o.customerName != null && o.customerName!.isNotEmpty) row('العميل:', o.customerName!),
        row('الدفع:', o.paymentType),
        row('الموظف:', o.employeeName ?? '—'),
        row('الشيفت:', shiftLabel(o.shiftType)),
        row('الوقت:', o.time),
        divider,
        for (final i in o.items)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    pw.Text(i.name, style: const pw.TextStyle(fontSize: 10)),
                    if (i.note.isNotEmpty) pw.Text(i.note, style: const pw.TextStyle(fontSize: 8)),
                  ]),
                ),
                pw.SizedBox(width: 6),
                pw.Text('${i.qty}x', style: const pw.TextStyle(fontSize: 10)),
                pw.SizedBox(width: 6),
                pw.Text(money(i.price * i.qty), style: const pw.TextStyle(fontSize: 10)),
              ],
            ),
          ),
        divider,
        row('الإجمالي الفرعي', money(o.subtotal)),
        if (o.discountAmount > 0) row('الخصم', '- ${money(o.discountAmount)}'),
        row('الضريبة (${(o.taxRate * 100).toStringAsFixed(0)}%)', money(o.tax)),
        row('الإجمالي النهائي', money(o.total), isBold: true),
        if (o.returnedAmount > 0) row('المرتجعات', '- ${money(o.returnedAmount)}'),
        if (isCredit) ...[
          row('المدفوع', money(o.paidAmount)),
          row('المتبقي', money(o.remainingAmount), isBold: true),
        ],
        divider,
        pw.Center(child: pw.Text('شكراً لزيارتكم', style: const pw.TextStyle(fontSize: 10))),
        pw.SizedBox(height: 4),
        pw.Center(
          child: pw.Text(
            ReceiptSettings.lockedCopyright,
            textDirection: pw.TextDirection.ltr,
            style: const pw.TextStyle(fontSize: 7),
          ),
        ),
      ],
    ),
  ));

  await Printing.layoutPdf(onLayout: (_) => doc.save(), name: 'invoice-${o.orderId}');
}

/// طباعة بون / تذكرة المطبخ (رول 80mm) لأصناف الطلب والملاحظات فقط
Future<void> printKitchenTicket({
  required String orderId,
  required String table,
  required String time,
  required List<OrderItem> items,
  String? customerName,
  String? baristaName,
  String? paymentType,
}) async {
  final font = await loadOfflineArabicFont();
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font));
  final divider = pw.Divider(borderStyle: pw.BorderStyle.dashed, height: 10);

  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.roll80,
    textDirection: pw.TextDirection.rtl,
    build: (ctx) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Center(
          child: pw.Text(
            'تذكرة المطبخ / البار',
            style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
          ),
        ),
        pw.Center(
          child: pw.Text(AppConfig.cafeName, style: const pw.TextStyle(fontSize: 11)),
        ),
        divider,
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text('طلب #$orderId', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            pw.Text(table, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          ],
        ),
        pw.SizedBox(height: 3),
        pw.Text('الوقت: $time', style: const pw.TextStyle(fontSize: 10)),
        if (customerName != null && customerName.trim().isNotEmpty)
          pw.Text('العميل: ${customerName.trim()}', style: const pw.TextStyle(fontSize: 10)),
        if (baristaName != null && baristaName.trim().isNotEmpty)
          pw.Text('الباريستا: ${baristaName.trim()}', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
        if (paymentType != null && paymentType.trim().isNotEmpty)
          pw.Text('الدفع: ${paymentType.trim()}', style: const pw.TextStyle(fontSize: 9)),
        divider,
        for (final i in items)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 3),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('${i.qty}x', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
                    pw.SizedBox(width: 8),
                    pw.Expanded(
                      child: pw.Text(i.name, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                    ),
                  ],
                ),
                if (i.note.trim().isNotEmpty)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(right: 24, top: 2),
                    child: pw.Text('ملاحظة: ${i.note.trim()}', style: const pw.TextStyle(fontSize: 10)),
                  ),
              ],
            ),
          ),
        divider,
      ],
    ),
  ));

  await Printing.layoutPdf(onLayout: (_) => doc.save(), name: 'kitchen-$orderId');
}

Future<void> printKitchenTicketFromOrder(Order o) => printKitchenTicket(
      orderId: '${o.shiftOrderNumber ?? o.orderId}',
      table: o.table,
      time: o.time,
      items: o.items,
      customerName: o.customerName,
      baristaName: o.baristaName,
      paymentType: o.paymentType,
    );

Future<void> printKitchenTicketFromKitchenOrder(KitchenOrder o) => printKitchenTicket(
      orderId: o.id,
      table: o.table,
      time: o.time,
      items: o.items,
      baristaName: o.baristaName,
      paymentType: o.paymentType,
    );

/// طباعة فاتورة A4 احترافية (عملاء / آجل / تجار / موردين) من Ziyad
Future<void> printA4InvoicePdf({
  required String title,
  required String partyLabel,
  required String partyName,
  required String paymentLabel,
  required DateTime date,
  required List<Map<String, dynamic>> items,
  required double totalBeforeDiscount,
  required double discount,
  required double netTotal,
  double paidAmount = 0,
  double remainingAmount = 0,
  bool showPaidRemaining = false,
  String? salesperson,
}) async {
  final font = await loadOfflineArabicFont();
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font));

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      textDirection: pw.TextDirection.rtl,
      build: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Center(child: pw.Text(AppConfig.cafeName, style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold))),
          pw.SizedBox(height: 4),
          pw.Center(child: pw.Text(title, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold))),
          pw.SizedBox(height: 16),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text('$partyLabel: $partyName', style: const pw.TextStyle(fontSize: 12)),
                pw.Text('نوع الدفع: $paymentLabel', style: const pw.TextStyle(fontSize: 12)),
                if (salesperson != null && salesperson.isNotEmpty) pw.Text('المسؤول: $salesperson', style: const pw.TextStyle(fontSize: 12)),
              ]),
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
                pw.Text('التاريخ: ${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}', style: const pw.TextStyle(fontSize: 12)),
                pw.Text('الوقت: ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}', style: const pw.TextStyle(fontSize: 12)),
              ]),
            ],
          ),
          pw.Divider(thickness: 1.5, height: 20),
          pw.TableHelper.fromTextArray(
            headers: ['الإجمالي', 'السعر', 'الكمية', 'اسم الصنف'],
            data: [
              for (final it in items)
                [
                  money((it['total'] as num?) ?? 0),
                  money((it['price'] as num?) ?? 0),
                  '${it['qty'] ?? 0}',
                  (it['name'] ?? '').toString(),
                ],
            ],
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11),
            cellStyle: const pw.TextStyle(fontSize: 11),
          ),
          pw.Divider(thickness: 1.5, height: 20),
          if (discount > 0) ...[
            pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
              pw.Text('الإجمالي قبل الخصم:', style: const pw.TextStyle(fontSize: 13)),
              pw.Text(money(totalBeforeDiscount), style: const pw.TextStyle(fontSize: 13)),
            ]),
            pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
              pw.Text('الخصم:', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
              pw.Text(money(discount), style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
            ]),
          ],
          pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Text('الإجمالي النهائي:', style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
            pw.Text(money(netTotal), style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
          ]),
          if (showPaidRemaining) ...[
            pw.SizedBox(height: 6),
            pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
              pw.Text('المدفوع:', style: const pw.TextStyle(fontSize: 13)),
              pw.Text(money(paidAmount), style: const pw.TextStyle(fontSize: 13)),
            ]),
            pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
              pw.Text('المتبقي:', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
              pw.Text(money(remainingAmount), style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            ]),
          ],
          pw.Spacer(),
          pw.Center(child: pw.Text('شكراً لزيارتكم', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold))),
          pw.SizedBox(height: 6),
          pw.Center(child: pw.Text(ReceiptSettings.lockedCopyright, textDirection: pw.TextDirection.ltr, style: const pw.TextStyle(fontSize: 9))),
        ],
      ),
    ),
  );

  await Printing.layoutPdf(onLayout: (_) => doc.save(), name: 'a4-invoice.pdf');
}
