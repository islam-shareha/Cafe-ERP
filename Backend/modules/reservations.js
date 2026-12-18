import crypto from 'node:crypto';
import { initialCafeTables } from '../db.js';

export function registerReservationRoutes(app, { pool, isAuthenticated, isAdmin, parsePositiveInt, normalizePhone }) {
    const VALID_HALLS = new Set(['vip', 'indoor', 'outdoor']);
    const VALID_STATUSES = new Set(['pending', 'confirmed', 'rejected', 'cancelled']);

    async function ensureTenantTables(db, tenantId) {
        const countQ = await db.query('SELECT COUNT(*)::int AS cnt FROM cafe_tables WHERE tenant_id = $1', [tenantId]);
        if ((countQ.rows[0]?.cnt || 0) > 0) return;
        const tenantQ = await db.query('SELECT id FROM tenants WHERE id = $1', [tenantId]);
        if (tenantQ.rows.length === 0) return;
        for (const t of initialCafeTables) {
            await db.query(
                `INSERT INTO cafe_tables (tenant_id, table_number, hall_type, capacity, is_active)
                 VALUES ($1, $2, $3, $4, TRUE)
                 ON CONFLICT (tenant_id, table_number) DO NOTHING`,
                [tenantId, t.table_number, t.hall_type, t.capacity]
            );
        }
    }

    // ---------------- 1. رقم "اتصل بنا" (للمستخدمين وللمدير) ----------------

    // جلب رقم التواصل للفرع (متاح للعميل في صفحة QR Menu)
    app.get('/api/public/contact', async (req, res) => {
        try {
            const rawTenant = req.query.tenant_id;
            const tenantId = rawTenant !== undefined && rawTenant !== '' ? parsePositiveInt(rawTenant) : 1;
            if (!tenantId) return res.status(400).json({ error: 'معرف الفرع غير صالح' });

            const q = await pool.query(
                'SELECT id, name, phone, address FROM tenants WHERE id = $1',
                [tenantId]
            );
            const tenant = q.rows[0] || { id: 1, name: 'ASCS Cafe', phone: '01012345678', address: '' };

            res.json({
                success: true,
                tenantId: tenant.id,
                name: tenant.name,
                phone: tenant.phone || '',
                address: tenant.address || ''
            });
        } catch (err) {
            console.error('Error in GET /api/public/contact:', err);
            res.status(500).json({ error: 'خطأ في جلب رقم التواصل' });
        }
    });

    // جلب رقم التواصل الحالي للفرع (للمدير)
    app.get('/api/admin/contact', isAuthenticated, isAdmin, async (req, res) => {
        try {
            const q = await pool.query('SELECT id, name, phone FROM tenants WHERE id = $1', [req.tenantId]);
            const tenant = q.rows[0];
            if (!tenant) return res.status(404).json({ error: 'الفرع غير موجود' });
            res.json({ success: true, phone: tenant.phone || '', name: tenant.name });
        } catch (err) {
            res.status(500).json({ error: 'خطأ في جلب رقم التواصل' });
        }
    });

    // تعديل رقم الموبايل الموجود في "اتصل بنا" (للمدير فقط)
    app.put('/api/admin/contact', isAuthenticated, isAdmin, async (req, res) => {
        try {
            const rawPhone = String(req.body.phone || '').trim();
            if (!rawPhone) {
                return res.status(400).json({ error: 'يرجى إدخال رقم الموبايل' });
            }

            const normalized = normalizePhone(rawPhone);
            if (!normalized) {
                return res.status(400).json({ error: 'رقم الموبايل غير صحيح (مثال: 01012345678)' });
            }

            await pool.query('UPDATE tenants SET phone = $1 WHERE id = $2', [normalized, req.tenantId]);
            res.json({
                success: true,
                phone: normalized,
                message: 'تم تحديث رقم "اتصل بنا" بنجاح'
            });
        } catch (err) {
            console.error('Error in PUT /api/admin/contact:', err);
            res.status(500).json({ error: 'خطأ أثناء تحديث رقم التواصل' });
        }
    });

    // ---------------- 2. حجز الطاولات للعملاء (من الـ QR Menu) ----------------

    // جلب الطاولات المتاحة حسب التاريخ والوقت ونوع الصالة وعدد الضيوف
    app.get('/api/reservations/available-tables', async (req, res) => {
        try {
            const rawTenant = req.query.tenant_id;
            const tenantId = rawTenant !== undefined && rawTenant !== '' ? parsePositiveInt(rawTenant) : 1;
            const date = String(req.query.date || '').trim();
            const time = String(req.query.time || '').trim();
            const hallType = String(req.query.hall_type || '').trim().toLowerCase();
            const guests = parsePositiveInt(req.query.guests, 1) || 1;

            if (!tenantId || !/^\d{4}-\d{2}-\d{2}$/.test(date) || !time || !VALID_HALLS.has(hallType)) {
                return res.status(400).json({ error: 'يرجى تحديد التاريخ والوقت ونوع الصالة بشكل صحيح' });
            }

            await ensureTenantTables(pool, tenantId);

            const available = await pool.query(`
                SELECT t.id, t.table_number, t.hall_type, t.capacity
                FROM cafe_tables t
                WHERE t.tenant_id = $1
                  AND t.hall_type = $2
                  AND t.is_active = TRUE
                  AND t.capacity >= $3
                  AND NOT EXISTS (
                      SELECT 1 FROM table_reservations r
                      WHERE r.tenant_id = t.tenant_id
                        AND r.table_id = t.id
                        AND r.reservation_date = $4
                        AND r.reservation_time = $5
                        AND r.status IN ('pending', 'confirmed')
                  )
                ORDER BY t.capacity ASC, t.table_number ASC
            `, [tenantId, hallType, guests, date, time]);

            res.json({ success: true, tables: available.rows });
        } catch (err) {
            console.error('Error in GET /api/reservations/available-tables:', err);
            res.status(500).json({ error: 'خطأ في فحص الطاولات المتاحة' });
        }
    });

    // إنشاء طلب حجز طاولة جديد (مع منع حجز نفس الطاولة في نفس الوقت)
    app.post('/api/reservations', async (req, res) => {
        const client = await pool.connect();
        try {
            const {
                tenant_id,
                table_id,
                hall_type,
                reservation_date,
                reservation_time,
                guests_count,
                customer_name,
                customer_phone
            } = req.body;

            const tenantId = tenant_id !== undefined && tenant_id !== '' ? parsePositiveInt(tenant_id) : 1;
            const hall = String(hall_type || '').trim().toLowerCase();
            const dateStr = String(reservation_date || '').trim();
            const timeStr = String(reservation_time || '').trim();
            const guests = parsePositiveInt(guests_count);
            const name = String(customer_name || '').trim();
            const phone = normalizePhone(customer_phone);

            if (!tenantId) return res.status(400).json({ error: 'معرف الفرع غير صالح' });
            if (!/^\d{4}-\d{2}-\d{2}$/.test(dateStr)) return res.status(400).json({ error: 'يرجى اختيار تاريخ صحيح للحجز' });
            if (!timeStr) return res.status(400).json({ error: 'يرجى اختيار وقت الحجز' });
            if (!guests || guests < 1) return res.status(400).json({ error: 'يرجى تحديد عدد الضيوف' });
            if (!VALID_HALLS.has(hall)) return res.status(400).json({ error: 'نوع الصالة يجب أن يكون VIP أو داخلية أو خارجية' });
            if (name.length < 2) return res.status(400).json({ error: 'يرجى إدخال الاسم بالكامل' });
            if (!phone) return res.status(400).json({ error: 'يرجى إدخال رقم موبايل صحيح (مثال: 01012345678)' });

            await client.query('BEGIN');
            await ensureTenantTables(client, tenantId);

            let selectedTable = null;
            const requestedTableId = table_id ? parsePositiveInt(table_id) : null;

            if (requestedTableId) {
                // قفل صف الطاولة لمنع حجزها من مستخدمين في نفس اللحظة
                const tRes = await client.query(`
                    SELECT id, table_number, hall_type, capacity
                    FROM cafe_tables
                    WHERE tenant_id = $1 AND id = $2 AND hall_type = $3 AND is_active = TRUE
                    FOR UPDATE
                `, [tenantId, requestedTableId, hall]);

                if (tRes.rows.length === 0) {
                    await client.query('ROLLBACK');
                    return res.status(404).json({ error: 'الطاولة المختارة غير متاحة في هذه الصالة' });
                }
                if (tRes.rows[0].capacity < guests) {
                    await client.query('ROLLBACK');
                    return res.status(400).json({ error: `سعة هذه الطاولة (${tRes.rows[0].capacity} أفراد) أقل من عدد الضيوف المطلوب` });
                }

                // التأكد أن الطاولة غير محجوزة في نفس التاريخ والوقت
                const conflict = await client.query(`
                    SELECT id FROM table_reservations
                    WHERE tenant_id = $1 AND table_id = $2
                      AND reservation_date = $3 AND reservation_time = $4
                      AND status IN ('pending', 'confirmed')
                    LIMIT 1
                `, [tenantId, requestedTableId, dateStr, timeStr]);

                if (conflict.rows.length > 0) {
                    await client.query('ROLLBACK');
                    return res.status(409).json({ error: 'عذراً، هذه الطاولة محجوزة بالفعل في نفس الوقت. يرجى اختيار وقت أو طاولة أخرى.' });
                }
                selectedTable = tRes.rows[0];
            } else {
                // اختيار أنسب طاولة متاحة تلقائياً في نفس الصالة ونفس الوقت
                const autoTable = await client.query(`
                    SELECT t.id, t.table_number, t.hall_type, t.capacity
                    FROM cafe_tables t
                    WHERE t.tenant_id = $1
                      AND t.hall_type = $2
                      AND t.is_active = TRUE
                      AND t.capacity >= $3
                      AND NOT EXISTS (
                          SELECT 1 FROM table_reservations r
                          WHERE r.tenant_id = t.tenant_id
                            AND r.table_id = t.id
                            AND r.reservation_date = $4
                            AND r.reservation_time = $5
                            AND r.status IN ('pending', 'confirmed')
                      )
                    ORDER BY t.capacity ASC, t.table_number ASC
                    LIMIT 1
                    FOR UPDATE OF t SKIP LOCKED
                `, [tenantId, hall, guests, dateStr, timeStr]);

                if (autoTable.rows.length === 0) {
                    await client.query('ROLLBACK');
                    return res.status(409).json({
                        error: 'عذراً، جميع الطاولات المناسبة في هذه الصالة محجوزة في هذا الوقت. جرب وقتاً آخر أو صالة أخرى.'
                    });
                }
                selectedTable = autoTable.rows[0];
            }

            const inserted = await client.query(`
                INSERT INTO table_reservations (
                    tenant_id, table_id, hall_type, reservation_date, reservation_time,
                    guests_count, customer_name, customer_phone, status, status_token
                )
                VALUES ($1, $2, $3, $4, $5, $6, $7, $8, 'pending', $9)
                RETURNING id, status_token as "statusToken", table_id, hall_type, TO_CHAR(reservation_date, 'YYYY-MM-DD') as reservation_date,
                          reservation_time, guests_count, customer_name, customer_phone, status, created_at
            `, [tenantId, selectedTable.id, hall, dateStr, timeStr, guests, name, phone, crypto.randomBytes(16).toString('hex')]);

            await client.query('COMMIT');

            res.json({
                success: true,
                message: 'تم إرسال طلب الحجز بنجاح! في انتظار تأكيد المدير.',
                reservation: {
                    ...inserted.rows[0],
                    table_number: selectedTable.table_number
                }
            });
        } catch (err) {
            await client.query('ROLLBACK');
            if (err.code === '23505') {
                return res.status(409).json({
                    error: 'عذراً، تم حجز هذه الطاولة للتو في نفس الوقت. يرجى اختيار طاولة أو وقت آخر.'
                });
            }
            console.error('Error in POST /api/reservations:', err);
            res.status(500).json({ error: 'حدث خطأ أثناء إرسال طلب الحجز' });
        } finally {
            client.release();
        }
    });

    // متابعة حالة الحجز للعميل (في انتظار التأكيد / مؤكد / مرفوض)
    app.get('/api/reservations/status/:statusToken', async (req, res) => {
        try {
            const statusToken = String(req.params.statusToken || '').trim();
            const rawTenant = req.query.tenant_id;
            const tenantId = rawTenant !== undefined && rawTenant !== '' ? parsePositiveInt(rawTenant) : 1;
            if (!/^[a-f0-9]{32}$/i.test(statusToken) || !tenantId) return res.status(400).json({ error: 'بيانات الحجز غير صالحة' });

            const q = await pool.query(`
                SELECT r.id, r.status, r.hall_type,
                       TO_CHAR(r.reservation_date, 'YYYY-MM-DD') as reservation_date,
                       r.reservation_time, r.guests_count, r.customer_name, r.manager_notes,
                       t.table_number
                FROM table_reservations r
                JOIN cafe_tables t ON t.id = r.table_id
                WHERE r.status_token = $1 AND r.tenant_id = $2
            `, [statusToken, tenantId]);

            if (q.rows.length === 0) return res.status(404).json({ error: 'الحجز غير موجود' });
            res.json({ success: true, reservation: q.rows[0] });
        } catch (err) {
            res.status(500).json({ error: 'خطأ في متابعة حالة الحجز' });
        }
    });

    // ---------------- 3. إدارة الحجوزات للمدير (تأكيد / رفض) ----------------

    // جلب جميع طلبات الحجز للفرع (للمدير والكاشير)
    app.get('/api/admin/reservations', isAuthenticated, async (req, res) => {
        try {
            const statusFilter = String(req.query.status || 'all').trim().toLowerCase();
            const params = [req.tenantId];
            let whereExtra = '';

            if (statusFilter !== 'all' && VALID_STATUSES.has(statusFilter)) {
                whereExtra = ' AND r.status = $2';
                params.push(statusFilter);
            }

            const q = await pool.query(`
                SELECT r.id, r.table_id, t.table_number, t.capacity as table_capacity,
                       r.hall_type, TO_CHAR(r.reservation_date, 'YYYY-MM-DD') as reservation_date,
                       r.reservation_time, r.guests_count, r.customer_name, r.customer_phone,
                       r.status, r.manager_notes, r.created_at, r.updated_at
                FROM table_reservations r
                JOIN cafe_tables t ON t.id = r.table_id
                WHERE r.tenant_id = $1 ${whereExtra}
                ORDER BY
                    CASE WHEN r.status = 'pending' THEN 0 ELSE 1 END,
                    r.reservation_date ASC,
                    r.reservation_time ASC,
                    r.created_at DESC
                LIMIT 200
            `, params);

            res.json({ success: true, reservations: q.rows });
        } catch (err) {
            console.error('Error in GET /api/admin/reservations:', err);
            res.status(500).json({ error: 'خطأ في جلب طلبات الحجز' });
        }
    });

    // تأكيد أو رفض طلب حجز من المدير أو الكاشير
    app.put('/api/admin/reservations/:id/status', isAuthenticated, async (req, res) => {
        try {
            const id = parsePositiveInt(req.params.id);
            const status = String(req.body.status || '').trim().toLowerCase();
            const managerNotes = req.body.manager_notes !== undefined ? String(req.body.manager_notes).trim() : null;

            if (!id) return res.status(400).json({ error: 'رقم الحجز غير صحيح' });
            if (!['confirmed', 'rejected', 'cancelled'].includes(status)) {
                return res.status(400).json({ error: 'الحالة يجب أن تكون confirmed أو rejected أو cancelled' });
            }

            const updated = await pool.query(`
                UPDATE table_reservations
                SET status = $1,
                    manager_notes = COALESCE($2, manager_notes),
                    updated_at = NOW()
                WHERE id = $3 AND tenant_id = $4
                RETURNING id, status, manager_notes
            `, [status, managerNotes, id, req.tenantId]);

            if (updated.rows.length === 0) {
                return res.status(404).json({ error: 'طلب الحجز غير موجود' });
            }

            const labels = {
                confirmed: 'تم تأكيد الحجز بنجاح',
                rejected: 'تم رفض الحجز وإتاحة الطاولة مجدداً',
                cancelled: 'تم إلغاء الحجز وإتاحة الطاولة مجدداً'
            };

            res.json({
                success: true,
                message: labels[status],
                reservation: updated.rows[0]
            });
        } catch (err) {
            console.error('Error in PUT /api/admin/reservations/:id/status:', err);
            res.status(500).json({ error: 'خطأ في تحديث حالة الحجز' });
        }
    });
}