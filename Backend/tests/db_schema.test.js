import test from 'node:test';
import assert from 'node:assert/strict';
import { initDb } from '../db.js';

function createMockDbPool({ hasSuperAdmin = true } = {}) {
  const executedSql = [];
  return {
    executedSql,
    async query(sql) {
      const normalized = String(sql).replace(/\s+/g, ' ').trim();
      executedSql.push(normalized);

      if (/SELECT \* FROM tenants|SELECT id FROM tenants/i.test(normalized)) {
        return { rows: [{ id: 1 }], rowCount: 1 };
      }
      if (/SELECT id FROM warehouses/i.test(normalized)) {
        return { rows: [{ id: 1 }], rowCount: 1 };
      }
      if (/SELECT id FROM users WHERE role\s*=\s*'super_admin'/i.test(normalized)) {
        return { rows: hasSuperAdmin ? [{ id: 1, role: 'super_admin' }] : [], rowCount: hasSuperAdmin ? 1 : 0 };
      }
      if (/SELECT id FROM users WHERE username/i.test(normalized)) {
        return { rows: [{ id: 1 }], rowCount: 1 };
      }
      if (/SELECT COUNT\(\*\)/i.test(normalized)) {
        return { rows: [{ count: '1' }], rowCount: 1 };
      }
      return { rows: [], rowCount: 0 };
    },
  };
}

test('initDb fails closed if a fresh database has no super-admin env username', async () => {
  const priorUsername = process.env.SEED_SUPERADMIN_USERNAME;
  const priorPassword = process.env.SEED_SUPERADMIN_PASSWORD;
  delete process.env.SEED_SUPERADMIN_USERNAME;
  delete process.env.SEED_SUPERADMIN_PASSWORD;
  try {
    await assert.rejects(initDb(createMockDbPool({ hasSuperAdmin: false })), /SEED_SUPERADMIN_USERNAME is required/);
  } finally {
    if (priorUsername === undefined) delete process.env.SEED_SUPERADMIN_USERNAME;
    else process.env.SEED_SUPERADMIN_USERNAME = priorUsername;
    if (priorPassword === undefined) delete process.env.SEED_SUPERADMIN_PASSWORD;
    else process.env.SEED_SUPERADMIN_PASSWORD = priorPassword;
  }
});

test('initDb fails closed if a fresh database has no super-admin env password', async () => {
  const priorUsername = process.env.SEED_SUPERADMIN_USERNAME;
  const priorPassword = process.env.SEED_SUPERADMIN_PASSWORD;
  process.env.SEED_SUPERADMIN_USERNAME = 'freshsuperadmin';
  delete process.env.SEED_SUPERADMIN_PASSWORD;
  try {
    await assert.rejects(initDb(createMockDbPool({ hasSuperAdmin: false })), /SEED_SUPERADMIN_PASSWORD/);
  } finally {
    if (priorUsername === undefined) delete process.env.SEED_SUPERADMIN_USERNAME;
    else process.env.SEED_SUPERADMIN_USERNAME = priorUsername;
    if (priorPassword === undefined) delete process.env.SEED_SUPERADMIN_PASSWORD;
    else process.env.SEED_SUPERADMIN_PASSWORD = priorPassword;
  }
});

test('initDb creates all Ziyad integration tables and columns idempotently', async () => {
  const mockPool = createMockDbPool();
  await initDb(mockPool);
  const allSql = mockPool.executedSql.join('\n');

  const requiredTables = [
    'CREATE TABLE IF NOT EXISTS user_sessions',
    'CREATE TABLE IF NOT EXISTS reset_codes',
    'CREATE TABLE IF NOT EXISTS login_attempts',
    'CREATE TABLE IF NOT EXISTS budget_entries',
    'CREATE TABLE IF NOT EXISTS suppliers',
    'CREATE TABLE IF NOT EXISTS purchase_invoices',
    'CREATE TABLE IF NOT EXISTS purchase_invoice_items',
    'CREATE TABLE IF NOT EXISTS supplier_payments',
    'CREATE TABLE IF NOT EXISTS drafts',
    'CREATE TABLE IF NOT EXISTS order_returns',
    'CREATE TABLE IF NOT EXISTS order_payments',
    'CREATE TABLE IF NOT EXISTS warehouses',
    'CREATE TABLE IF NOT EXISTS warehouse_products',
    'CREATE TABLE IF NOT EXISTS traders',
    'CREATE TABLE IF NOT EXISTS trader_transactions',
    'CREATE TABLE IF NOT EXISTS trader_transaction_items',
    'CREATE TABLE IF NOT EXISTS trader_payments',
    'CREATE TABLE IF NOT EXISTS trader_returns',
    'CREATE TABLE IF NOT EXISTS supplier_returns',
    'CREATE TABLE IF NOT EXISTS returned_items',
  ];
  for (const tbl of requiredTables) {
    assert.ok(allSql.includes(tbl), `Missing schema statement: ${tbl}`);
  }

  const requiredAlterColumns = [
    'ALTER TABLE users ADD COLUMN IF NOT EXISTS permissions',
    'ALTER TABLE users ADD COLUMN IF NOT EXISTS email',
    'ALTER TABLE orders ADD COLUMN IF NOT EXISTS discount_amount',
    'ALTER TABLE orders ADD COLUMN IF NOT EXISTS discount_value',
    'ALTER TABLE orders ADD COLUMN IF NOT EXISTS discount_type',
    'ALTER TABLE orders ADD COLUMN IF NOT EXISTS tax_rate',
    'ALTER TABLE orders ADD COLUMN IF NOT EXISTS returned_amount',
    'ALTER TABLE orders ADD COLUMN IF NOT EXISTS edit_token',
    'ALTER TABLE orders ADD COLUMN IF NOT EXISTS paid_amount',
    'ALTER TABLE staff_transactions ADD COLUMN IF NOT EXISTS cycle_year',
    'ALTER TABLE staff_transactions ADD COLUMN IF NOT EXISTS cycle_month',
  ];
  for (const col of requiredAlterColumns) {
    assert.ok(allSql.includes(col), `Missing alter column statement: ${col}`);
  }
});
