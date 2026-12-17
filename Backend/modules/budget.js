import express from 'express';

function r2(n) {
    return Number((Number(n) || 0).toFixed(2));
}

export function isCashPaymentType(paymentType) {
    const p = String(paymentType || '').trim().toLowerCase();
    return !(p.includes('فيزا') || p.includes('card') || p.includes('محفظة') || p.includes('wallet') || p.includes('آجل') || p.includes('اجل') || p.includes('credit'));
}

export function isCreditPaymentType(paymentType) {
    const p = String(paymentType || '').trim().toLowerCase();
    return p.includes('آجل') || p.includes('اجل') || p.includes('credit');
}

export function parseDateRange(startStr, endStr) {
    let startDate = null;
    let endDate = null;
    if (startStr && String(startStr).trim()) {
        const d = new Date(String(startStr).trim());
        if (!Number.isNaN(d.getTime())) {
            if (/^\d{4}-\d{2}-\d{2}$/.test(String(startStr).trim())) {
                d.setHours(0, 0, 0, 0);
            }
            startDate = d;
        }
    }
    if (endStr && String(endStr).trim()) {
        const d = new Date(String(endStr).trim());
        if (!Number.isNaN(d.getTime())) {
            if (/^\d{4}-\d{2}-\d{2}$/.test(String(endStr).trim())) {
                d.setHours(23, 59, 59, 999);
            }
            endDate = d;
        }
    }
    return { startDate, endDate };
}

export function computeCapitalAndSummary({
    initialCapital = 0,
    cashSales = 0,
    electronicSales = 0,
    creditPaymentsReceived = 0,
    traderPaymentsReceived = 0,
    manualIncomes = 0,
    manualExpenses = 0,
    supplierPayments = 0,
    payrollOutflows = 0,
    customerRefunds = 0,
    productGrossProfit = 0,
    totalDiscounts = 0,
    supplierInvoicesTotal = 0,
}) {
    const initCap = r2(initialCapital);
    const totalCashIn = r2(cashSales + creditPaymentsReceived + traderPaymentsReceived + manualIncomes);
    const totalCashOut = r2(manualExpenses + supplierPayments + payrollOutflows + customerRefunds);
    const currentCapital = r2(initCap + totalCashIn - totalCashOut);
    const netSales = r2(cashSales + electronicSales + creditPaymentsReceived + traderPaymentsReceived - customerRefunds);
    const netProfitAfterExpenses = r2((productGrossProfit - totalDiscounts) - manualExpenses - payrollOutflows - customerRefunds);
    const supplierPayablesEstimate = r2(Math.max(0, supplierInvoicesTotal - supplierPayments));

    return {
        initialCapital: initCap,
        totalCashIn,
        totalCashOut,
        currentCapital,
        electronicSales: r2(electronicSales),
        creditPaymentsReceived: r2(creditPaymentsReceived),
        traderPaymentsReceived: r2(traderPaymentsReceived),
        netSales,
        supplierPayablesEstimate,
        netProfitAfterExpenses,
    };
}

function buildDateFilter(col, startDate, endDate, params) {
    const clauses = [];
    if (startDate) {
        params.push(startDate);
        clauses.push(`${col} >= $${params.length}`);
    }
    if (endDate) {
        params.push(endDate);
        clauses.push(`${col} <= $${params.length}`);
    }
    return clauses.length ? ` AND ${clauses.join(' AND ')}` : '';
}

export async function getBudgetReportData(pool, tenantId, { startDate = null, endDate = null } = {}) {
    const initRes = await pool.query(
        `SELECT amount::float as amount, entry_date
         FROM budget_entries
         WHERE tenant_id = $1 AND type = 'INITIAL'
         ORDER BY entry_date DESC, id DESC
         LIMIT 1`,
        [tenantId]
    );
    const initialCapital = initRes.rows[0]?.amount ?? 0;
    const initDate = initRes.rows[0]?.entry_date ? new Date(initRes.rows[0].entry_date) : null;

    const capStart = initDate && (!startDate || initDate > startDate) ? initDate : startDate;

    async function aggregateRange(rangeStart, rangeEnd) {
        const orderParams = [tenantId];
        const orderSql = `SELECT total::float, subtotal::float, COALESCE(discount_amount, 0)::float as discount_amount, payment_type, items FROM orders WHERE tenant_id = $1 ${buildDateFilter('date_full', rangeStart, rangeEnd, orderParams)}`;
        const ordersRes = await pool.query(orderSql, orderParams);

        let cashSales = 0;
        let electronicSales = 0;
        let productGrossProfit = 0;
        let totalDiscounts = 0;
        for (const o of ordersRes.rows) {
            const total = Number(o.total) || 0;
            totalDiscounts += Number(o.discount_amount) || 0;
            if (isCashPaymentType(o.payment_type)) {
                cashSales += total;
            } else if (!isCreditPaymentType(o.payment_type)) {
                electronicSales += total;
            }
            const items = Array.isArray(o.items) ? o.items : [];
            for (const it of items) {
                const qty = parseInt(it.qty, 10) || 1;
                const price = Number(it.price) || 0;
                const cost = Number(it.cost_price ?? it.costPrice ?? 0) || 0;
                productGrossProfit += (price - cost) * qty;
            }
        }

        const ordPayParams = [tenantId];
        const ordPayRes = await pool.query(
            `SELECT COALESCE(SUM(amount_paid), 0)::float as total FROM order_payments WHERE tenant_id = $1 ${buildDateFilter('payment_date', rangeStart, rangeEnd, ordPayParams)}`,
            ordPayParams
        );

        const trPayParams = [tenantId];
        const trPayRes = await pool.query(
            `SELECT COALESCE(SUM(amount_paid), 0)::float as total FROM trader_payments WHERE tenant_id = $1 ${buildDateFilter('payment_date', rangeStart, rangeEnd, trPayParams)}`,
            trPayParams
        );

        const manInParams = [tenantId];
        const manInRes = await pool.query(
            `SELECT COALESCE(SUM(amount), 0)::float as total FROM budget_entries WHERE tenant_id = $1 AND type = 'ADJUSTMENT_INCOME' ${buildDateFilter('entry_date', rangeStart, rangeEnd, manInParams)}`,
            manInParams
        );

        const manOutParams = [tenantId];
        const manOutRes = await pool.query(
            `SELECT COALESCE(SUM(amount), 0)::float as total FROM budget_entries WHERE tenant_id = $1 AND type = 'ADJUSTMENT_EXPENSE' ${buildDateFilter('entry_date', rangeStart, rangeEnd, manOutParams)}`,
            manOutParams
        );

        const supInitParams = [tenantId];
        const supInitRes = await pool.query(
            `SELECT COALESCE(SUM(amount_paid), 0)::float as total FROM purchase_invoices WHERE tenant_id = $1 ${buildDateFilter('transaction_date', rangeStart, rangeEnd, supInitParams)}`,
            supInitParams
        );

        const supPayParams = [tenantId];
        const supPayRes = await pool.query(
            `SELECT COALESCE(SUM(amount_paid), 0)::float as total FROM supplier_payments WHERE tenant_id = $1 ${buildDateFilter('payment_date', rangeStart, rangeEnd, supPayParams)}`,
            supPayParams
        );

        const payParams = [tenantId];
        const payRes = await pool.query(
            `SELECT COALESCE(SUM(amount), 0)::float as total FROM staff_transactions WHERE tenant_id = $1 AND type IN ('salary', 'advance') ${buildDateFilter('date', rangeStart, rangeEnd, payParams)}`,
            payParams
        );

        const retParams = [tenantId];
        const retRes = await pool.query(
            `SELECT COALESCE(SUM(refund_amount), 0)::float as total, COALESCE(SUM(profit_impact), 0)::float as profit_impact FROM order_returns WHERE tenant_id = $1 ${buildDateFilter('return_date', rangeStart, rangeEnd, retParams)}`,
            retParams
        );

        return {
            cashSales: r2(cashSales),
            electronicSales: r2(electronicSales),
            creditPaymentsReceived: r2(ordPayRes.rows[0]?.total),
            traderPaymentsReceived: r2(trPayRes.rows[0]?.total),
            manualIncomes: r2(manInRes.rows[0]?.total),
            manualExpenses: r2(manOutRes.rows[0]?.total),
            supplierPayments: r2((supInitRes.rows[0]?.total || 0) + (supPayRes.rows[0]?.total || 0)),
            payrollOutflows: r2(payRes.rows[0]?.total),
            customerRefunds: r2(retRes.rows[0]?.total),
            productGrossProfit: r2(productGrossProfit),
            totalDiscounts: r2(totalDiscounts),
            returnsProfitImpact: r2(retRes.rows[0]?.profit_impact),
        };
    }

    const capAgg = await aggregateRange(capStart, endDate);
    const periodAgg = await aggregateRange(startDate, endDate);

    const payablesRes = await pool.query(
        `SELECT COALESCE(SUM(remaining_amount), 0)::float as payables FROM purchase_invoices WHERE tenant_id = $1 AND is_paid = FALSE`,
        [tenantId]
    );
    const traderReceivablesRes = await pool.query(
        `SELECT COALESCE(SUM(remaining_amount), 0)::float as receivables FROM trader_transactions WHERE tenant_id = $1 AND is_paid = FALSE`,
        [tenantId]
    );
    const orderReceivablesRes = await pool.query(
        `SELECT COALESCE(SUM(GREATEST(0, total - COALESCE(returned_amount, 0) - COALESCE(paid_amount, 0))), 0)::float as receivables
         FROM orders WHERE tenant_id = $1 AND is_paid = FALSE`,
        [tenantId]
    );

    const capitalCalc = computeCapitalAndSummary({
        initialCapital,
        ...capAgg,
    });
    const periodCalc = computeCapitalAndSummary({
        initialCapital,
        ...periodAgg,
    });

    return {
        period: {
            from: startDate ? startDate.toISOString().split('T')[0] : 'البداية',
            to: endDate ? endDate.toISOString().split('T')[0] : 'اليوم',
        },
        capital: {
            initial: capitalCalc.initialCapital,
            current: capitalCalc.currentCapital,
            totalCashIn: capitalCalc.totalCashIn,
            totalCashOut: capitalCalc.totalCashOut,
        },
        summary: {
            cashSales: periodAgg.cashSales,
            electronicSales: periodAgg.electronicSales,
            netSales: periodCalc.netSales,
            manualIncomes: periodAgg.manualIncomes,
            manualExpenses: periodAgg.manualExpenses,
            supplierPayments: periodAgg.supplierPayments,
            payrollExpenses: periodAgg.payrollOutflows,
            customerRefunds: periodAgg.customerRefunds,
            grossProfit: r2(periodAgg.productGrossProfit - periodAgg.totalDiscounts - periodAgg.returnsProfitImpact),
            netProfit: periodCalc.netProfitAfterExpenses,
            totalExpenses: r2(periodAgg.manualExpenses + periodAgg.payrollOutflows),
        },
        balanceSheet: {
            payables: r2(payablesRes.rows[0]?.payables),
            receivables: r2((traderReceivablesRes.rows[0]?.receivables || 0) + (orderReceivablesRes.rows[0]?.receivables || 0)),
            traderReceivables: r2(traderReceivablesRes.rows[0]?.receivables),
            customerReceivables: r2(orderReceivablesRes.rows[0]?.receivables),
        },
    };
}

export async function getCashFlowDetailsData(pool, tenantId, { startDate = null, endDate = null } = {}) {
    const flow = [];

    const orderParams = [tenantId];
    const ordersRes = await pool.query(
        `SELECT order_id, total::float, payment_type, date_full FROM orders WHERE tenant_id = $1 ${buildDateFilter('date_full', startDate, endDate, orderParams)}`,
        orderParams
    );
    for (const o of ordersRes.rows) {
        if (isCreditPaymentType(o.payment_type)) continue;
        const isCash = isCashPaymentType(o.payment_type);
        flow.push({
            type: 'INCOME',
            category: isCash ? 'مبيعات نقدية' : `مبيعات (${o.payment_type || 'إلكتروني'})`,
            description: `فاتورة رقم #${o.order_id}`,
            amount: r2(o.total),
            date: o.date_full,
        });
    }

    const ordPayParams = [tenantId];
    const ordPayRes = await pool.query(
        `SELECT op.id, op.order_id, op.amount_paid::float, op.payment_date, o.customer_name
         FROM order_payments op
         LEFT JOIN orders o ON o.tenant_id = op.tenant_id AND o.order_id = op.order_id
         WHERE op.tenant_id = $1 ${buildDateFilter('op.payment_date', startDate, endDate, ordPayParams)}`,
        ordPayParams
    );
    for (const op of ordPayRes.rows) {
        flow.push({
            type: 'INCOME',
            category: 'تحصيل آجل',
            description: `دفعة من العميل ${op.customer_name || ''} (فاتورة #${op.order_id})`.trim(),
            amount: r2(op.amount_paid),
            date: op.payment_date,
        });
    }

    const trPayParams = [tenantId];
    const trPayRes = await pool.query(
        `SELECT tp.id, tp.trader_transaction_id, tp.amount_paid::float, tp.payment_date, t.name as trader_name
         FROM trader_payments tp
         JOIN trader_transactions tt ON tt.id = tp.trader_transaction_id
         JOIN traders t ON t.id = tt.trader_id
         WHERE tp.tenant_id = $1 ${buildDateFilter('tp.payment_date', startDate, endDate, trPayParams)}`,
        trPayParams
    );
    for (const tp of trPayRes.rows) {
        flow.push({
            type: 'INCOME',
            category: 'تحصيل تجار',
            description: `دفعة من التاجر: ${tp.trader_name} - معاملة #${tp.trader_transaction_id}`,
            amount: r2(tp.amount_paid),
            date: tp.payment_date,
        });
    }

    const manParams = [tenantId];
    const manRes = await pool.query(
        `SELECT id, type, category, amount::float, description, entry_date
         FROM budget_entries
         WHERE tenant_id = $1 AND type IN ('ADJUSTMENT_INCOME', 'ADJUSTMENT_EXPENSE') ${buildDateFilter('entry_date', startDate, endDate, manParams)}`,
        manParams
    );
    for (const e of manRes.rows) {
        flow.push({
            type: e.type === 'ADJUSTMENT_INCOME' ? 'INCOME' : 'EXPENSE',
            category: e.category || (e.type === 'ADJUSTMENT_INCOME' ? 'إيراد يدوي' : 'مصروف يدوي'),
            description: e.description || (e.type === 'ADJUSTMENT_INCOME' ? 'إيراد يدوي' : 'مصروف يدوي'),
            amount: r2(e.amount),
            date: e.entry_date,
        });
    }

    const supInitParams = [tenantId];
    const supInitRes = await pool.query(
        `SELECT pi.id, pi.amount_paid::float, pi.transaction_date, s.name as supplier_name
         FROM purchase_invoices pi
         JOIN suppliers s ON s.id = pi.supplier_id
         WHERE pi.tenant_id = $1 AND pi.amount_paid > 0 ${buildDateFilter('pi.transaction_date', startDate, endDate, supInitParams)}`,
        supInitParams
    );
    for (const s of supInitRes.rows) {
        flow.push({
            type: 'EXPENSE',
            category: 'مشتريات موردين (دفعة مقدمة)',
            description: `فاتورة شراء #${s.id} - المورد: ${s.supplier_name}`,
            amount: r2(s.amount_paid),
            date: s.transaction_date,
        });
    }

    const supPayParams = [tenantId];
    const supPayRes = await pool.query(
        `SELECT sp.id, sp.amount_paid::float, sp.payment_date, pi.id as invoice_id, s.name as supplier_name
         FROM supplier_payments sp
         JOIN purchase_invoices pi ON pi.id = sp.purchase_invoice_id
         JOIN suppliers s ON s.id = pi.supplier_id
         WHERE sp.tenant_id = $1 ${buildDateFilter('sp.payment_date', startDate, endDate, supPayParams)}`,
        supPayParams
    );
    for (const p of supPayRes.rows) {
        flow.push({
            type: 'EXPENSE',
            category: 'سداد موردين',
            description: `سداد فاتورة #${p.invoice_id} - المورد: ${p.supplier_name}`,
            amount: r2(p.amount_paid),
            date: p.payment_date,
        });
    }

    const payParams = [tenantId];
    const payRes = await pool.query(
        `SELECT st.id, st.type, st.amount::float, st.date, st.created_at, s.name as staff_name
         FROM staff_transactions st
         JOIN staff s ON s.id = st.staff_id
         WHERE st.tenant_id = $1 AND st.type IN ('salary', 'advance') ${buildDateFilter('st.date', startDate, endDate, payParams)}`,
        payParams
    );
    for (const p of payRes.rows) {
        flow.push({
            type: 'EXPENSE',
            category: p.type === 'advance' ? 'سلفة موظف' : 'صرف راتب',
            description: `${p.type === 'advance' ? 'سلفة' : 'راتب'} الموظف: ${p.staff_name}`,
            amount: r2(p.amount),
            date: p.date || p.created_at,
        });
    }

    const retParams = [tenantId];
    const retRes = await pool.query(
        `SELECT id, order_id, product_name, refund_amount::float, return_date
         FROM order_returns
         WHERE tenant_id = $1 AND refund_amount > 0 ${buildDateFilter('return_date', startDate, endDate, retParams)}`,
        retParams
    );
    for (const r of retRes.rows) {
        flow.push({
            type: 'EXPENSE',
            category: 'مرتجعات عملاء',
            description: `مرتجع ${r.product_name} (فاتورة #${r.order_id})`,
            amount: r2(r.refund_amount),
            date: r.return_date,
        });
    }

    flow.sort((a, b) => new Date(b.date).getTime() - new Date(a.date).getTime());
    return flow;
}

export function createBudgetRouter({
    pool,
    isAuthenticated,
    requireBudgetPerm,
    parsePositiveInt,
    parsePagination,
    sendPaginatedArray,
}) {
    const router = express.Router();

    router.get('/api/budget/report', isAuthenticated, requireBudgetPerm, async (req, res) => {
        try {
            const { startDate, endDate } = parseDateRange(req.query.startDate, req.query.endDate);
            const report = await getBudgetReportData(pool, req.tenantId, { startDate, endDate });
            res.json(report);
        } catch (err) {
            console.error('Budget report error:', err);
            res.status(500).json({ error: 'خطأ في حساب تقرير الخزينة والميزانية' });
        }
    });

    router.post('/api/budget/initial', isAuthenticated, requireBudgetPerm, async (req, res) => {
        try {
            const amount = parseFloat(req.body?.amount);
            if (!Number.isFinite(amount) || amount < 0) {
                return res.status(400).json({ error: 'يرجى إدخال قيمة رأس مال صحيحة' });
            }
            const desc = String(req.body?.description || 'تحديد رأس المال المبدئي').trim();
            const inserted = await pool.query(
                `INSERT INTO budget_entries (tenant_id, type, amount, category, description, entry_date, created_by)
                 VALUES ($1, 'INITIAL', $2, 'رأس المال', $3, NOW(), $4)
                 RETURNING id, type, amount::float, category, description, entry_date as "entryDate", created_by as "createdBy"`,
                [req.tenantId, r2(amount), desc, req.session?.user || null]
            );
            res.json({ success: true, entry: inserted.rows[0] });
        } catch (err) {
            res.status(500).json({ error: 'خطأ في تحديد رأس المال' });
        }
    });

    router.get('/api/budget/entries', isAuthenticated, requireBudgetPerm, async (req, res) => {
        try {
            const pagination = parsePagination(req.query, 50, 200);
            const { startDate, endDate } = parseDateRange(req.query.startDate, req.query.endDate);
            const params = [req.tenantId];
            let where = `WHERE tenant_id = $1 AND type IN ('ADJUSTMENT_INCOME', 'ADJUSTMENT_EXPENSE')`;
            if (req.query.type === 'ADJUSTMENT_INCOME' || req.query.type === 'ADJUSTMENT_EXPENSE') {
                params.push(req.query.type);
                where += ` AND type = $${params.length}`;
            }
            where += buildDateFilter('entry_date', startDate, endDate, params);

            const countQ = await pool.query(`SELECT COUNT(*)::int as total FROM budget_entries ${where}`, params);
            const total = countQ.rows[0]?.total || 0;

            const dataParams = [...params, pagination.limit, pagination.offset];
            const rowsQ = await pool.query(
                `SELECT id, type, amount::float, category, description, entry_date as "entryDate", created_by as "createdBy"
                 FROM budget_entries
                 ${where}
                 ORDER BY entry_date DESC, id DESC
                 LIMIT $${params.length + 1} OFFSET $${params.length + 2}`,
                dataParams
            );
            return sendPaginatedArray(res, req, rowsQ.rows, total, pagination);
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب سجل حركات الخزينة' });
        }
    });

    router.post('/api/budget/entries', isAuthenticated, requireBudgetPerm, async (req, res) => {
        try {
            const { type, amount, category, description, entryDate } = req.body || {};
            if (type !== 'ADJUSTMENT_INCOME' && type !== 'ADJUSTMENT_EXPENSE') {
                return res.status(400).json({ error: 'نوع الحركة غير صحيح (إيراد أو مصروف)' });
            }
            const parsedAmount = parseFloat(amount);
            if (!Number.isFinite(parsedAmount) || parsedAmount <= 0) {
                return res.status(400).json({ error: 'يجب إدخال مبلغ أكبر من الصفر' });
            }
            const cleanCat = String(category || (type === 'ADJUSTMENT_INCOME' ? 'إيراد يدوي' : 'مصروف تشغيل')).trim();
            const cleanDesc = String(description || cleanCat).trim();
            const parsedDate = entryDate ? new Date(entryDate) : new Date();
            const finalDate = Number.isNaN(parsedDate.getTime()) ? new Date() : parsedDate;

            const inserted = await pool.query(
                `INSERT INTO budget_entries (tenant_id, type, amount, category, description, entry_date, created_by)
                 VALUES ($1, $2, $3, $4, $5, $6, $7)
                 RETURNING id, type, amount::float, category, description, entry_date as "entryDate", created_by as "createdBy"`,
                [req.tenantId, type, r2(parsedAmount), cleanCat, cleanDesc, finalDate, req.session?.user || null]
            );
            res.json({ success: true, entry: inserted.rows[0] });
        } catch (err) {
            res.status(500).json({ error: 'خطأ في تسجيل الحركة المالية' });
        }
    });

    router.delete('/api/budget/entries/:id', isAuthenticated, requireBudgetPerm, async (req, res) => {
        try {
            const id = parsePositiveInt(req.params.id);
            if (!id) return res.status(400).json({ error: 'معرف الحركة غير صحيح' });
            const del = await pool.query(
                `DELETE FROM budget_entries WHERE tenant_id = $1 AND id = $2 RETURNING id`,
                [req.tenantId, id]
            );
            if (del.rowCount === 0) return res.status(404).json({ error: 'الحركة المالية غير موجودة' });
            res.json({ success: true, message: 'تم حذف الحركة المالية بنجاح' });
        } catch (err) {
            res.status(500).json({ error: 'خطأ في حذف الحركة المالية' });
        }
    });

    router.get('/api/budget/cash-flow', isAuthenticated, requireBudgetPerm, async (req, res) => {
        try {
            const { startDate, endDate } = parseDateRange(req.query.startDate, req.query.endDate);
            const items = await getCashFlowDetailsData(pool, req.tenantId, { startDate, endDate });
            res.json(items);
        } catch (err) {
            console.error('Cash flow error:', err);
            res.status(500).json({ error: 'خطأ في جلب تفاصيل التدفقات النقدية' });
        }
    });

    return router;
}
