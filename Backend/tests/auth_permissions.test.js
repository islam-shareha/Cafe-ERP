import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {
  DEFAULT_CASHIER_PERMISSIONS,
  normalizePermissions,
  hasPermission,
  persistSession,
  loadSession,
  deleteSession,
  revokeUserSessions,
} from '../modules/auth_permissions.js';
import { saveLocalProductImage } from '../modules/local_uploads.js';

test('normalizePermissions grants all permissions to admin/super_admin and defaults cashier safely', () => {
  const adminPerms = normalizePermissions({ canViewReports: false }, 'admin');
  assert.deepEqual(Object.values(adminPerms).every(Boolean), true);

  const superPerms = normalizePermissions({}, 'super_admin');
  assert.deepEqual(Object.values(superPerms).every(Boolean), true);

  const defaultCashier = normalizePermissions(null, 'cashier');
  assert.deepEqual(defaultCashier, DEFAULT_CASHIER_PERMISSIONS);
  assert.equal(defaultCashier.canGiveDiscount, true);
  assert.equal(defaultCashier.canViewReports, false);

  const customCashier = normalizePermissions(
    { canViewReports: true, canGiveDiscount: false, unknownFlag: true },
    'cashier'
  );
  assert.equal(customCashier.canViewReports, true);
  assert.equal(customCashier.canGiveDiscount, false);
  assert.equal('unknownFlag' in customCashier, false);
});

test('hasPermission middleware allows admins and permitted cashiers and blocks unauthorized cashiers', () => {
  const middleware = hasPermission('canViewReports');

  let calledNext = false;
  middleware({ session: { role: 'admin', permissions: { canViewReports: false } } }, {}, () => {
    calledNext = true;
  });
  assert.equal(calledNext, true);

  calledNext = false;
  middleware({ session: { role: 'cashier', permissions: { canViewReports: true } } }, {}, () => {
    calledNext = true;
  });
  assert.equal(calledNext, true);

  let statusCode = null;
  let body = null;
  const mockRes = {
    status(code) {
      statusCode = code;
      return { json(payload) { body = payload; } };
    },
  };
  calledNext = false;
  middleware({ session: { role: 'cashier', permissions: { canViewReports: false } } }, mockRes, () => {
    calledNext = true;
  });
  assert.equal(calledNext, false);
  assert.equal(statusCode, 403);
  assert.ok(body?.error);
});

test('persistent session helpers write-through, recover on cold cache, and revoke cleanly', async () => {
  const dbRows = new Map();
  const mockPool = {
    async query(sql, params = []) {
      const s = String(sql).replace(/\s+/g, ' ').trim();
      if (/INSERT INTO user_sessions/i.test(s)) {
        dbRows.set(params[0], {
          token: params[0],
          user_id: params[1],
          username: params[2],
          role: params[3],
          tenant_id: params[4],
          active_tenant_id: params[5],
          expires_at: new Date(Date.now() + 7 * 24 * 60 * 60 * 1000),
        });
        return { rows: [], rowCount: 1 };
      }
      if (/SELECT .* FROM user_sessions/i.test(s)) {
        const row = dbRows.get(params[0]);
        const valid = row && new Date(row.expires_at).getTime() > Date.now();
        return { rows: valid ? [row] : [], rowCount: valid ? 1 : 0 };
      }
      if (/DELETE FROM user_sessions WHERE token/i.test(s)) {
        dbRows.delete(params[0]);
        return { rows: [], rowCount: 1 };
      }
      if (/DELETE FROM user_sessions WHERE username/i.test(s)) {
        for (const [k, v] of dbRows.entries()) {
          if (v.username === params[0]) dbRows.delete(k);
        }
        return { rows: [], rowCount: 1 };
      }
      return { rows: [], rowCount: 0 };
    },
  };

  const cache = new Map();
  await persistSession(mockPool, cache, 'tok-123', {
    userId: 5,
    user: 'mohamed',
    role: 'cashier',
    tenantId: 1,
    activeTenantId: 1,
  });
  assert.equal(cache.has('tok-123'), true);

  cache.set('expired-cache', { user: 'old-user', expiresAt: Date.now() - 1 });
  assert.equal(await loadSession(mockPool, cache, 'expired-cache'), null);
  assert.equal(cache.has('expired-cache'), false);
  dbRows.set('expired-db', {
    token: 'expired-db', user_id: 7, username: 'old-user', role: 'cashier', tenant_id: 1,
    active_tenant_id: 1, expires_at: new Date(Date.now() - 1000),
  });
  assert.equal(await loadSession(mockPool, cache, 'expired-db'), null);

  // Simulate server restart clearing RAM cache
  cache.clear();
  const recovered = await loadSession(mockPool, cache, 'tok-123');
  assert.equal(recovered?.user, 'mohamed');
  assert.equal(recovered?.userId, 5);
  assert.equal(cache.has('tok-123'), true);

  await revokeUserSessions(mockPool, cache, 'mohamed');
  assert.equal(cache.has('tok-123'), false);
  assert.equal(dbRows.has('tok-123'), false);

  await persistSession(mockPool, cache, 'tok-999', {
    userId: 6,
    user: 'cashier2',
    role: 'cashier',
    tenantId: 1,
    activeTenantId: 1,
  });
  await deleteSession(mockPool, cache, 'tok-999');
  assert.equal(cache.has('tok-999'), false);
  assert.equal(dbRows.has('tok-999'), false);
});

test('saveLocalProductImage ignores unsafe filename paths and writes compressed webp locally', async () => {
  const tempRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'cafe-uploads-test-'));
  try {
    const out = await saveLocalProductImage(
      async (buf) => Buffer.concat([buf, Buffer.from('-webp')]),
      Buffer.from('raw-img'),
      tempRoot
    );
    assert.ok(out.url.startsWith('/uploads/products/'));
    assert.ok(out.url.endsWith('.webp'));
    assert.equal(out.filename.includes('..'), false);
    assert.equal(out.filename.includes('/'), false);
    const saved = fs.readFileSync(path.join(tempRoot, out.filename));
    assert.equal(saved.toString(), 'raw-img-webp');
  } finally {
    fs.rmSync(tempRoot, { recursive: true, force: true });
  }
});
