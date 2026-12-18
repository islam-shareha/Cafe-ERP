import test from 'node:test';
import assert from 'node:assert/strict';
import {
  completePasswordReset,
  isSmtpConfigured,
  requestPasswordReset,
  PASSWORD_RESET_ATTEMPT_LIMIT,
  PASSWORD_RESET_TTL_MS,
} from '../modules/password_reset.js';

const bcrypt = {
  async hash(value) { return `hashed:${value}`; },
  async compare(value, hash) { return hash === `hashed:${value}`; },
};

function createResetPool() {
  const user = { username: 'tester', email: 'tester@example.com', password: 'old-hash' };
  let reset = null;
  return {
    user,
    get reset() { return reset; },
    async query(sql, params = []) {
      const query = String(sql).replace(/\s+/g, ' ').trim();
      if (query.startsWith('SELECT username, email FROM users')) {
        return { rows: params[0] === user.username ? [{ username: user.username, email: user.email }] : [] };
      }
      if (query.startsWith('SELECT id FROM reset_codes')) {
        const recent = reset && reset.createdAt > Date.now() - 60_000;
        return { rows: recent && params[0] === user.username ? [{ id: 1 }] : [] };
      }
      if (query.startsWith('INSERT INTO reset_codes')) {
        reset = { username: params[0], codeHash: params[1], attempts: 0, expiresAt: params[2], createdAt: Date.now() };
        return { rowCount: 1, rows: [] };
      }
      if (query.startsWith('SELECT username FROM users')) {
        return { rows: params[0] === user.username ? [{ username: user.username }] : [] };
      }
      if (query.startsWith('SELECT * FROM reset_codes')) {
        return { rows: reset && params[0] === reset.username ? [{
          username: reset.username, code_hash: reset.codeHash, attempts: reset.attempts, expires_at: reset.expiresAt,
        }] : [] };
      }
      if (query.startsWith('UPDATE reset_codes')) {
        if (!reset || reset.username !== params[0] || reset.attempts >= params[1] || new Date(reset.expiresAt).getTime() <= Date.now()) {
          return { rows: [], rowCount: 0 };
        }
        reset.attempts += 1;
        return { rows: [{ attempts: reset.attempts }], rowCount: 1 };
      }
      if (query.startsWith('DELETE FROM reset_codes')) {
        if (reset && reset.username === params[0] && (params.length === 1 || reset.codeHash === params[1])) {
          reset = null;
          return { rowCount: 1, rows: [] };
        }
        return { rowCount: 0, rows: [] };
      }
      if (query.startsWith('WITH redeemed AS')) {
        if (!reset || reset.username !== params[0] || reset.codeHash !== params[1] || reset.attempts >= params[2] || new Date(reset.expiresAt).getTime() <= Date.now()) {
          return { rows: [], rowCount: 0 };
        }
        reset = null;
        user.password = params[3];
        return { rows: [{ username: user.username }], rowCount: 1 };
      }
      throw new Error(`Unexpected query: ${query}`);
    },
  };
}

test('SMTP configuration requires every mail setting and accepts configured Gmail SMTP', () => {
  assert.equal(isSmtpConfigured({}), false);
  assert.equal(isSmtpConfigured({ SMTP_HOST: 'smtp.gmail.com', SMTP_PORT: '587', SMTP_USER: 'x@gmail.com', SMTP_PASSWORD: 'app-password', SMTP_FROM: 'x@gmail.com' }), true);
});

test('reset code is emailed, expires after ten minutes, and correct code changes password once', async () => {
  const pool = createResetPool();
  let sent;
  const result = await requestPasswordReset({
    pool, bcrypt, username: 'tester',
    deliver: async (mail) => { sent = mail; },
  });
  assert.equal(result.delivered, true);
  assert.equal(sent.to, 'tester@example.com');
  assert.match(sent.code, /^\d{6}$/);
  assert.equal(new Date(sent.expiresAt).getTime() - Date.now() <= PASSWORD_RESET_TTL_MS, true);
  assert.notEqual(pool.reset.codeHash, sent.code);

  const wrong = await completePasswordReset({ pool, bcrypt, username: 'tester', code: '000000', newPassword: 'NewPassword123' });
  assert.equal(wrong.ok, false);
  assert.equal(pool.user.password, 'old-hash');
  const correct = await completePasswordReset({ pool, bcrypt, username: 'tester', code: sent.code, newPassword: 'NewPassword123' });
  assert.equal(correct.ok, true);
  assert.equal(pool.user.password, 'hashed:NewPassword123');
  assert.equal(pool.reset, null);
  assert.equal((await completePasswordReset({ pool, bcrypt, username: 'tester', code: sent.code, newPassword: 'AnotherPassword123' })).ok, false);
});

test('fifth incorrect reset code attempt invalidates the code without changing password', async () => {
  const pool = createResetPool();
  await requestPasswordReset({ pool, bcrypt, username: 'tester', deliver: async () => {} });
  for (let attempt = 1; attempt < PASSWORD_RESET_ATTEMPT_LIMIT; attempt++) {
    assert.equal((await completePasswordReset({ pool, bcrypt, username: 'tester', code: '000000', newPassword: 'NewPassword123' })).reason, 'invalid_code');
  }
  const fifth = await completePasswordReset({ pool, bcrypt, username: 'tester', code: '000000', newPassword: 'NewPassword123' });
  assert.equal(fifth.reason, 'attempts_exhausted');
  assert.equal(pool.reset, null);
  assert.equal(pool.user.password, 'old-hash');
});

test('expired reset codes are rejected and deleted', async () => {
  const pool = createResetPool();
  await requestPasswordReset({ pool, bcrypt, username: 'tester', deliver: async () => {} });
  pool.reset.expiresAt = new Date(Date.now() - 1);
  const expired = await completePasswordReset({ pool, bcrypt, username: 'tester', code: '123456', newPassword: 'NewPassword123' });
  assert.equal(expired.reason, 'invalid_code');
  assert.equal(pool.reset, null);
  assert.equal(pool.user.password, 'old-hash');
});
