import crypto from 'node:crypto';

export const PASSWORD_RESET_TTL_MS = 10 * 60 * 1000;
export const PASSWORD_RESET_ATTEMPT_LIMIT = 5;

export function isSmtpConfigured(env = process.env) {
  return Boolean(
    String(env.SMTP_HOST || '').trim() &&
    Number.isInteger(Number(env.SMTP_PORT)) && Number(env.SMTP_PORT) > 0 &&
    String(env.SMTP_USER || '').trim() &&
    String(env.SMTP_PASSWORD || '').trim() &&
    String(env.SMTP_FROM || '').trim()
  );
}

export async function requestPasswordReset({ pool, bcrypt, username, deliver, now = new Date() }) {
  const normalizedUsername = String(username || '').trim();
  if (!normalizedUsername) return { requested: true, delivered: false };

  const userQ = await pool.query('SELECT username, email FROM users WHERE username = $1', [normalizedUsername]);
  const user = userQ.rows[0];
  if (!user?.email) return { requested: true, delivered: false };

  const recent = await pool.query(`
    SELECT id FROM reset_codes
    WHERE username = $1 AND created_at > NOW() - INTERVAL '60 seconds'
    LIMIT 1
  `, [user.username]);
  if (recent.rows.length > 0) return { requested: true, delivered: false, throttled: true };

  const code = String(crypto.randomInt(100000, 1000000));
  const codeHash = await bcrypt.hash(code, 10);
  const expiresAt = new Date(now.getTime() + PASSWORD_RESET_TTL_MS);
  await pool.query(`
    INSERT INTO reset_codes (username, code_hash, attempts, expires_at, created_at)
    VALUES ($1, $2, 0, $3, NOW())
    ON CONFLICT (username) DO UPDATE
    SET code_hash = $2, attempts = 0, expires_at = $3, created_at = NOW()
  `, [user.username, codeHash, expiresAt]);

  try {
    await deliver({ to: user.email, code, expiresAt });
    return { requested: true, delivered: true };
  } catch (_) {
    await pool.query('DELETE FROM reset_codes WHERE username = $1 AND code_hash = $2', [user.username, codeHash]);
    return { requested: true, delivered: false, deliveryFailed: true };
  }
}

export async function completePasswordReset({ pool, bcrypt, username, code, newPassword }) {
  const normalizedUsername = String(username || '').trim();
  const normalizedCode = String(code || '').trim();
  const password = String(newPassword || '');
  if (!normalizedUsername || !/^\d{6}$/.test(normalizedCode) || password.length < 8) {
    return { ok: false, reason: 'invalid_input' };
  }

  const userQ = await pool.query('SELECT username FROM users WHERE username = $1', [normalizedUsername]);
  if (userQ.rows.length === 0) return { ok: false, reason: 'invalid_code' };

  const codeQ = await pool.query('SELECT * FROM reset_codes WHERE username = $1', [normalizedUsername]);
  const record = codeQ.rows[0];
  if (!record) return { ok: false, reason: 'invalid_code' };
  if (new Date(record.expires_at).getTime() <= Date.now()) {
    await pool.query('DELETE FROM reset_codes WHERE username = $1', [normalizedUsername]);
    return { ok: false, reason: 'invalid_code' };
  }
  if (Number(record.attempts || 0) >= PASSWORD_RESET_ATTEMPT_LIMIT) {
    await pool.query('DELETE FROM reset_codes WHERE username = $1', [normalizedUsername]);
    return { ok: false, reason: 'attempts_exhausted' };
  }

  const matches = await bcrypt.compare(normalizedCode, record.code_hash);
  if (!matches) {
    const failed = await pool.query(`
      UPDATE reset_codes
      SET attempts = attempts + 1
      WHERE username = $1 AND attempts < $2 AND expires_at > NOW()
      RETURNING attempts
    `, [normalizedUsername, PASSWORD_RESET_ATTEMPT_LIMIT]);
    if (failed.rows.length === 0) {
      await pool.query('DELETE FROM reset_codes WHERE username = $1', [normalizedUsername]);
      return { ok: false, reason: 'attempts_exhausted' };
    }
    const attempts = Number(failed.rows[0].attempts || 0);
    if (attempts >= PASSWORD_RESET_ATTEMPT_LIMIT) {
      await pool.query('DELETE FROM reset_codes WHERE username = $1', [normalizedUsername]);
      return { ok: false, reason: 'attempts_exhausted' };
    }
    return { ok: false, reason: 'invalid_code' };
  }

  const passwordHash = await bcrypt.hash(password, 10);
  const changed = await pool.query(`
    WITH redeemed AS (
      DELETE FROM reset_codes
      WHERE username = $1 AND code_hash = $2 AND attempts < $3 AND expires_at > NOW()
      RETURNING username
    )
    UPDATE users SET password = $4
    WHERE username = (SELECT username FROM redeemed)
    RETURNING username
  `, [normalizedUsername, record.code_hash, PASSWORD_RESET_ATTEMPT_LIMIT, passwordHash]);
  if (changed.rowCount === 0) return { ok: false, reason: 'invalid_code' };
  return { ok: true, username: normalizedUsername };
}
