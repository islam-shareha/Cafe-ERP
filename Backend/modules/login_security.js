export const LOGIN_FAILURE_LIMIT = 3;
export const LOGIN_LOCKOUT_MS = 5 * 60 * 1000;

export function normalizeLoginKey(username) {
  return String(username || '').trim().toLowerCase().slice(0, 150);
}

export function loginLockRemainingMs(lockedUntil, now = Date.now()) {
  const expires = lockedUntil instanceof Date ? lockedUntil.getTime() : new Date(lockedUntil).getTime();
  return Number.isFinite(expires) && expires > now ? expires - now : 0;
}

export function formatLoginLockMessage(remainingMs) {
  const seconds = Math.max(1, Math.ceil(remainingMs / 1000));
  const minutes = Math.floor(seconds / 60);
  const restSeconds = seconds % 60;
  return `تم إيقاف تسجيل الدخول مؤقتاً بسبب محاولات فاشلة. حاول بعد ${minutes} دقيقة و${restSeconds} ثانية.`;
}

export async function getLoginLock(pool, username, now = Date.now()) {
  const key = normalizeLoginKey(username);
  if (!key) return { locked: false, remainingMs: 0 };
  const result = await pool.query('SELECT locked_until FROM login_attempts WHERE username_key = $1', [key]);
  const remainingMs = loginLockRemainingMs(result.rows[0]?.locked_until, now);
  return { locked: remainingMs > 0, remainingMs };
}

export async function recordFailedLogin(pool, username) {
  const key = normalizeLoginKey(username);
  if (!key) return { failedAttempts: 0, lockedUntil: null };
  const result = await pool.query(`
    INSERT INTO login_attempts (username_key, failed_attempts, locked_until, updated_at)
    VALUES ($1, 1, NULL, NOW())
    ON CONFLICT (username_key) DO UPDATE SET
      failed_attempts = CASE
        WHEN login_attempts.locked_until IS NOT NULL AND login_attempts.locked_until <= NOW() THEN 1
        ELSE login_attempts.failed_attempts + 1
      END,
      locked_until = CASE
        WHEN login_attempts.locked_until IS NOT NULL AND login_attempts.locked_until <= NOW() THEN NULL
        WHEN login_attempts.failed_attempts + 1 >= $2 THEN NOW() + INTERVAL '5 minutes'
        ELSE login_attempts.locked_until
      END,
      updated_at = NOW()
    RETURNING failed_attempts, locked_until
  `, [key, LOGIN_FAILURE_LIMIT]);
  return {
    failedAttempts: Number(result.rows[0]?.failed_attempts || 0),
    lockedUntil: result.rows[0]?.locked_until || null,
  };
}

export async function clearLoginFailures(pool, username) {
  const key = normalizeLoginKey(username);
  if (key) await pool.query('DELETE FROM login_attempts WHERE username_key = $1', [key]);
}
