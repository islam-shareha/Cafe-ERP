import crypto from 'crypto';

const getSecret = () => {
  const secret = String(process.env.LICENSE_HMAC_SECRET || '');
  if (secret.length < 32 || /^(replace|change)[_-]/i.test(secret)) {
    throw new Error('LICENSE_HMAC_SECRET is required and must be at least 32 characters. Set it in Backend/.env; existing licenses may need re-issuing when it changes.');
  }
  return secret;
};

export function assertLicenseSecret() {
  getSecret();
}

/**
 * توليد مفتاح ترخيص لجهاز معين (شهري، ربع سنوي، سنوي، مدى الحياة)
 * @param {string} deviceCode - كود الجهاز مثل ASCS-XXXX-XXXX-XXXX-XXXX
 * @param {string} type - 'monthly' | '3months' | 'yearly' | 'lifetime'
 */
export function generateLicenseKey(deviceCode, type = 'monthly') {
  let cleanCode = (deviceCode || '').trim().toUpperCase();
  if (!cleanCode || !cleanCode.startsWith('ASCS-')) {
    const r1 = crypto.randomBytes(2).toString('hex').toUpperCase();
    const r2 = crypto.randomBytes(2).toString('hex').toUpperCase();
    const r3 = crypto.randomBytes(2).toString('hex').toUpperCase();
    cleanCode = `ASCS-${r1}-${r2}-${r3}`;
  }
  const now = new Date();
  let expDateStr = '99991231';
  let typeCode = 'LT'; // Lifetime
  let typeLabel = 'مدى الحياة (دائم)';

  if (type === 'monthly') {
    typeCode = 'M1';
    typeLabel = 'اشتراك شهري (1 شهر)';
    now.setMonth(now.getMonth() + 1);
    expDateStr = now.toISOString().slice(0, 10).replace(/-/g, '');
  } else if (type === '3months') {
    typeCode = 'M3';
    typeLabel = 'اشتراك ربع سنوي (3 أشهر)';
    now.setMonth(now.getMonth() + 3);
    expDateStr = now.toISOString().slice(0, 10).replace(/-/g, '');
  } else if (type === 'yearly') {
    typeCode = 'Y1';
    typeLabel = 'اشتراك سنوي (1 سنة)';
    now.setFullYear(now.getFullYear() + 1);
    expDateStr = now.toISOString().slice(0, 10).replace(/-/g, '');
  }

  const payload = `${cleanCode}:${typeCode}:${expDateStr}`;
  const sig = crypto.createHmac('sha256', getSecret()).update(payload).digest('hex').toUpperCase().slice(0, 16);

  const licenseKey = `ASCS-${typeCode}-${expDateStr}-${sig}`;
  const formattedExp = typeCode === 'LT' ? 'دائم مدى الحياة' : `${expDateStr.slice(0, 4)}/${expDateStr.slice(4, 6)}/${expDateStr.slice(6, 8)}`;

  return {
    deviceCode: cleanCode,
    type,
    typeCode,
    typeLabel,
    licenseKey,
    expirationDate: formattedExp
  };
}

/**
 * التحقق من كود الترخيص
 */
export function verifyLicenseKey(deviceCode, licenseKey) {
  try {
    const cleanKey = (licenseKey || '').trim().toUpperCase();
    const parts = cleanKey.split('-');
    if (parts.length !== 4 || parts[0] !== 'ASCS') {
      return { valid: false, error: 'صيغة كود التفعيل غير صحيحة' };
    }

    const typeCode = parts[1];
    const expDateStr = parts[2];
    const sig = parts[3];

    const cleanCode = (deviceCode || '').trim().toUpperCase();
    const payload = `${cleanCode}:${typeCode}:${expDateStr}`;
    const expectedSig = crypto.createHmac('sha256', getSecret()).update(payload).digest('hex').toUpperCase().slice(0, 16);

    if (!/^[A-F0-9]{16}$/.test(sig) || sig !== expectedSig) {
      return { valid: false, error: 'مفتاح التفعيل غير مخصص لهذا الجهاز أو تم التلاعب به' };
    }

    if (typeCode !== 'LT') {
      const year = parseInt(expDateStr.slice(0, 4), 10);
      const month = parseInt(expDateStr.slice(4, 6), 10) - 1;
      const day = parseInt(expDateStr.slice(6, 8), 10);
      const expDate = new Date(year, month, day, 23, 59, 59);

      if (new Date() > expDate) {
        return { valid: false, expired: true, error: `انتهت صلاحية هذا الترخيص بتاريخ ${year}/${month + 1}/${day}` };
      }
    }

    let typeLabel = 'مدى الحياة (دائم)';
    if (typeCode === 'M1') typeLabel = 'اشتراك شهري (1 شهر)';
    if (typeCode === 'M3') typeLabel = 'اشتراك ربع سنوي (3 أشهر)';
    if (typeCode === 'Y1') typeLabel = 'اشتراك سنوي (1 سنة)';

    const formattedExp = typeCode === 'LT' ? 'دائم مدى الحياة' : `${expDateStr.slice(0, 4)}/${expDateStr.slice(4, 6)}/${expDateStr.slice(6, 8)}`;

    return {
      valid: true,
      typeCode,
      typeLabel,
      expirationDate: formattedExp
    };
  } catch (err) {
    return { valid: false, error: 'خطأ أثناء التحقق: ' + err.message };
  }
}
