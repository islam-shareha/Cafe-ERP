import test from 'node:test';
import assert from 'node:assert/strict';
import {
  LOGIN_FAILURE_LIMIT,
  LOGIN_LOCKOUT_MS,
  clearLoginFailures,
  formatLoginLockMessage,
  getLoginLock,
  normalizeLoginKey,
  recordFailedLogin,
} from '../modules/login_security.js';

function createPool() {
  const states = new Map();
  let now = Date.now();
  return {
    states,
    setNow(value) { now = value; },
    async query(sql, params = []) {
      const query = String(sql).replace(/\s+/g, ' ').trim();
      const key = params[0];
      if (query.startsWith('SELECT locked_until FROM login_attempts')) {
        const state = states.get(key);
        return { rows: state ? [{ locked_until: state.lockedUntil }] : [] };
      }
      if (query.startsWith('INSERT INTO login_attempts')) {
        const prior = states.get(key);
        let attempts = !prior || (prior.lockedUntil && prior.lockedUntil.getTime() <= now) ? 1 : prior.failedAttempts + 1;
        let lockedUntil = prior?.lockedUntil && prior.lockedUntil.getTime() > now ? prior.lockedUntil : null;
        if (attempts >= LOGIN_FAILURE_LIMIT) lockedUntil = new Date(now + LOGIN_LOCKOUT_MS);
        const state = { failedAttempts: attempts, lockedUntil };
        states.set(key, state);
        return { rows: [{ failed_attempts: attempts, locked_until: lockedUntil }] };
      }
      if (query.startsWith('DELETE FROM login_attempts')) {
        states.delete(key);
        return { rowCount: 1, rows: [] };
      }
      throw new Error(`Unexpected query: ${query}`);
    },
  };
}

test('username login lockout starts after three failures, survives until 5 minutes, then resets', async () => {
  const pool = createPool();
  const username = '  ExampleUser  ';
  assert.equal(normalizeLoginKey(username), 'exampleuser');
  for (let attempt = 1; attempt < LOGIN_FAILURE_LIMIT; attempt++) {
    const result = await recordFailedLogin(pool, username);
    assert.equal(result.failedAttempts, attempt);
    assert.equal((await getLoginLock(pool, 'exampleuser')).locked, false);
  }
  const third = await recordFailedLogin(pool, username);
  assert.equal(third.failedAttempts, 3);
  const locked = await getLoginLock(pool, 'EXAMPLEUSER', Date.now());
  assert.equal(locked.locked, true);
  assert.match(formatLoginLockMessage(locked.remainingMs), /تسجيل الدخول مؤقتاً/);

  pool.setNow(Date.now() + LOGIN_LOCKOUT_MS + 1000);
  assert.equal((await getLoginLock(pool, username, Date.now() + LOGIN_LOCKOUT_MS + 1000)).locked, false);
  const next = await recordFailedLogin(pool, username);
  assert.equal(next.failedAttempts, 1);
  await clearLoginFailures(pool, username);
  assert.equal((await getLoginLock(pool, username)).locked, false);
});
