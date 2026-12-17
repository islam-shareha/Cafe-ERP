import express from 'express';

function r2(n) {
    return Number((Number(n) || 0).toFixed(2));
}

export function validatePurchaseInvoiceInput({ supplierId, items, amountPaid = 0 }) {
    const supId = parseInt(supplierId, 10);
    if (!Number.isInteger(supId) || supId <= 0) {
        throw new Error('معرف المورد غير صحيح');
    }
    if (!Array.isArray(items) || items.length === 0) {
        throw new Error('يجب أن تحتوي الفاتورة على صنف واحد على الأقل');
    }

    let totalAmount = 0;
    const normalizedItems = [];
    for (const item of items) {
        const materialId = item.materialId !== undefined && item.materialId !== null
            ? parseInt(item.materialId, 10)
            : (item.material_id !== undefined && item.material_id !== null ? parseInt(item.material_id, 10) : null);
        const productCode = item.productCode !== undefined && item.productCode !== null
            ? parseInt(item.productCode, 10)
            : (item.product_code !== undefined && item.product_code !== null ? parseInt(item.product_code, 10) : null);
        const quantity = Number(item.quantity);
        const unitCost = Number(item.unitCost ?? item.unit_cost ?? 0);
        if ((!Number.isInteger(materialId) || materialId <= 0) && (!Number.isInteger(productCode) || productCode <= 0)) {
            throw new Error('معرف المادة الخام أو المنتج غير صحيح');
        }
        if (!Number.isFinite(quantity) || quantity <= 0) {
            throw new Error('الكمية المشتراة يجب أن تكون أكبر من الصفر');
        }
        if (!Number.isFinite(unitCost) || unitCost < 0) {
            throw new Error('تكلفة الوحدة لا يمكن أن تكون سالبة');
        }
        const lineTotal = r2(quantity * unitCost);
        totalAmount += lineTotal;
        normalizedItems.push({
            materialId: Number.isInteger(materialId) && materialId > 0 ? materialId : null,
            productCode: Number.isInteger(productCode) && productCode > 0 ? productCode : null,
            itemType: Number.isInteger(productCode) && productCode > 0 ? 'product' : 'material',
            quantity: Number(quantity.toFixed(3)),
            unitCost: Number(unitCost.toFixed(4)),
            totalCost: lineTotal,
        });
    }

    totalAmount = r2(totalAmount);
    const paid = r2(amountPaid);
    if (paid < 0) {
        throw new Error('المبلغ المدفوع غير صحيح');
    }
    if (paid > totalAmount + 0.01) {
        throw new Error('المبلغ المدفوع أكبر من إجمالي فاتورة الشراء');
    }
    const remainingAmount = r2(Math.max(0, totalAmount - paid));
    const isPaid = remainingAmount <= 0.01;

    return { supplierId: supId, items: normalizedItems, totalAmount, amountPaid: paid, remainingAmount, isPaid };
}

export function validateSupplierPaymentInput(remainingAmount, isPaid, amountPaid) {
    if (isPaid) {
        throw new Error('هذه الفاتورة مسددة بالكامل بالفعل');
    }
    const amt = r2(amountPaid);
    if (!Number.isFinite(amt) || amt <= 0) {
        throw new Error('مبلغ السداد يجب أن يكون أكبر من الصفر');
    }
    if (amt > Number(remainingAmount) + 0.01) {
        throw new Error(`المبلغ المدفوع (${amt.toFixed(2)}) أكبر من المتبقي (${Number(remainingAmount).toFixed(2)})`);
    }
    return amt;
}

export function createSuppliersRouter({
    pool,
    isAuthenticated,
    requireSupplierPerm,
    parsePositiveInt,
    parsePagination,
    sendPaginatedArray,
}) {
    const router = express.Router();

    router.get('/api/suppliers', isAuthenticated, requireSupplierPerm, async (req, res) => {
        try {
            const pagination = parsePagination(req.query, 50, 200);
            const countQ = await pool.query('SELECT COUNT(*)::int as total FROM suppliers WHERE tenant_id = $1', [req.tenantId]);
            const total = countQ.rows[0]?.total || 0;

            const q = await pool.query(
                `SELECT s.id, s.name, s.phone, s.address, s.notes, s.last_transaction_date as "lastTransactionDate",
                        COUNT(pi.id)::int as "invoicesCount",
                        COALESCE(SUM(pi.total_amount), 0)::float as "totalPurchases",
                        COALESCE(SUM(pi.amount_paid), 0)::float as "totalPaid",
                        COALESCE(SUM(pi.remaining_amount), 0)::float as "totalRemaining"
                 FROM suppliers s
                 LEFT JOIN purchase_invoices pi ON pi.supplier_id = s.id AND pi.tenant_id = s.tenant_id
                 WHERE s.tenant_id = $1
                 GROUP BY s.id
                 ORDER BY s.name ASC
                 LIMIT $2 OFFSET $3`,
                [req.tenantId, pagination.limit, pagination.offset]
            );
            return sendPaginatedArray(res, req, q.rows, total, pagination);
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب قائمة الموردين' });
        }
    });

    router.get('/api/suppliers/:id', isAuthenticated, requireSupplierPerm, async (req, res) => {
        try {
            const id = parsePositiveInt(req.params.id);
            if (!id) return res.status(400).json({ error: 'معرف المورد غير صحيح' });

            const supQ = await pool.query(
                `SELECT id, name, phone, address, notes, last_transaction_date as "lastTransactionDate"
                 FROM suppliers WHERE tenant_id = $1 AND id = $2`,
                [req.tenantId, id]
            );
            if (supQ.rows.length === 0) return res.status(404).json({ error: 'المورد غير موجود' });

            const invQ = await pool.query(
                `SELECT id, supplier_id as "supplierId", invoice_number as "invoiceNumber",
                        total_amount::float as "totalAmount", amount_paid::float as "amountPaid",
                        remaining_amount::float as "remainingAmount", is_paid as "isPaid",
                        TO_CHAR(due_date, 'YYYY-MM-DD') as "dueDate", notes, transaction_date as "transactionDate"
                 FROM purchase_invoices
                 WHERE tenant_id = $1 AND supplier_id = $2
                 ORDER BY transaction_date DESC, id DESC`,
                [req.tenantId, id]
            );

            res.json({ ...supQ.rows[0], invoices: invQ.rows });
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب تفاصيل المورد' });
        }
    });

    router.post('/api/suppliers', isAuthenticated, requireSupplierPerm, async (req, res) => {
        try {
            const name = String(req.body?.name || '').trim();
            if (!name) return res.status(400).json({ error: 'اسم المورد مطلوب' });
            const phone = String(req.body?.phone || '').trim() || null;
            const address = String(req.body?.address || '').trim() || null;
            const notes = String(req.body?.notes || '').trim() || null;

            const dup = await pool.query('SELECT id FROM suppliers WHERE tenant_id = $1 AND LOWER(name) = LOWER($2)', [req.tenantId, name]);
            if (dup.rows.length > 0) return res.status(409).json({ error: 'اسم المورد مسجل بالفعل' });

            const ins = await pool.query(
                `INSERT INTO suppliers (tenant_id, name, phone, address, notes)
                 VALUES ($1, $2, $3, $4, $5)
                 RETURNING id, name, phone, address, notes`,
                [req.tenantId, name, phone, address, notes]
            );
            res.json({ success: true, supplier: ins.rows[0] });
        } catch (err) {
            res.status(500).json({ error: 'خطأ في إضافة المورد' });
        }
    });

    router.put('/api/suppliers/:id', isAuthenticated, requireSupplierPerm, async (req, res) => {
        try {
            const id = parsePositiveInt(req.params.id);
            if (!id) return res.status(400).json({ error: 'معرف المورد غير صحيح' });
            const { name, phone, address, notes } = req.body || {};

            const upd = await pool.query(
                `UPDATE suppliers
                 SET name = COALESCE($1, name),
                     phone = COALESCE($2, phone),
                     address = COALESCE($3, address),
                     notes = COALESCE($4, notes),
                     updated_at = NOW()
                 WHERE tenant_id = $5 AND id = $6
                 RETURNING id, name, phone, address, notes`,
                [name?.trim() || null, phone !== undefined ? String(phone).trim() : null, address !== undefined ? String(address).trim() : null, notes !== undefined ? String(notes).trim() : null, req.tenantId, id]
            );
            if (upd.rowCount === 0) return res.status(404).json({ error: 'المورد غير موجود' });
            res.json({ success: true, supplier: upd.rows[0] });
        } catch (err) {
            res.status(500).json({ error: 'خطأ في تحديث بيانات المورد' });
        }
    });

    router.delete('/api/suppliers/:id', isAuthenticated, requireSupplierPerm, async (req, res) => {
        try {
            const id = parsePositiveInt(req.params.id);
            if (!id) return res.status(400).json({ error: 'معرف المورد غير صحيح' });

            const countQ = await pool.query('SELECT COUNT(*)::int as c FROM purchase_invoices WHERE tenant_id = $1 AND supplier_id = $2', [req.tenantId, id]);
            if ((countQ.rows[0]?.c || 0) > 0) {
                return res.status(409).json({ error: 'لا يمكن حذف المورد لوجود فواتير مشتريات مرتبطة به' });
            }
            const del = await pool.query('DELETE FROM suppliers WHERE tenant_id = $1 AND id = $2 RETURNING id', [req.tenantId, id]);
            if (del.rowCount === 0) return res.status(404).json({ error: 'المورد غير موجود' });
            res.json({ success: true, message: 'تم حذف المورد بنجاح' });
        } catch (err) {
            res.status(500).json({ error: 'خطأ في حذف المورد' });
        }
    });

    router.get('/api/purchases', isAuthenticated, requireSupplierPerm, async (req, res) => {
        try {
            const pagination = parsePagination(req.query, 50, 200);
            const params = [req.tenantId];
            let where = 'WHERE pi.tenant_id = $1';
            if (req.query.supplierId) {
                const sid = parsePositiveInt(req.query.supplierId);
                if (sid) {
                    params.push(sid);
                    where += ` AND pi.supplier_id = $${params.length}`;
                }
            }
            const countQ = await pool.query(`SELECT COUNT(*)::int as total FROM purchase_invoices pi ${where}`, params);
            const total = countQ.rows[0]?.total || 0;

            const dataParams = [...params, pagination.limit, pagination.offset];
            const rowsQ = await pool.query(
                `SELECT pi.id, pi.supplier_id as "supplierId", s.name as "supplierName",
                        pi.invoice_number as "invoiceNumber",
                        pi.total_amount::float as "totalAmount",
                        pi.amount_paid::float as "amountPaid",
                        pi.remaining_amount::float as "remainingAmount",
                        pi.is_paid as "isPaid",
                        TO_CHAR(pi.due_date, 'YYYY-MM-DD') as "dueDate",
                        pi.notes, pi.transaction_date as "transactionDate",
                        COALESCE((
                            SELECT json_agg(json_build_object(
                                'id', pii.id,
                                'materialId', pii.material_id,
                                'productCode', pii.product_code,
                                'itemType', COALESCE(pii.item_type, 'material'),
                                'materialName', pii.material_name,
                                'unit', pii.unit,
                                'quantity', pii.quantity::float,
                                'unitCost', pii.unit_cost::float,
                                'totalCost', pii.total_cost::float
                            ) ORDER BY pii.id ASC)
                            FROM purchase_invoice_items pii
                            WHERE pii.purchase_invoice_id = pi.id
                        ), '[]'::json) as items
                 FROM purchase_invoices pi
                 JOIN suppliers s ON s.id = pi.supplier_id
                 ${where}
                 ORDER BY pi.transaction_date DESC, pi.id DESC
                 LIMIT $${params.length + 1} OFFSET $${params.length + 2}`,
                dataParams
            );
            return sendPaginatedArray(res, req, rowsQ.rows, total, pagination);
        } catch (err) {
            console.error('Error listing purchases:', err);
            res.status(500).json({ error: 'خطأ في جلب فواتير المشتريات' });
        }
    });

    router.post('/api/purchases', isAuthenticated, requireSupplierPerm, async (req, res) => {
        const client = await pool.connect();
        try {
            const parsed = validatePurchaseInvoiceInput({
                supplierId: req.body?.supplierId ?? req.body?.supplier_id,
                items: req.body?.items,
                amountPaid: req.body?.amountPaid ?? req.body?.amount_paid ?? 0,
            });
            const invoiceNumber = String(req.body?.invoiceNumber || '').trim() || null;
            const dueDate = req.body?.dueDate || null;
            const notes = String(req.body?.notes || '').trim() || null;

            await client.query('BEGIN');

            const supCheck = await client.query('SELECT id, name FROM suppliers WHERE tenant_id = $1 AND id = $2 FOR UPDATE', [req.tenantId, parsed.supplierId]);
            if (supCheck.rows.length === 0) {
                await client.query('ROLLBACK');
                return res.status(404).json({ error: 'المورد غير موجود' });
            }

            const invIns = await client.query(
                `INSERT INTO purchase_invoices (
                    tenant_id, supplier_id, invoice_number, total_amount, amount_paid, remaining_amount, is_paid, due_date, notes, created_by
                ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
                 RETURNING id, supplier_id as "supplierId", invoice_number as "invoiceNumber",
                           total_amount::float as "totalAmount", amount_paid::float as "amountPaid",
                           remaining_amount::float as "remainingAmount", is_paid as "isPaid",
                           transaction_date as "transactionDate"`,
                [req.tenantId, parsed.supplierId, invoiceNumber, parsed.totalAmount, parsed.amountPaid, parsed.remainingAmount, parsed.isPaid, dueDate, notes, req.session?.user || null]
            );
            const invoice = invIns.rows[0];

            for (const item of parsed.items) {
                if (item.itemType === 'product' && item.productCode) {
                    const prodRes = await client.query(
                        `SELECT product_code, name, main_warehouse_id FROM products WHERE tenant_id = $1 AND product_code = $2 FOR UPDATE`,
                        [req.tenantId, item.productCode]
                    );
                    if (prodRes.rows.length === 0) {
                        throw new Error(`المنتج رقم ${item.productCode} غير موجود`);
                    }
                    const prod = prodRes.rows[0];
                    const intQty = Math.round(item.quantity);
                    await client.query(
                        `INSERT INTO purchase_invoice_items (purchase_invoice_id, material_id, product_code, item_type, material_name, unit, quantity, unit_cost, total_cost)
                         VALUES ($1, NULL, $2, 'product', $3, 'قطعة', $4, $5, $6)`,
                        [invoice.id, prod.product_code, prod.name, item.quantity, item.unitCost, item.totalCost]
                    );
                    await client.query(
                        `UPDATE products
                         SET stock = stock + $1,
                             cost_price = CASE WHEN $2 > 0 THEN $2 ELSE cost_price END
                         WHERE tenant_id = $3 AND product_code = $4`,
                        [intQty, item.unitCost, req.tenantId, prod.product_code]
                    );
                    if (prod.main_warehouse_id) {
                        await client.query(
                            `INSERT INTO warehouse_products (tenant_id, warehouse_id, product_code, quantity)
                             VALUES ($1, $2, $3, $4)
                             ON CONFLICT (tenant_id, warehouse_id, product_code)
                             DO UPDATE SET quantity = warehouse_products.quantity + EXCLUDED.quantity`,
                            [req.tenantId, prod.main_warehouse_id, prod.product_code, intQty]
                        );
                    }
                } else {
                    const matRes = await client.query(
                        `SELECT id, name, unit FROM raw_materials WHERE tenant_id = $1 AND id = $2 FOR UPDATE`,
                        [req.tenantId, item.materialId]
                    );
                    if (matRes.rows.length === 0) {
                        throw new Error(`المادة الخام رقم ${item.materialId} غير موجودة`);
                    }
                    const mat = matRes.rows[0];
                    await client.query(
                        `INSERT INTO purchase_invoice_items (purchase_invoice_id, material_id, product_code, item_type, material_name, unit, quantity, unit_cost, total_cost)
                         VALUES ($1, $2, NULL, 'material', $3, $4, $5, $6, $7)`,
                        [invoice.id, mat.id, mat.name, mat.unit, item.quantity, item.unitCost, item.totalCost]
                    );

                    await client.query(
                        `UPDATE raw_materials
                         SET quantity = ROUND((quantity + $1)::numeric, 3),
                             price_per_kg = CASE WHEN $2 > 0 THEN $2 ELSE price_per_kg END,
                             updated_at = NOW()
                         WHERE tenant_id = $3 AND id = $4`,
                        [item.quantity, item.unitCost, req.tenantId, mat.id]
                    );
                }
            }

            await client.query(`UPDATE suppliers SET last_transaction_date = NOW(), updated_at = NOW() WHERE id = $1`, [parsed.supplierId]);
            await client.query('COMMIT');
            res.json({ success: true, invoice: { ...invoice, supplierName: supCheck.rows[0].name } });
        } catch (err) {
            await client.query('ROLLBACK');
            const isValidation = /غير|صنف|أكبر|سالبة/.test(err.message);
            res.status(isValidation ? 400 : 500).json({ error: err.message || 'خطأ في تسجيل فاتورة الشراء' });
        } finally {
            client.release();
        }
    });

    router.post('/api/purchases/:id/payments', isAuthenticated, requireSupplierPerm, async (req, res) => {
        const client = await pool.connect();
        try {
            const invoiceId = parsePositiveInt(req.params.id);
            if (!invoiceId) return res.status(400).json({ error: 'معرف الفاتورة غير صحيح' });

            await client.query('BEGIN');
            const invQ = await client.query(
                `SELECT * FROM purchase_invoices WHERE tenant_id = $1 AND id = $2 FOR UPDATE`,
                [req.tenantId, invoiceId]
            );
            if (invQ.rows.length === 0) {
                await client.query('ROLLBACK');
                return res.status(404).json({ error: 'فاتورة الشراء غير موجودة' });
            }
            const inv = invQ.rows[0];
            const amt = validateSupplierPaymentInput(inv.remaining_amount, inv.is_paid, req.body?.amount ?? req.body?.amountPaid);

            await client.query(
                `INSERT INTO supplier_payments (tenant_id, purchase_invoice_id, amount_paid, notes, created_by)
                 VALUES ($1, $2, $3, $4, $5)`,
                [req.tenantId, invoiceId, amt, String(req.body?.notes || '').trim() || null, req.session?.user || null]
            );

            const nextPaid = r2(Number(inv.amount_paid) + amt);
            const nextRem = r2(Math.max(0, Number(inv.total_amount) - nextPaid));
            const nextIsPaid = nextRem <= 0.01;
            const updated = await client.query(
                `UPDATE purchase_invoices
                 SET amount_paid = $1, remaining_amount = $2, is_paid = $3
                 WHERE id = $4
                 RETURNING id, amount_paid::float as "amountPaid", remaining_amount::float as "remainingAmount", is_paid as "isPaid"`,
                [nextPaid, nextRem, nextIsPaid, invoiceId]
            );

            await client.query('COMMIT');
            res.json({ success: true, invoice: updated.rows[0] });
        } catch (err) {
            await client.query('ROLLBACK');
            const isValidation = /مسددة|أكبر|الصفر/.test(err.message);
            res.status(isValidation ? 400 : 500).json({ error: err.message || 'خطأ في تسجيل دفعة المورد' });
        } finally {
            client.release();
        }
    });

    router.delete('/api/purchases/:id', isAuthenticated, requireSupplierPerm, async (req, res) => {
        const client = await pool.connect();
        try {
            const invoiceId = parsePositiveInt(req.params.id);
            if (!invoiceId) return res.status(400).json({ error: 'معرف الفاتورة غير صحيح' });

            await client.query('BEGIN');
            const invQ = await client.query(`SELECT id FROM purchase_invoices WHERE tenant_id = $1 AND id = $2 FOR UPDATE`, [req.tenantId, invoiceId]);
            if (invQ.rows.length === 0) {
                await client.query('ROLLBACK');
                return res.status(404).json({ error: 'فاتورة الشراء غير موجودة' });
            }

            const itemsQ = await client.query(`SELECT material_id, product_code, item_type, quantity::float FROM purchase_invoice_items WHERE purchase_invoice_id = $1`, [invoiceId]);
            for (const it of itemsQ.rows) {
                if (it.item_type === 'product' && it.product_code) {
                    const intQty = Math.round(Number(it.quantity) || 0);
                    await client.query(
                        `UPDATE products SET stock = GREATEST(0, stock - $1) WHERE tenant_id = $2 AND product_code = $3`,
                        [intQty, req.tenantId, it.product_code]
                    );
                    await client.query(
                        `UPDATE warehouse_products wp
                         SET quantity = GREATEST(0, wp.quantity - $1)
                         FROM products p
                         WHERE p.tenant_id = $2 AND p.product_code = $3
                           AND wp.tenant_id = p.tenant_id AND wp.warehouse_id = p.main_warehouse_id AND wp.product_code = p.product_code`,
                        [intQty, req.tenantId, it.product_code]
                    );
                } else if (it.material_id) {
                    await client.query(
                        `UPDATE raw_materials SET quantity = GREATEST(0, ROUND((quantity - $1)::numeric, 3)), updated_at = NOW() WHERE tenant_id = $2 AND id = $3`,
                        [it.quantity, req.tenantId, it.material_id]
                    );
                }
            }

            await client.query(`DELETE FROM purchase_invoices WHERE id = $1`, [invoiceId]);
            await client.query('COMMIT');
            res.json({ success: true, message: 'تم إلغاء فاتورة الشراء وتعديل رصيد المخزن' });
        } catch (err) {
            await client.query('ROLLBACK');
            res.status(500).json({ error: 'خطأ في حذف فاتورة الشراء' });
        } finally {
            client.release();
        }
    });

    router.get('/api/suppliers/:id/returns', isAuthenticated, requireSupplierPerm, async (req, res) => {
        try {
            const supplierId = parsePositiveInt(req.params.id);
            if (!supplierId) return res.status(400).json({ error: 'معرف المورد غير صحيح' });
            const q = await pool.query(
                `SELECT id, supplier_id as "supplierId", original_purchase_invoice_id as "originalInvoiceId",
                        product_code as "productCode", material_id as "materialId", item_name as "itemName",
                        quantity_returned::float as "quantityReturned",
                        price_per_unit_at_return::float as "pricePerUnitAtReturn",
                        total_return_value::float as "totalReturnValue",
                        profit_impact::float as "profitImpact",
                        status, resolution_type as "resolutionType",
                        returned_item_id as "returnedItemId", reason, return_date as "returnDate"
                 FROM supplier_returns
                 WHERE tenant_id = $1 AND supplier_id = $2
                 ORDER BY return_date DESC, id DESC`,
                [req.tenantId, supplierId]
            );
            res.json(q.rows);
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب مرتجعات المورد' });
        }
    });

    router.post('/api/suppliers/:id/returns', isAuthenticated, requireSupplierPerm, async (req, res) => {
        const client = await pool.connect();
        try {
            const supplierId = parsePositiveInt(req.params.id);
            const invoiceId = parsePositiveInt(req.body?.originalInvoiceId ?? req.body?.originalPurchaseInvoiceId);
            const productCode = parsePositiveInt(req.body?.productCode);
            const materialId = parsePositiveInt(req.body?.materialId);
            const qty = Number(req.body?.quantityReturned ?? req.body?.quantity);
            const reason = String(req.body?.reason || '').trim() || 'مرتجع للمورد';
            if (!supplierId || !invoiceId || (!productCode && !materialId) || !Number.isFinite(qty) || qty <= 0) {
                return res.status(400).json({ error: 'بيانات مرتجع المورد غير مكتملة' });
            }

            await client.query('BEGIN');
            const itemQ = await client.query(
                `SELECT pii.*, pi.supplier_id
                 FROM purchase_invoice_items pii
                 JOIN purchase_invoices pi ON pi.id = pii.purchase_invoice_id
                 WHERE pi.tenant_id = $1 AND pi.id = $2 AND pi.supplier_id = $3
                   AND (($4::int IS NOT NULL AND pii.product_code = $4) OR ($5::int IS NOT NULL AND pii.material_id = $5))
                 LIMIT 1`,
                [req.tenantId, invoiceId, supplierId, productCode || null, materialId || null]
            );
            if (itemQ.rows.length === 0) {
                await client.query('ROLLBACK');
                return res.status(404).json({ error: 'الصنف غير موجود في فاتورة الشراء المحددة لهذا المورد' });
            }
            const item = itemQ.rows[0];
            const prevRetQ = await client.query(
                `SELECT COALESCE(SUM(quantity_returned), 0)::float as prev_qty
                 FROM supplier_returns
                 WHERE tenant_id = $1 AND original_purchase_invoice_id = $2 AND status IN ('PENDING', 'ACCEPTED')
                   AND (($3::int IS NOT NULL AND product_code = $3) OR ($4::int IS NOT NULL AND material_id = $4))`,
                [req.tenantId, invoiceId, productCode || null, materialId || null]
            );
            const available = Number(item.quantity) - Number(prevRetQ.rows[0]?.prev_qty || 0);
            if (qty > available + 0.001) {
                await client.query('ROLLBACK');
                return res.status(400).json({ error: `الكمية المرتجعة (${qty}) أكبر من المتاح (${available})` });
            }

            const totalVal = r2(Number(item.unit_cost) * qty);
            const ins = await client.query(
                `INSERT INTO supplier_returns (
                    tenant_id, supplier_id, original_purchase_invoice_id, product_code, material_id,
                    item_name, quantity_returned, price_per_unit_at_return, total_return_value, status, reason
                ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, 'PENDING', $10)
                 RETURNING id, supplier_id as "supplierId", original_purchase_invoice_id as "originalInvoiceId",
                           product_code as "productCode", material_id as "materialId", item_name as "itemName",
                           quantity_returned::float as "quantityReturned", price_per_unit_at_return::float as "pricePerUnitAtReturn",
                           total_return_value::float as "totalReturnValue", status, reason, return_date as "returnDate"`,
                [req.tenantId, supplierId, invoiceId, productCode || null, materialId || null, item.material_name, qty, item.unit_cost, totalVal, reason]
            );

            if (productCode) {
                await client.query(
                    `UPDATE warehouse_products wp
                     SET pending_returns = wp.pending_returns + $1
                     FROM products p
                     WHERE p.tenant_id = $2 AND p.product_code = $3
                       AND wp.tenant_id = p.tenant_id AND wp.warehouse_id = p.main_warehouse_id AND wp.product_code = p.product_code`,
                    [Math.round(qty), req.tenantId, productCode]
                );
            }

            await client.query('COMMIT');
            res.json({ success: true, supplierReturn: ins.rows[0] });
        } catch (err) {
            await client.query('ROLLBACK');
            res.status(500).json({ error: err.message || 'خطأ في تسجيل مرتجع المورد' });
        } finally {
            client.release();
        }
    });

    router.post('/api/suppliers/returns/:returnId/process', isAuthenticated, requireSupplierPerm, async (req, res) => {
        const client = await pool.connect();
        try {
            const returnId = parsePositiveInt(req.params.returnId);
            const action = String(req.body?.action || '').toUpperCase();
            const resolutionType = req.body?.resolutionType ? String(req.body.resolutionType).toUpperCase() : null;
            const invoiceId = parsePositiveInt(req.body?.invoiceId);
            if (!returnId || !['ACCEPT', 'REJECT'].includes(action)) {
                return res.status(400).json({ error: 'بيانات معالجة مرتجع المورد غير صحيحة' });
            }

            await client.query('BEGIN');
            const srQ = await client.query(
                `SELECT sr.*, s.name as supplier_name
                 FROM supplier_returns sr
                 JOIN suppliers s ON s.id = sr.supplier_id
                 WHERE sr.tenant_id = $1 AND sr.id = $2 FOR UPDATE`,
                [req.tenantId, returnId]
            );
            if (srQ.rows.length === 0) {
                await client.query('ROLLBACK');
                return res.status(404).json({ error: 'مرتجع المورد غير موجود' });
            }
            const sr = srQ.rows[0];
            if (sr.status !== 'PENDING') {
                await client.query('ROLLBACK');
                return res.status(400).json({ error: 'تمت معالجة هذا المرتجع بالفعل' });
            }

            const qtyProcess = Number(req.body?.quantity || sr.quantity_returned);
            if (qtyProcess <= 0 || qtyProcess > Number(sr.quantity_returned) + 0.001) {
                await client.query('ROLLBACK');
                return res.status(400).json({ error: 'الكمية المطلوبة أكبر من المتاح في المرتجع' });
            }
            const valProcess = r2(Number(sr.price_per_unit_at_return) * qtyProcess);
            const intQty = Math.round(qtyProcess);

            let finalStatus = action === 'ACCEPT' ? 'ACCEPTED' : 'REJECTED';
            let profitImpact = 0;

            if (action === 'ACCEPT') {
                if (!['REPLACEMENT', 'CASH_REFUND'].includes(resolutionType || '')) {
                    await client.query('ROLLBACK');
                    return res.status(400).json({ error: 'نوع التسوية مطلوب (استبدال أو استرداد نقدي)' });
                }
                if (sr.product_code) {
                    await client.query(
                        `UPDATE warehouse_products wp
                         SET waiting_supplier_returns = GREATEST(0, wp.waiting_supplier_returns - $1),
                             pending_returns = GREATEST(0, wp.pending_returns - $1)
                         FROM products p
                         WHERE p.tenant_id = $2 AND p.product_code = $3
                           AND wp.tenant_id = p.tenant_id AND wp.warehouse_id = p.main_warehouse_id AND wp.product_code = p.product_code`,
                        [intQty, req.tenantId, sr.product_code]
                    );
                }
                if (resolutionType === 'REPLACEMENT') {
                    if (sr.product_code) {
                        await client.query(
                            `UPDATE products SET stock = stock + $1 WHERE tenant_id = $2 AND product_code = $3`,
                            [intQty, req.tenantId, sr.product_code]
                        );
                        await client.query(
                            `UPDATE warehouse_products wp
                             SET quantity = wp.quantity + $1
                             FROM products p
                             WHERE p.tenant_id = $2 AND p.product_code = $3
                               AND wp.tenant_id = p.tenant_id AND wp.warehouse_id = p.main_warehouse_id AND wp.product_code = p.product_code`,
                            [intQty, req.tenantId, sr.product_code]
                        );
                    }
                } else if (resolutionType === 'CASH_REFUND') {
                    const targetInvId = invoiceId || sr.original_purchase_invoice_id;
                    if (!targetInvId) {
                        await client.query('ROLLBACK');
                        return res.status(400).json({ error: 'يجب تحديد فاتورة الشراء لتطبيق الاسترداد عليها' });
                    }
                    const invQ = await client.query(
                        `SELECT * FROM purchase_invoices WHERE tenant_id = $1 AND id = $2 FOR UPDATE`,
                        [req.tenantId, targetInvId]
                    );
                    if (invQ.rows.length === 0) {
                        await client.query('ROLLBACK');
                        return res.status(404).json({ error: 'فاتورة الشراء غير موجودة' });
                    }
                    const inv = invQ.rows[0];
                    if (Number(inv.amount_paid) < valProcess - 0.01) {
                        await client.query('ROLLBACK');
                        return res.status(400).json({ error: `المدفوع (${inv.amount_paid}) أقل من قيمة المرتجع (${valProcess})` });
                    }
                    await client.query(
                        `INSERT INTO budget_entries (tenant_id, type, amount, category, description, created_by)
                         VALUES ($1, 'ADJUSTMENT_INCOME', $2, 'استرداد مورد', $3, $4)`,
                        [req.tenantId, valProcess, `استلام مبلغ من المورد (${sr.supplier_name}) عن مرتجع ${sr.item_name}`, req.session?.user || null]
                    );
                    const nextDue = r2(Math.max(0, Number(inv.total_amount) - valProcess));
                    const nextPaid = r2(Math.max(0, Number(inv.amount_paid) - valProcess));
                    const nextRem = r2(Math.max(0, nextDue - nextPaid));
                    await client.query(
                        `UPDATE purchase_invoices
                         SET total_amount = $1, amount_paid = $2, remaining_amount = $3, is_paid = $4
                         WHERE id = $5`,
                        [nextDue, nextPaid, nextRem, nextRem <= 0.01, targetInvId]
                    );
                }
            } else {
                profitImpact = -valProcess;
                if (sr.product_code) {
                    await client.query(
                        `UPDATE warehouse_products wp
                         SET waiting_supplier_returns = GREATEST(0, wp.waiting_supplier_returns - $1),
                             rejected_supplier_returns = wp.rejected_supplier_returns + $1
                         FROM products p
                         WHERE p.tenant_id = $2 AND p.product_code = $3
                           AND wp.tenant_id = p.tenant_id AND wp.warehouse_id = p.main_warehouse_id AND wp.product_code = p.product_code`,
                        [intQty, req.tenantId, sr.product_code]
                    );
                }
            }

            const upd = await client.query(
                `UPDATE supplier_returns
                 SET status = $1, resolution_type = $2, profit_impact = $3
                 WHERE id = $4
                 RETURNING id, status, resolution_type as "resolutionType", profit_impact::float as "profitImpact"`,
                [finalStatus, resolutionType, profitImpact, returnId]
            );
            await client.query('COMMIT');
            res.json({ success: true, supplierReturn: upd.rows[0] });
        } catch (err) {
            await client.query('ROLLBACK');
            res.status(500).json({ error: err.message || 'خطأ في معالجة مرتجع المورد' });
        } finally {
            client.release();
        }
    });

    router.get('/api/suppliers/:id/report', isAuthenticated, requireSupplierPerm, async (req, res) => {
        try {
            const supplierId = parsePositiveInt(req.params.id);
            if (!supplierId) return res.status(400).json({ error: 'معرف المورد غير صحيح' });
            const supQ = await pool.query(`SELECT id, name, phone, address FROM suppliers WHERE tenant_id = $1 AND id = $2`, [req.tenantId, supplierId]);
            if (supQ.rows.length === 0) return res.status(404).json({ error: 'المورد غير موجود' });

            const invAgg = await pool.query(
                `SELECT COUNT(*)::int as count, COALESCE(SUM(total_amount), 0)::float as total,
                        COALESCE(SUM(amount_paid), 0)::float as paid, COALESCE(SUM(remaining_amount), 0)::float as remaining
                 FROM purchase_invoices WHERE tenant_id = $1 AND supplier_id = $2`,
                [req.tenantId, supplierId]
            );
            const retAgg = await pool.query(
                `SELECT COUNT(*)::int as count, COALESCE(SUM(total_return_value), 0)::float as total
                 FROM supplier_returns WHERE tenant_id = $1 AND supplier_id = $2`,
                [req.tenantId, supplierId]
            );
            res.json({ supplier: supQ.rows[0], invoicesSummary: invAgg.rows[0], returnsSummary: retAgg.rows[0] });
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب تقرير المورد' });
        }
    });

    return router;
}
