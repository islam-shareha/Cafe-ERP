export const PERMISSION_KEYS = [
    'canViewReports',
    'canManageWarehouse',
    'canManageWarehouses',
    'canProcessReturns',
    'canGiveDiscount',
    'canManageBudget',
    'canManagePayroll',
    'canViewTradersAndSuppliers',
    'canViewPurchases',
];

export const DEFAULT_CASHIER_PERMISSIONS = Object.freeze({
    canViewReports: false,
    canManageWarehouse: false,
    canManageWarehouses: false,
    canProcessReturns: false,
    canGiveDiscount: true,
    canManageBudget: false,
    canManagePayroll: false,
    canViewTradersAndSuppliers: false,
    canViewPurchases: false,
});

export function normalizePermissions(raw, role = 'cashier') {
    if (role === 'admin' || role === 'super_admin') {
        return Object.fromEntries(PERMISSION_KEYS.map((k) => [k, true]));
    }
    let parsed = raw;
    if (typeof parsed === 'string') {
        try {
            parsed = JSON.parse(parsed);
        } catch {
            parsed = {};
        }
    }
    const obj = parsed && typeof parsed === 'object' ? parsed : {};
    const normalized = {};
    for (const key of PERMISSION_KEYS) {
        normalized[key] = obj[key] !== undefined
            ? Boolean(obj[key])
            : Boolean(DEFAULT_CASHIER_PERMISSIONS[key]);
    }
    return normalized;
}

export function hasPermission(permKey, errorMessage = 'ليس لديك صلاحية تنفيذ هذا الإجراء') {
    const keys = Array.isArray(permKey) ? permKey : [permKey];
    return (req, res, next) => {
        const role = req.session?.role;
        if (role === 'admin' || role === 'super_admin') {
            return next();
        }
        const perms = normalizePermissions(req.session?.permissions, role);
        if (keys.some((k) => perms[k] === true)) {
            return next();
        }
        return res.status(403).json({ error: errorMessage });
    };
}

function pruneExpiredSessionCache(cacheMap) {
    const now = Date.now();
    for (const [token, session] of cacheMap.entries()) {
        if (!Number.isFinite(session?.expiresAt) || session.expiresAt <= now) cacheMap.delete(token);
    }
}

export async function persistSession(pool, cacheMap, token, sessionData) {
    if (!token || !sessionData) return;
    pruneExpiredSessionCache(cacheMap);
    const normalized = {
        userId: sessionData.userId,
        user: sessionData.user,
        role: sessionData.role,
        tenantId: sessionData.tenantId || 1,
        activeTenantId: sessionData.activeTenantId || sessionData.tenantId || 1,
        expiresAt: Date.now() + 7 * 24 * 60 * 60 * 1000,
    };
    cacheMap.set(token, normalized);
    await pool.query(
        `INSERT INTO user_sessions (token, user_id, username, role, tenant_id, active_tenant_id, expires_at)
         VALUES ($1, $2, $3, $4, $5, $6, NOW() + INTERVAL '7 days')
         ON CONFLICT (token) DO UPDATE SET
             role = EXCLUDED.role,
             tenant_id = EXCLUDED.tenant_id,
             active_tenant_id = EXCLUDED.active_tenant_id,
             expires_at = EXCLUDED.expires_at`,
        [
            token,
            normalized.userId,
            normalized.user,
            normalized.role,
            normalized.tenantId,
            normalized.activeTenantId,
        ]
    );
}

export async function loadSession(pool, cacheMap, token) {
    pruneExpiredSessionCache(cacheMap);
    if (!token) return null;
    if (cacheMap.has(token)) {
        const cached = cacheMap.get(token);
        if (Number.isFinite(cached?.expiresAt) && cached.expiresAt > Date.now()) return cached;
        cacheMap.delete(token);
    }
    const res = await pool.query(
        `SELECT token, user_id, username, role, tenant_id, active_tenant_id, expires_at
         FROM user_sessions
         WHERE token = $1 AND expires_at > NOW()`,
        [token]
    );
    if (res.rows.length === 0) return null;
    const row = res.rows[0];
    const sess = {
        userId: row.user_id,
        user: row.username,
        role: row.role,
        tenantId: row.tenant_id || 1,
        activeTenantId: row.active_tenant_id || row.tenant_id || 1,
        expiresAt: new Date(row.expires_at).getTime(),
    };
    if (!Number.isFinite(sess.expiresAt) || sess.expiresAt <= Date.now()) return null;
    cacheMap.set(token, sess);
    return sess;
}

export async function deleteSession(pool, cacheMap, token) {
    if (!token) return;
    cacheMap.delete(token);
    await pool.query('DELETE FROM user_sessions WHERE token = $1', [token]);
}

export async function revokeUserSessions(pool, cacheMap, username) {
    if (!username) return;
    for (const [tok, sess] of cacheMap.entries()) {
        if (sess && sess.user === username) {
            cacheMap.delete(tok);
        }
    }
    await pool.query('DELETE FROM user_sessions WHERE username = $1', [username]);
}

export async function updateSessionTenant(pool, cacheMap, token, activeTenantId) {
    if (!token) return;
    const cur = cacheMap.get(token);
    if (cur) {
        cur.activeTenantId = activeTenantId;
    }
    await pool.query('UPDATE user_sessions SET active_tenant_id = $1 WHERE token = $2', [activeTenantId, token]);
}
