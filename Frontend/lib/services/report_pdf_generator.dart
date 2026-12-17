import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../config.dart';
import '../models.dart';
import 'receipt_printer.dart';

/// مولّد تقارير الأرباح والخزينة بصيغة PDF عربية تعمل 100% بدون إنترنت (باستخدام خط Amiri المدمج)
Future<void> printFinancialReportPdf({
  required String tenantName,
  required Map<String, dynamic> reports,
  BudgetReport? budgetReport,
  String periodLabel = 'كامل الفترة',
}) async {
  final arabicFont = await loadOfflineArabicFont();
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: arabicFont, bold: arabicFont));

  num n(String k) => (reports[k] as num?) ?? 0;

  pw.Widget row(String label, String val, {bool bold = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(label, style: pw.TextStyle(fontSize: 11, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
            pw.Text(val, style: pw.TextStyle(fontSize: 11, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
          ],
        ),
      );

  final topProducts = (reports['topProducts'] as List?)
          ?.map((e) => Map<String, dynamic>.from(e as Map))
          .toList() ??
      const [];

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      textDirection: pw.TextDirection.rtl,
      build: (ctx) => [
        pw.Center(
          child: pw.Text(
            '${AppConfig.cafeName} — $tenantName',
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Center(
          child: pw.Text('التقرير المالي الشامل ($periodLabel)', style: const pw.TextStyle(fontSize: 13)),
        ),
        pw.Divider(thickness: 1.5),
        pw.SizedBox(height: 8),
        pw.Text('ملخص المبيعات والأرباح والمصروفات', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        pw.Container(
          decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400)),
          child: pw.Column(
            children: [
              row('مبيعات الفترة', money(reports['periodSales'] ?? n('yearlySales'))),
              row('تكلفة المشروبات', money(reports['periodCost'] ?? n('yearlyCost'))),
              row('إجمالي الخصومات', money(n('periodDiscounts'))),
              row('إجمالي المرتجعات', money(n('periodReturns'))),
              row('مصروفات التشغيل اليدوية', money(n('periodExpenses'))),
              row('مصروفات الرواتب والسلفيات', money(n('periodPayroll'))),
              pw.Divider(height: 1),
              row('صافي الربح النهائي', money(reports['periodNetProfit'] ?? n('yearlyProfit')), bold: true),
              if (budgetReport != null) ...[
                row('رأس المال الحالي بالخزينة', money(budgetReport.currentCapital), bold: true),
                row('مستحقات الموردين الآجلة', money(budgetReport.payables)),
              ],
            ],
          ),
        ),
        if (topProducts.isNotEmpty) ...[
          pw.SizedBox(height: 16),
          pw.Text('أفضل المشروبات مبيعاً وربحية', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: ['المشروب', 'الكمية', 'الإيراد', 'التكلفة', 'الربح'],
            data: [
              for (final p in topProducts)
                [
                  (p['name'] ?? '').toString(),
                  '${p['qty'] ?? 0}',
                  money((p['revenue'] as num?) ?? 0),
                  money((p['cost'] as num?) ?? 0),
                  money((p['profit'] as num?) ?? 0),
                ],
            ],
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
            cellStyle: const pw.TextStyle(fontSize: 10),
          ),
        ],
        pw.SizedBox(height: 20),
        pw.Center(
          child: pw.Text(
            ReceiptSettings.lockedCopyright,
            textDirection: pw.TextDirection.ltr,
            style: const pw.TextStyle(fontSize: 9),
          ),
        ),
      ],
    ),
  );

  await Printing.layoutPdf(onLayout: (_) => doc.save(), name: 'cafe-financial-report.pdf');
}
