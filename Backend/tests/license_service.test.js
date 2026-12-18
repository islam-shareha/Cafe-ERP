import test from 'node:test';
import assert from 'node:assert/strict';
import { generateLicenseKey, verifyLicenseKey } from '../license_service.js';

test('license signing fails closed without LICENSE_HMAC_SECRET', () => {
  const prior = process.env.LICENSE_HMAC_SECRET;
  delete process.env.LICENSE_HMAC_SECRET;
  try {
    assert.throws(() => generateLicenseKey('ASCS-TEST-DEVICE', 'lifetime'), /LICENSE_HMAC_SECRET is required/);
  } finally {
    if (prior === undefined) delete process.env.LICENSE_HMAC_SECRET;
    else process.env.LICENSE_HMAC_SECRET = prior;
  }
});

test('license signature uses 16 hex characters and verifies under configured secret', () => {
  const prior = process.env.LICENSE_HMAC_SECRET;
  process.env.LICENSE_HMAC_SECRET = 'a'.repeat(64);
  try {
    const result = generateLicenseKey('ASCS-TEST-DEVICE', 'lifetime');
    assert.match(result.licenseKey, /^ASCS-LT-99991231-[A-F0-9]{16}$/);
    assert.equal(verifyLicenseKey('ASCS-TEST-DEVICE', result.licenseKey).valid, true);
    assert.equal(verifyLicenseKey('ASCS-OTHER-DEVICE', result.licenseKey).valid, false);
  } finally {
    if (prior === undefined) delete process.env.LICENSE_HMAC_SECRET;
    else process.env.LICENSE_HMAC_SECRET = prior;
  }
});
