# Login and reset update

This amendment supersedes the earlier security report's statement that password-reset email delivery is unavailable until a provider is configured.

- Login attempt tracking is stored in PostgreSQL, keyed by a normalized username. All application login routes use the same mechanism. The third failed attempt starts a 5-minute lock; requests during the lock return the remaining wait time. Correct authentication clears the failure record. Unknown usernames and incorrect passwords share the same credential error.
- User records now have an optional email field. It can be created or changed in user-management views and is exposed through the existing authorized user list.
- Reset request uses a username. If SMTP is configured and the account has an email, a random 6-digit code is emailed. The database stores only a bcrypt hash; the code expires in 10 minutes. Five incorrect attempts remove the code. A correct unexpired code changes the password and is consumed. The response to reset requests does not disclose whether a username or email is registered. The reset code is never logged.
- SMTP uses Gmail: `smtp.gmail.com`, port 587 with STARTTLS, user/from `islamsamirsuleiman2@gmail.com`. The runtime needs `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASSWORD`, and `SMTP_FROM`. The example file contains placeholders only. The actual app password must be saved to the runtime environment from the separately issued vault link; it is not in source, report, or archive.
- When required SMTP settings are absent, reset requests stop with a clear setup message instead of silently recording an undelivered code. Email delivery and the database migration have not been exercised against live Gmail or PostgreSQL in this environment.

Checks: focused lockout/reset tests and the full backend suite pass. The tested cases include lock duration and expiry, hashed emailed code, correct reset, five-attempt invalidation, and expired-code invalidation.
