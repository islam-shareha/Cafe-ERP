import test from 'node:test';
import assert from 'node:assert/strict';
import { computePayrollSummary, validatePayrollPayment, normalizeCycle } from '../modules/payroll.js';
import { computeCapitalAndSummary } from '../modules/budget.js';
import { computeReturnItemAmounts } from '../modules/returns.js';
import { validatePurchaseInvoiceInput, validateSupplierPaymentInput } from '../modules/suppliers.js';
import { sanitizeDraftPayload } from '../modules/drafts.js';
import { buildReportsExcelBuffer, buildOrdersExcelBuffer } from '../modules/reports_export.js';

test('payroll summary accounts for bonuses in netDue and blocks overpayment or double settlement', () => {
  const summary = computePayrollSummary(5000, [
    { type: 'advance', amount: 1000 },
    { type: 'bonus', amount: 500 },
    { type: 'deduction', amount: 200 },
    { type: 'salary', amount: 1500 },
  ]);

  assert.equal(summary.baseSalary, 5000);
  assert.equal(summary.totalAdvances, 1000);
  assert.equal(summary.totalBonuses, 500);
  assert.equal(summary.totalDeductions, 200);
  assert.equal(summary.totalSalaryPayments, 1500);
  assert.equal(summary.netSalaryDue, 5300);
  assert.equal(summary.totalPaid, 2500);
  assert.equal(summary.remainingSalary, 2800);
  assert.equal(summary.isSettled, false);

  const tooMuch = validatePayrollPayment(summary, 'salary', 3000);
  assert.equal(tooMuch.ok, false);

  const valid = validatePayrollPayment(summary, 'salary', 2800);
  assert.equal(valid.ok, true);

  const settledSummary = computePayrollSummary(5000, [
    { type: 'advance', amount: 1000 },
    { type: 'bonus', amount: 500 },
    { type: 'deduction', amount: 200 },
    { type: 'salary', amount: 4300 },
  ]);
  assert.equal(settledSummary.isSettled, true);
  assert.equal(validatePayrollPayment(settledSummary, 'advance', 100).ok, false);

  assert.deepEqual(normalizeCycle(null, null, '2026-12-04'), { year: 2026, month: 12 });
});

test('budget computeCapitalAndSummary reconciles cash inflows, outflows, and operational net profit', () => {
  const res = computeCapitalAndSummary({
    initialCapital: 10000,
    cashSales: 4000,
    electronicSales: 1500,
    manualIncomes: 500,
    manualExpenses: 1200,
    supplierPayments: 800,
    payrollOutflows: 1000,
    customerRefunds: 150,
    productGrossProfit: 3200,
    totalDiscounts: 200,
    supplierInvoicesTotal: 2000,
  });

  assert.equal(res.totalCashIn, 4500);
  assert.equal(res.totalCashOut, 3150);
  assert.equal(res.currentCapital, 11350);
  assert.equal(res.supplierPayablesEstimate, 1200);
  assert.equal(res.netProfitAfterExpenses, 650); // (3200 - 200) - 1200 - 1000 - 150
});

test('returns scales unit price cleanly on discounted invoice and blocks cumulative over-return', () => {
  const res = computeReturnItemAmounts({
    orderedQty: 3,
    previouslyReturnedQty: 1,
    returnQty: 1,
    unitPrice: 100,
    unitCost: 40,
    orderSubtotal: 200,
    orderDiscountAmount: 20,
  });

  assert.equal(res.effectiveUnitPrice, 90);
  assert.equal(res.totalReturnAmount, 90);
  assert.equal(res.profitImpact, 50);

  assert.throws(() => {
    computeReturnItemAmounts({
      orderedQty: 2,
      previouslyReturnedQty: 2,
      returnQty: 1,
      unitPrice: 100,
      unitCost: 40,
      orderSubtotal: 200,
      orderDiscountAmount: 0,
    });
  }, /أكبر من الكمية المتاحة/);
});

test('supplier purchase & payment validation rejects empty items and overpayment', () => {
  assert.throws(() => validatePurchaseInvoiceInput({ supplierId: 1, items: [], amountPaid: 0 }), /صنف واحد/);
  assert.throws(
    () => validatePurchaseInvoiceInput({
      supplierId: 1,
      items: [{ materialId: 2, quantity: 5, unitCost: 100 }],
      amountPaid: 600,
    }),
    /أكبر من إجمالي/
  );

  const valid = validatePurchaseInvoiceInput({
    supplierId: 1,
    items: [{ materialId: 2, quantity: 5, unitCost: 100 }],
    amountPaid: 200,
  });
  assert.equal(valid.totalAmount, 500);
  assert.equal(valid.remainingAmount, 300);
  assert.equal(valid.isPaid, false);

  assert.throws(() => validateSupplierPaymentInput(300, false, 400), /أكبر من المتبقي/);
  assert.throws(() => validateSupplierPaymentInput(0, true, 10), /مسددة بالكامل/);
});

test('draft payload sanitizer preserves items, discount flags, and rejects empty drafts', () => {
  assert.throws(() => sanitizeDraftPayload({ items: [] }), /السلة فارغة/);
  const clean = sanitizeDraftPayload({
    table: 'طاولة 4',
    paymentType: 'فيزا',
    discountValue: -5,
    discountIsPercent: false,
    items: [{ id: 1, name: 'لاتيه', price: 55, qty: 2 }],
    title: 'طلب طاولة 4',
  });
  assert.equal(clean.tableName, 'طاولة 4');
  assert.equal(clean.discountValue, 0);
  assert.equal(clean.discountIsPercent, false);
  assert.equal(clean.items.length, 1);
});

test('excel export builders generate valid xlsx ZIP buffers', async () => {
  const orders = [
    {
      orderId: '1001',
      table: 'طاولة 2',
      paymentType: 'كاش',
      employeeName: 'mohamed',
      subtotal: 100,
      discountAmount: 10,
      tax: 9,
      total: 99,
      dateFull: new Date().toISOString(),
      items: [{ id: 1, name: 'قهوة تركي', qty: 2, price: 50, cost_price: 15 }],
    },
  ];
  const reportsBuf = await buildReportsExcelBuffer({
    tenantName: 'ASCS Cafe',
    reports: {
      dailySales: 99,
      dailyCost: 30,
      dailyProfit: 69,
      monthlySales: 99,
      monthlyCost: 30,
      monthlyProfit: 69,
      yearlySales: 99,
      yearlyCost: 30,
      yearlyProfit: 69,
      periodExpenses: 10,
      periodPayroll: 20,
      periodReturns: 0,
      periodNetProfit: 39,
      topProducts: [{ name: 'قهوة تركي', category: 'hot_drinks', qty: 2, revenue: 100, cost: 30, profit: 70, profitMargin: 70 }],
    },
    orders,
    returns: [],
    cashFlow: [{ type: 'INCOME', category: 'مبيعات نقدية', description: 'فاتورة #1001', amount: 99, date: new Date().toISOString() }],
  });
  assert.ok(Buffer.isBuffer(reportsBuf) && reportsBuf.length > 500);
  assert.equal(reportsBuf.subarray(0, 2).toString('ascii'), 'PK');

  const ordersBuf = await buildOrdersExcelBuffer({ orders, tenantName: 'ASCS Cafe' });
  assert.ok(Buffer.isBuffer(ordersBuf) && ordersBuf.length > 500);
  assert.equal(ordersBuf.subarray(0, 2).toString('ascii'), 'PK');
});
