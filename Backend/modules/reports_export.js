import ExcelJS from 'exceljs';

function styleHeaderRow(row) {
    row.font = { bold: true, color: { argb: 'FFFFFFFF' } };
    row.fill = {
        type: 'pattern',
        pattern: 'solid',
        fgColor: { argb: 'FF3E2416' },
    };
    row.alignment = { vertical: 'middle', horizontal: 'center' };
}

function configureRtlSheet(sheet) {
    sheet.views = [{ rightToLeft: true }];
    sheet.properties.defaultRowHeight = 22;
}

export async function buildReportsExcelBuffer({ reports = {}, orders = [], returns = [], cashFlow = [], tenantName = 'ASCS Cafe' }) {
    const workbook = new ExcelJS.Workbook();
    workbook.creator = 'ASCS Cafe POS';
    workbook.created = new Date();

    // 1. ورقة ملخص التقارير والأرباح
    const summarySheet = workbook.addWorksheet('ملخص الأرباح');
    configureRtlSheet(summarySheet);
    summarySheet.addRow([`تقرير الأداء والأرباح — ${tenantName}`]).font = { bold: true, size: 15 };
    summarySheet.addRow([`تاريخ التصدير: ${new Date().toLocaleString('ar-EG')}`]);
    summarySheet.addRow([]);

    const hRow = summarySheet.addRow(['المؤشر المالي', 'القيمة']);
    styleHeaderRow(hRow);

    const kpis = [
        ['مبيعات اليوم', `${Number(reports.dailySales || 0).toFixed(2)} ج.م`],
        ['تكلفة اليوم', `${Number(reports.dailyCost || 0).toFixed(2)} ج.م`],
        ['ربح اليوم', `${Number(reports.dailyProfit || 0).toFixed(2)} ج.م`],
        ['مبيعات الشهر', `${Number(reports.monthlySales || 0).toFixed(2)} ج.م`],
        ['ربح الشهر', `${Number(reports.monthlyProfit || 0).toFixed(2)} ج.م`],
        ['مبيعات الفترة المحددة', `${Number(reports.periodSales ?? reports.yearlySales ?? 0).toFixed(2)} ج.م`],
        ['إجمالي الخصومات', `${Number(reports.periodDiscounts || 0).toFixed(2)} ج.م`],
        ['إجمالي المرتجعات', `${Number(reports.periodReturns || 0).toFixed(2)} ج.م`],
        ['مصروفات التشغيل اليدوية', `${Number(reports.periodExpenses || 0).toFixed(2)} ج.م`],
        ['مصروفات الرواتب والسلفيات', `${Number(reports.periodPayroll || 0).toFixed(2)} ج.م`],
        ['صافي الربح النهائي', `${Number(reports.periodNetProfit ?? reports.yearlyProfit ?? 0).toFixed(2)} ج.م`],
        ['هامش الربح %', `${Number(reports.profitMargin || 0).toFixed(1)}%`],
        ['إجمالي عدد الفواتير', Number(reports.totalOrdersCount || 0)],
        ['متوسط الفاتورة', `${Number(reports.avgOrderValue || 0).toFixed(2)} ج.م`],
        ['ساعة الذروة', reports.busiestHour || '—'],
    ];
    for (const row of kpis) {
        summarySheet.addRow(row);
    }
    summarySheet.columns = [{ width: 32 }, { width: 22 }];

    // 2. ورقة أفضل المشروبات مبيعاً وربحية
    const prodSheet = workbook.addWorksheet('المشروبات الأكثر ربحاً');
    configureRtlSheet(prodSheet);
    styleHeaderRow(prodSheet.addRow(['المشروب', 'القسم', 'الكمية المباعة', 'الإيراد (ج.م)', 'التكلفة (ج.م)', 'الربح (ج.م)', 'هامش الربح %']));
    for (const p of reports.topProducts || []) {
        prodSheet.addRow([
            p.name,
            p.category,
            Number(p.qty || 0),
            Number(p.revenue || 0),
            Number(p.cost || 0),
            Number(p.profit || 0),
            Number(p.profitMargin || 0),
        ]);
    }
    prodSheet.columns.forEach((c) => { c.width = 20; });

    // 3. ورقة الفواتير
    const ordSheet = workbook.addWorksheet('سجل الفواتير');
    configureRtlSheet(ordSheet);
    styleHeaderRow(ordSheet.addRow(['رقم الفاتورة', 'الطاولة/النوع', 'الدفع', 'الموظف', 'الفرعي', 'الخصم', 'الضريبة', 'الإجمالي', 'المرتجع', 'التاريخ']));
    for (const o of orders) {
        ordSheet.addRow([
            o.orderId || o.order_id,
            o.table || o.table_name,
            o.paymentType || o.payment_type,
            o.employeeName || o.employee_name || '—',
            Number(o.subtotal || 0),
            Number(o.discountAmount || o.discount_amount || 0),
            Number(o.tax || 0),
            Number(o.total || 0),
            Number(o.returnedAmount || o.returned_amount || 0),
            o.dateFull ? new Date(o.dateFull).toLocaleString('ar-EG') : (o.date_full ? new Date(o.date_full).toLocaleString('ar-EG') : ''),
        ]);
    }
    ordSheet.columns.forEach((c) => { c.width = 18; });

    // 4. ورقة المرتجعات
    const retSheet = workbook.addWorksheet('المرتجعات');
    configureRtlSheet(retSheet);
    styleHeaderRow(retSheet.addRow(['رقم الفاتورة', 'الصنف', 'الكمية', 'سعر الوحدة', 'المسترد', 'السبب', 'الموظف', 'التاريخ']));
    for (const r of returns) {
        retSheet.addRow([
            r.orderId || r.order_id,
            r.productName || r.product_name,
            Number(r.quantity || 0),
            Number(r.unitPrice || r.unit_price || 0),
            Number(r.refundAmount || r.refund_amount || 0),
            r.reason,
            r.processedBy || r.processed_by || '—',
            r.returnDate ? new Date(r.returnDate).toLocaleString('ar-EG') : '',
        ]);
    }
    retSheet.columns.forEach((c) => { c.width = 18; });

    // 5. ورقة التدفقات النقدية
    const cfSheet = workbook.addWorksheet('التدفق النقدي');
    configureRtlSheet(cfSheet);
    styleHeaderRow(cfSheet.addRow(['النوع', 'التصنيف', 'الوصف', 'المبلغ (ج.م)', 'التاريخ']));
    for (const item of cashFlow) {
        cfSheet.addRow([
            item.type === 'INCOME' ? 'وارد (+)' : 'منصرف (-)',
            item.category,
            item.description,
            Number(item.amount || 0),
            item.date ? new Date(item.date).toLocaleString('ar-EG') : '',
        ]);
    }
    cfSheet.columns = [{ width: 16 }, { width: 22 }, { width: 38 }, { width: 16 }, { width: 22 }];

    return workbook.xlsx.writeBuffer();
}

export async function buildOrdersExcelBuffer({ orders = [], tenantName = 'ASCS Cafe' }) {
    const workbook = new ExcelJS.Workbook();
    workbook.creator = 'ASCS Cafe POS';
    const sheet = workbook.addWorksheet('الفواتير');
    configureRtlSheet(sheet);
    sheet.addRow([`سجل الفواتير — ${tenantName}`]).font = { bold: true, size: 14 };
    sheet.addRow([]);
    styleHeaderRow(sheet.addRow(['رقم الفاتورة', 'رقم الشيفت', 'الطاولة/الطلب', 'الأصناف', 'الدفع', 'الموظف', 'الفرعي', 'الخصم', 'الضريبة', 'الإجمالي', 'المرتجع', 'التاريخ']));

    for (const o of orders) {
        const itemsList = Array.isArray(o.items) ? o.items : [];
        const itemsSummary = itemsList.map((i) => `${i.name} × ${i.qty}`).join(' | ');
        sheet.addRow([
            o.orderId || o.order_id,
            o.shiftOrderNumber || o.shift_order_number || '',
            o.table || o.table_name,
            itemsSummary,
            o.paymentType || o.payment_type,
            o.employeeName || o.employee_name || '—',
            Number(o.subtotal || 0),
            Number(o.discountAmount || o.discount_amount || 0),
            Number(o.tax || 0),
            Number(o.total || 0),
            Number(o.returnedAmount || o.returned_amount || 0),
            o.dateFull ? new Date(o.dateFull).toLocaleString('ar-EG') : (o.date_full ? new Date(o.date_full).toLocaleString('ar-EG') : ''),
        ]);
    }
    sheet.columns = [
        { width: 14 }, { width: 12 }, { width: 18 }, { width: 40 },
        { width: 14 }, { width: 16 }, { width: 12 }, { width: 12 },
        { width: 12 }, { width: 14 }, { width: 12 }, { width: 22 },
    ];
    return workbook.xlsx.writeBuffer();
}
