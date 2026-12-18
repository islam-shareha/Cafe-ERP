import path from 'path';
import fs from 'fs';
import zlib from 'zlib';
import { fileURLToPath } from 'url';
const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

import express from 'express';
import bcrypt from 'bcryptjs';
import session from 'express-session';
import crypto from 'crypto';
import cors from 'cors';
import { rateLimit } from 'express-rate-limit';
import nodemailer from 'nodemailer';
import dotenv from 'dotenv';
import multer from 'multer';
import sharp from 'sharp';
import { v2 as cloudinary } from 'cloudinary';
import pool, { initDb, initialProducts, DRINK_CATEGORIES } from './db.js';
import { generateLicenseKey, verifyLicenseKey, assertLicenseSecret } from './license_service.js';
import { generateSalesDecisions } from './sales_decisions.js';
import { registerReservationRoutes } from './modules/reservations.js';
import {
    normalizePermissions,
    hasPermission,
    persistSession,
    loadSession,
    deleteSession,
    revokeUserSessions,
    updateSessionTenant,
} from './modules/auth_permissions.js';
import { saveLocalProductImage } from './modules/local_uploads.js';
import { getLoginLock, recordFailedLogin, clearLoginFailures, formatLoginLockMessage, loginLockRemainingMs } from './modules/login_security.js';
import { isSmtpConfigured, requestPasswordReset, completePasswordReset } from './modules/password_reset.js';
import { createBudgetRouter, getBudgetReportData, getCashFlowDetailsData, parseDateRange } from './modules/budget.js';
import { normalizeCycle, validatePayrollPayment, getEmployeePayrollDetails } from './modules/payroll.js';
import { createSuppliersRouter } from './modules/suppliers.js';
import { createDraftsRouter, processOrderCheckoutTransaction, resolveCheckoutLinePrice } from './modules/drafts.js';
import { createReturnsRouter } from './modules/returns.js';
import { buildReportsExcelBuffer, buildOrdersExcelBuffer } from './modules/reports_export.js';
import { createWarehousesRouter } from './modules/warehouses.js';
import { createTradersRouter } from './modules/traders.js';
import { createReturnedItemsAndCreditRouter } from './modules/returned_items_and_credit.js';
import {
    canCustomerEditOrder,
    parseStoredOrderMetadata,
    buildAndDeductMenuOrderPayload,
    resolveMenuOrderPaidAmount,
    restoreProductsStockForItems,
} from './modules/kitchen_menu_orders.js';
import {
    generatePrintKey,
    isBridgeConnected,
    normalizeKitchenSettingsInput,
    buildKitchenTicketPayload,
    enqueueKitchenPrintJobIfEnabled,
    buildTestKitchenPayload,
} from './modules/kitchen_print_queue.js';
dotenv.config({ path: path.join(__dirname, '.env') });

// إعداد Cloudinary لرفع صور المنتجات
cloudinary.config({
    cloud_name: process.env.CLOUDINARY_CLOUD_NAME,
    api_key: process.env.CLOUDINARY_API_KEY,
    api_secret: process.env.CLOUDINARY_API_SECRET,
});

const ALLOWED_IMAGE_EXTS = new Set([
    '.jpg', '.jpeg', '.jfif', '.png', '.webp', '.gif', '.bmp', '.tif', '.tiff', '.avif', '.heic', '.heif'
]);
const MAX_UPLOAD_INPUT_BYTES = 20 * 1024 * 1024; // 20 ميجابايت قبل الضغط التلقائي
const TARGET_UPLOAD_BYTES = 1024 * 1024; // ضغط تلقائي إلى 1 ميجابايت أو أقل

function isSupportedImageMagicBytes(buf) {
    if (!buf || buf.length < 12) return false;
    // JPEG: FF D8 FF
    if (buf[0] === 0xFF && buf[1] === 0xD8 && buf[2] === 0xFF) return true;
    // PNG: 89 50 4E 47
    if (buf[0] === 0x89 && buf[1] === 0x50 && buf[2] === 0x4E && buf[3] === 0x47) return true;
    // GIF: GIF8
    if (buf[0] === 0x47 && buf[1] === 0x49 && buf[2] === 0x46 && buf[3] === 0x38) return true;
    // WebP: RIFF....WEBP
    if (buf.subarray(0, 4).toString('ascii') === 'RIFF' && buf.subarray(8, 12).toString('ascii') === 'WEBP') return true;
    // BMP: BM
    if (buf[0] === 0x42 && buf[1] === 0x4D) return true;
    // TIFF: II* or MM*
    if ((buf[0] === 0x49 && buf[1] === 0x49 && buf[2] === 0x2A && buf[3] === 0x00) ||
        (buf[0] === 0x4D && buf[1] === 0x4D && buf[2] === 0x00 && buf[3] === 0x2A)) return true;
    // AVIF / HEIC / HEIF (ISO BMFF 'ftyp')
    if (buf.subarray(4, 8).toString('ascii') === 'ftyp') return true;
    return false;
}

async function normalizeAndCompressImage(inputBuffer) {
    const attempts = [
        { maxDim: 1600, quality: 85 },
        { maxDim: 1400, quality: 78 },
        { maxDim: 1200, quality: 70 },
        { maxDim: 1000, quality: 62 },
        { maxDim: 800, quality: 52 },
        { maxDim: 640, quality: 45 },
    ];
    for (const { maxDim, quality } of attempts) {
        const out = await sharp(inputBuffer, { failOn: 'none' })
            .rotate()
            .resize({ width: maxDim, height: maxDim, fit: 'inside', withoutEnlargement: true })
            .webp({ quality })
            .toBuffer();
        if (out.length <= TARGET_UPLOAD_BYTES) {
            return out;
        }
    }
    return sharp(inputBuffer, { failOn: 'none' })
        .rotate()
        .resize({ width: 512, height: 512, fit: 'inside', withoutEnlargement: true })
        .webp({ quality: 40 })
        .toBuffer();
}

function validateProductImageUrl(value) {
    if (value === undefined || value === null) return { ok: true, value: null };
    const raw = String(value).trim();
    if (raw === '') return { ok: true, value: '' };
    if (raw.length > 2048 || /[\u0000-\u001F\u007F"'<>]/.test(raw)) return { ok: false };
    if (raw.startsWith('/uploads/products/') && !raw.startsWith('//') && !raw.split('/').includes('..')) {
        return { ok: true, value: raw };
    }
    try {
        const url = new URL(raw);
        if (!['https:', 'http:'].includes(url.protocol) || !url.hostname || url.username || url.password) return { ok: false };
        return { ok: true, value: raw };
    } catch (_) {
        return { ok: false };
    }
}

const upload = multer({
    storage: multer.memoryStorage(),
    limits: { fileSize: MAX_UPLOAD_INPUT_BYTES },
    fileFilter: (_req, file, cb) => {
        const mime = (file.mimetype || '').toLowerCase();
        const ext = path.extname(file.originalname || '').toLowerCase();
        // Flutter's http.MultipartFile.fromBytes defaults Content-Type to application/octet-stream
        if (mime.startsWith('image/') || (mime === 'application/octet-stream' && (ALLOWED_IMAGE_EXTS.has(ext) || !ext))) {
            cb(null, true);
        } else {
            cb(new Error('يرجى اختيار ملف صورة صالح'));
        }
    }
});

const app = express();
const PORT = process.env.PORT || 3000;

const sessionSecret = String(process.env.SESSION_SECRET || '');
if (sessionSecret.length < 32 || /^(replace|change)[_-]/i.test(sessionSecret)) {
    throw new Error('SESSION_SECRET is required and must be at least 32 characters. Set a unique random value in Backend/.env.');
}
assertLicenseSecret();
if (!process.env.DATABASE_URL && !process.env.PGPASSWORD) {
    throw new Error('Set DATABASE_URL or PGPASSWORD in Backend/.env before starting the server.');
}
if (process.env.NODE_ENV === 'production' || process.env.TRUST_PROXY === 'true') {
    app.set('trust proxy', Number(process.env.TRUST_PROXY_HOPS || 1));
}

// تشغيل وتهيئة قاعدة بيانات PostgreSQL
try {
    await initDb();
} catch (err) {
    console.error('Database initialization failed:', err.message);
    throw err;
}

// الوسائط الأساسية (Middlewares)
const allowedCorsOrigins = new Set((process.env.CORS_ORIGINS || '').split(',').map((origin) => origin.trim()).filter(Boolean));
app.use(cors({
    origin: (origin, callback) => callback(null, !origin || allowedCorsOrigins.has(origin)),
    credentials: true,
}));
app.use((req, res, next) => {
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('Referrer-Policy', 'no-referrer');
    next();
});
app.use(express.json());
app.use(express.urlencoded({ extended: true }));
app.use(session({
    secret: sessionSecret,
    resave: false,
    saveUninitialized: false,
    cookie: {
        httpOnly: true,
        sameSite: 'lax',
        secure: process.env.NODE_ENV === 'production' || process.env.SESSION_COOKIE_SECURE === 'true',
        maxAge: 7 * 24 * 60 * 60 * 1000 // 7 أيام
    }
}));

const loginLimiter = rateLimit({ windowMs: 15 * 60 * 1000, limit: 10, standardHeaders: 'draft-7', legacyHeaders: false, skipSuccessfulRequests: true, message: { error: 'محاولات كثيرة، حاول مرة أخرى بعد قليل' } });
const resetLimiter = rateLimit({ windowMs: 15 * 60 * 1000, limit: 5, standardHeaders: 'draft-7', legacyHeaders: false, message: { error: 'محاولات كثيرة، حاول مرة أخرى بعد قليل' } });
const orderLimiter = rateLimit({ windowMs: 60 * 1000, limit: 60, standardHeaders: 'draft-7', legacyHeaders: false, message: { error: 'محاولات كثيرة، حاول مرة أخرى بعد قليل' } });
const uploadLimiter = rateLimit({ windowMs: 60 * 1000, limit: 10, standardHeaders: 'draft-7', legacyHeaders: false, message: { error: 'محاولات كثيرة، حاول مرة أخرى بعد قليل' } });
const reviewLimiter = rateLimit({ windowMs: 60 * 60 * 1000, limit: 10, standardHeaders: 'draft-7', legacyHeaders: false, message: { error: 'محاولات كثيرة، حاول مرة أخرى بعد قليل' } });
const pingLimiter = rateLimit({ windowMs: 60 * 1000, limit: 30, standardHeaders: 'draft-7', legacyHeaders: false, message: { error: 'محاولات كثيرة، حاول مرة أخرى بعد قليل' } });
app.use(['/api/login', '/api/admin-login', '/api/super-admin/login'], loginLimiter);
app.use(['/api/forgot/request', '/api/forgot/reset'], resetLimiter);
app.use(['/api/menu/order', '/api/checkout', '/api/drafts'], orderLimiter);
app.use('/api/upload-image', uploadLimiter);
app.use('/api/reviews', reviewLimiter);
app.use('/api/device/ping', pingLimiter);

// خريطة الجلسات لضمان بقاء تسجيل الدخول حتى لو المتصفح حظر الكوكيز بين المنافذ المختلفة
export const tokenSessions = new Map();
const uploadsRootDir = path.join(__dirname, 'uploads');
const productUploadsDir = path.join(uploadsRootDir, 'products');
app.use('/uploads', express.static(uploadsRootDir));

app.use(async (req, res, next) => {
    const sessionId = req.headers['x-session-id'];
    if ((!req.session || !req.session.user) && sessionId) {
        try {
            const s = await loadSession(pool, tokenSessions, sessionId);
            if (s) {
                if (!req.session) req.session = {};
                req.session.userId = s.userId;
                req.session.user = s.user;
                req.session.role = s.role;
                req.session.tenantId = s.tenantId;
                req.session.activeTenantId = s.activeTenantId || s.tenantId;
                req.session.permissions = s.permissions;
            }
        } catch (_) {}
    }
    if (req.session && req.session.user && req.session.permissions === undefined) {
        try {
            const pQ = await pool.query('SELECT permissions, role FROM users WHERE username = $1', [req.session.user]);
            if (pQ.rows.length > 0) {
                req.session.permissions = normalizePermissions(pQ.rows[0].permissions, pQ.rows[0].role);
                if (sessionId && tokenSessions.has(sessionId)) {
                    tokenSessions.get(sessionId).permissions = req.session.permissions;
                }
            }
        } catch (_) {}
    }
    next();
});

const DRINK_CATEGORY_SET = new Set(DRINK_CATEGORIES);
const INVALID_CATEGORY_MSG = 'الأقسام المتاحة للمشروبات فقط (مشروبات ساخنة، مشروبات باردة، عصائر فريش)';

// ---------------- حماية SQL Injection وفلترة المدخلات + الـ Pagination ----------------

function parsePositiveInt(val, fallback = null) {
    if (val === undefined || val === null || val === '') return fallback;
    if (typeof val === 'number') {
        return Number.isSafeInteger(val) && val > 0 ? val : null;
    }
    const str = String(val).trim();
    if (!/^\d{1,12}$/.test(str)) return null;
    const num = Number(str);
    return Number.isSafeInteger(num) && num > 0 ? num : null;
}

function parseNonNegativeInt(val, fallback = null) {
    if (val === undefined || val === null || val === '') return fallback;
    if (typeof val === 'number') {
        return Number.isSafeInteger(val) && val >= 0 ? val : null;
    }
    const str = String(val).trim();
    if (!/^\d{1,12}$/.test(str)) return null;
    const num = Number(str);
    return Number.isSafeInteger(num) && num >= 0 ? num : null;
}

function parsePagination(query, defaultLimit = 50, maxLimit = 100) {
    const page = query?.page !== undefined ? (parsePositiveInt(query.page, 1) || 1) : 1;
    let limit = query?.limit !== undefined ? (parsePositiveInt(query.limit, defaultLimit) || defaultLimit) : defaultLimit;
    if (limit > maxLimit) limit = maxLimit;
    const offset = (page - 1) * limit;
    return { page, limit, offset };
}

function escapeLikePattern(str) {
    return String(str || '').replace(/[\\%_]/g, '\\$&');
}

function buildPaginationMeta(page, limit, total) {
    const totalNum = parseInt(total, 10) || 0;
    const totalPages = Math.max(1, Math.ceil(totalNum / limit));
    return {
        page,
        limit,
        total: totalNum,
        totalPages,
        hasMore: page < totalPages,
        hasPrev: page > 1
    };
}

function sendPaginatedArray(res, req, rows, total, { page, limit }) {
    const meta = buildPaginationMeta(page, limit, total);
    res.setHeader('X-Total-Count', String(meta.total));
    res.setHeader('X-Page', String(meta.page));
    res.setHeader('X-Limit', String(meta.limit));
    res.setHeader('X-Total-Pages', String(meta.totalPages));
    res.setHeader('X-Has-More', String(meta.hasMore));
    if (req.query?.paginated === '1' || req.query?.paginated === 'true') {
        return res.json({ success: true, data: rows, pagination: meta });
    }
    return res.json(rows);
}

const SQLI_PATTERNS = [
    /(\bUNION\s+(ALL\s+)?SELECT\b)/i,
    /(\b(DROP|TRUNCATE|ALTER)\s+(TABLE|DATABASE|SCHEMA|INDEX)\b)/i,
    /(\bINSERT\s+INTO\b.*\bVALUES\b)/i,
    /(\bDELETE\s+FROM\b)/i,
    /(;\s*(SELECT|INSERT|UPDATE|DELETE|DROP|ALTER|CREATE|EXEC)\b)/i,
    /(\b(PG_SLEEP|SLEEP|BENCHMARK|WAITFOR\s+DELAY)\s*\()/i,
    /(\bINFORMATION_SCHEMA\b|\bPG_CATALOG\b)/i,
    /(['"]\s*(OR|AND)\s+['"\d]+\s*=\s*['"\d]+(\s*--|\s*#|\s*$))/i,
    /(\b(OR|AND)\s+1\s*=\s*1\b(\s*--|\s*#|\s*$))/i
];

function hasSqlInjectionPayload(value, keyPath = '') {
    if (value === null || value === undefined) return false;
    if (/(password|pass|secret|licenseKey|imageUrl|image_url)/i.test(keyPath)) return false;
    if (typeof value === 'string') {
        if (value.length > 5000) return false;
        return SQLI_PATTERNS.some((rx) => rx.test(value));
    }
    if (Array.isArray(value)) {
        return value.some((item, idx) => hasSqlInjectionPayload(item, `${keyPath}[${idx}]`));
    }
    if (typeof value === 'object') {
        return Object.entries(value).some(([k, v]) => hasSqlInjectionPayload(v, k));
    }
    return false;
}

function sqlInjectionGuard(req, res, next) {
    let decodedUrl = req.originalUrl || '';
    try { decodedUrl = decodeURIComponent(decodedUrl); } catch (_) {}
    if (
        hasSqlInjectionPayload(decodedUrl, 'url') ||
        hasSqlInjectionPayload(req.query, 'query') ||
        hasSqlInjectionPayload(req.params, 'params') ||
        hasSqlInjectionPayload(req.body, 'body')
    ) {
        return res.status(400).json({ error: 'تم رفض الطلب لاحتوائه على مدخلات غير صالحة' });
    }
    next();
}

app.use('/api', sqlInjectionGuard);

// دالة توحيد رقم الهاتف المصري
function normalizePhone(raw) {
    let p = String(raw || '')
        .replace(/[\u0660-\u0669]/g, d => String(d.charCodeAt(0) - 0x0660))
        .replace(/[^\d+]/g, '');
    if (p.startsWith('+20')) p = '0' + p.slice(3);
    else if (p.startsWith('0020')) p = '0' + p.slice(4);
    else if (p.startsWith('20') && p.length === 12) p = '0' + p.slice(2);
    return /^01[0125]\d{8}$/.test(p) ? p : null;
}

function normalizeEmail(raw) {
    const email = String(raw || '').trim();
    if (!email) return { ok: true, value: null };
    if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return { ok: false, value: null };
    return { ok: true, value: email.toLowerCase() };
}

// دالة تحديد الفرع الحالي (Tenant Resolution)
function resolveTenantId(req) {
    // السوبر أدمن يمكنه التبديل بين الفروع عبر الهيدر أو كويري أو الجلسة
    if (req.session?.role === 'super_admin') {
        const fromHeader = parsePositiveInt(req.headers['x-tenant-id']);
        const fromQuery = parsePositiveInt(req.query.tenant_id);
        const fromSession = parsePositiveInt(req.session.activeTenantId);
        if (fromHeader) return fromHeader;
        if (fromQuery) return fromQuery;
        if (fromSession) return fromSession;
    }
    // الأدمن والكاشير ملتزمين بالفرع التابعين له
    return parsePositiveInt(req.session?.tenantId, 1) || 1;
}

// وسيط التحقق من تسجيل الدخول
function isAuthenticated(req, res, next) {
    if (req.session && req.session.user) {
        req.tenantId = resolveTenantId(req);
        return next();
    }
    if (req.xhr || req.headers.accept?.includes('json') || req.path.startsWith('/api')) {
        return res.status(401).json({ error: 'انتهت الجلسة، يرجى تسجيل الدخول' });
    }
    res.redirect('/login');
}

// وسيط التحقق من صلاحيات الأدمن أو السوبر أدمن
function isAdmin(req, res, next) {
    const role = req.session?.role;
    if (role === 'admin' || role === 'super_admin') {
        return next();
    }
    return res.status(403).json({ error: 'هذا الإجراء يتطلب صلاحيات الأدمن' });
}

// وسيط التحقق من صلاحيات السوبر أدمن فقط (Multi-Tenant Management)
function isSuperAdmin(req, res, next) {
    if (req.session?.role === 'super_admin') {
        return next();
    }
    return res.status(403).json({ error: 'هذا الإجراء يتطلب صلاحيات السوبر أدمن (Super Admin) فقط' });
}

// ---------------- تسجيل الدخول والخروج ----------------

async function handleLogin(req, res, { adminOnly = false, superAdminOnly = false }) {
    try {
        const username = String(req.body.username || '').trim();
        const password = String(req.body.password || '');

        if (!username || !password) {
            return res.status(400).json({ error: 'يرجى كتابة اسم المستخدم وكلمة المرور' });
        }

        const loginLock = await getLoginLock(pool, username);
        if (loginLock.locked) {
            return res.status(429).json({ error: formatLoginLockMessage(loginLock.remainingMs) });
        }

        const userQuery = await pool.query(`
            SELECT u.*, t.name as tenant_name, t.code as tenant_code
            FROM users u
            LEFT JOIN tenants t ON u.tenant_id = t.id
            WHERE u.username = $1
        `, [username]);

        const user = userQuery.rows[0];
        const isMatch = user ? await bcrypt.compare(password, user.password) : false;
        if (!user || !isMatch || user.is_active === false || (superAdminOnly && user.role !== 'super_admin')) {
            const failure = await recordFailedLogin(pool, username);
            if (failure.lockedUntil) {
                return res.status(429).json({ error: formatLoginLockMessage(loginLockRemainingMs(failure.lockedUntil)) });
            }
            return res.status(401).json({ error: 'اسم المستخدم أو كلمة المرور غير صحيحة' });
        }

        const isSuper = user.role === 'super_admin';
        const isAdminRole = user.role === 'admin' || isSuper;
        await clearLoginFailures(pool, username);

        if (adminOnly && !isAdminRole) {
            return res.status(403).json({ error: 'هذا الحساب ليس لديه صلاحيات أدمن (حساب كاشير)' });
        }

        // حفظ بيانات المستخدم في الجلسة
        const permissions = normalizePermissions(user.permissions, user.role);
        req.session.userId = user.id;
        req.session.user = user.username;
        req.session.role = user.role;
        req.session.tenantId = user.tenant_id || 1;
        req.session.activeTenantId = user.tenant_id || 1;
        req.session.permissions = permissions;

        const token = crypto.randomUUID();
        await persistSession(pool, tokenSessions, token, {
            userId: user.id,
            user: user.username,
            role: user.role,
            tenantId: user.tenant_id || 1,
            activeTenantId: user.tenant_id || 1,
            permissions,
        });

        res.json({
            success: true,
            token,
            username: user.username,
            role: user.role,
            tenantId: user.tenant_id || 1,
            tenantName: user.tenant_name || 'الفرع الرئيسي',
            isSuperAdmin: isSuper,
            isAdmin: isAdminRole,
            permissions,
        });
    } catch (err) {
        console.error('Login error:', err);
        res.status(500).json({ error: 'حدث خطأ في الخادم أثناء تسجيل الدخول' });
    }
}

// تسجيل الدخول الموحد (يتعرف تلقائياً على الصلاحية: كاشير أو أدمن)
app.post('/api/login', (req, res) => handleLogin(req, res, { adminOnly: false }));
app.post('/api/admin-login', (req, res) => handleLogin(req, res, { adminOnly: true }));

// تسجيل دخول السوبر أدمن المنفصل والمخصص لرابط /super-admin
app.post('/api/super-admin/login', (req, res) => handleLogin(req, res, { superAdminOnly: true }));

// توليد مفتاح ترخيص لجهاز POS من لوحة السوبر أدمن وحفظ الجهاز (بدون اشتراط معرف المازربورد)
app.post('/api/super-admin/generate-license', isSuperAdmin, async (req, res) => {
    try {
        let { deviceCode, type, clientName, deviceName } = req.body;
        
        // إذا لم يتم تمرير كود الجهاز أو ترك فارغاً، يتم توليد كود فريد تلقائياً دون طلب ID البوردة
        if (!deviceCode || typeof deviceCode !== 'string' || !deviceCode.trim().startsWith('ASCS-')) {
            const rand1 = crypto.randomBytes(2).toString('hex').toUpperCase();
            const rand2 = crypto.randomBytes(2).toString('hex').toUpperCase();
            const rand3 = crypto.randomBytes(2).toString('hex').toUpperCase();
            deviceCode = `ASCS-${rand1}-${rand2}-${rand3}`;
        }

        const validTypes = ['monthly', '3months', 'yearly', 'lifetime'];
        const selectedType = validTypes.includes(type) ? type : 'monthly';

        const result = generateLicenseKey(deviceCode.trim(), selectedType);
        
        // حفظ أو تحديث الجهاز في قاعدة البيانات
        const client = (clientName || 'عميل كافيه').trim();
        const devName = (deviceName || 'جهاز كاشير').trim();

        await pool.query(`
            INSERT INTO registered_devices (
                device_code, client_name, device_name, license_key, 
                license_type, license_type_label, expiration_date, status, updated_at
            ) VALUES ($1, $2, $3, $4, $5, $6, $7, 'active', NOW())
            ON CONFLICT (device_code) DO UPDATE SET
                client_name = EXCLUDED.client_name,
                device_name = EXCLUDED.device_name,
                license_key = EXCLUDED.license_key,
                license_type = EXCLUDED.license_type,
                license_type_label = EXCLUDED.license_type_label,
                expiration_date = EXCLUDED.expiration_date,
                status = 'active',
                updated_at = NOW()
        `, [
            result.deviceCode, client, devName, result.licenseKey,
            result.type, result.typeLabel, result.expirationDate
        ]);

        res.json({
            success: true,
            ...result,
            clientName: client,
            deviceName: devName
        });
    } catch (err) {
        console.error('License key generation error:', err);
        res.status(500).json({ error: 'فشل توليد كود الترخيص: ' + err.message });
    }
});

// قائمة الأجهزة المتفعلة وأماكنها على GPS للسوبر أدمن (مع Pagination)
app.get('/api/super-admin/devices', isSuperAdmin, async (req, res) => {
    try {
        const { page, limit, offset } = parsePagination(req.query, 50, 100);
        const countQ = await pool.query('SELECT COUNT(*)::int as total FROM registered_devices');
        const total = countQ.rows[0]?.total || 0;

        const query = await pool.query(`
            SELECT 
                id, device_code, device_name, client_name, license_key,
                license_type, license_type_label, expiration_date, status,
                ip_address, latitude, longitude, city, country,
                motherboard_serial, motherboard_model,
                last_seen, created_at, updated_at,
                (NOW() - last_seen < INTERVAL '10 minutes') AS is_online
            FROM registered_devices
            ORDER BY last_seen DESC, id DESC
            LIMIT $1 OFFSET $2
        `, [limit, offset]);
        res.json({
            success: true,
            devices: query.rows,
            pagination: buildPaginationMeta(page, limit, total)
        });
    } catch (err) {
        console.error('Error fetching devices list:', err);
        res.status(500).json({ error: 'فشل جلب قائمة الأجهزة: ' + err.message });
    }
});

// تحديث حالة جهاز (حظر أو إعادة تفعيل)
app.post('/api/super-admin/devices/:deviceCode/status', isSuperAdmin, async (req, res) => {
    try {
        const { deviceCode } = req.params;
        const { status } = req.body;
        if (!['active', 'blocked'].includes(status)) {
            return res.status(400).json({ error: 'حالة غير صحيحة' });
        }
        await pool.query(`UPDATE registered_devices SET status = $1, updated_at = NOW() WHERE device_code = $2`, [status, deviceCode]);
        res.json({ success: true, message: `تم تحديث حالة الجهاز إلى ${status === 'active' ? 'مفعل' : 'محظور'}` });
    } catch (err) {
        res.status(500).json({ error: err.message });
    }
});

// حذف جهاز من القائمة
app.delete('/api/super-admin/devices/:deviceCode', isSuperAdmin, async (req, res) => {
    try {
        const { deviceCode } = req.params;
        await pool.query(`DELETE FROM registered_devices WHERE device_code = $1`, [deviceCode]);
        res.json({ success: true, message: 'تم حذف الجهاز من السجل' });
    } catch (err) {
        res.status(500).json({ error: err.message });
    }
});

// نبض الجهاز وتسجيل إحداثيات GPS (Heartbeat / Ping)
app.post('/api/device/ping', async (req, res) => {
    try {
        const {
            deviceCode, deviceName, clientName, licenseKey,
            motherboardSerial, motherboardModel,
            lat, lon, city, country, ip
        } = req.body;

        if (!deviceCode || !String(deviceCode).startsWith('ASCS-') || !licenseKey) {
            return res.status(400).json({ error: 'بيانات الجهاز غير صالحة' });
        }
        const licenseCheck = verifyLicenseKey(deviceCode, licenseKey);
        if (!licenseCheck.valid) {
            return res.status(403).json({ error: 'ترخيص الجهاز غير صالح' });
        }

        const clientIp = req.socket.remoteAddress || 'unknown';
        const latitude = (typeof lat === 'number' && Number.isFinite(lat) && lat >= -90 && lat <= 90) ? lat : null;
        const longitude = (typeof lon === 'number' && Number.isFinite(lon) && lon >= -180 && lon <= 180) ? lon : null;
        const cityStr = String(city || '').trim().slice(0, 120) || null;
        const countryStr = String(country || '').trim().slice(0, 120) || null;

        // تحديث أو إنشاء سجل الجهاز مع إحداثيات GPS
        await pool.query(`
            INSERT INTO registered_devices (
                device_code, device_name, client_name, license_key,
                ip_address, latitude, longitude, city, country,
                motherboard_serial, motherboard_model, last_seen, updated_at
            ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, NOW(), NOW())
            ON CONFLICT (device_code) DO UPDATE SET
                device_name = COALESCE(NULLIF(EXCLUDED.device_name, ''), registered_devices.device_name),
                client_name = COALESCE(NULLIF(EXCLUDED.client_name, ''), registered_devices.client_name),
                license_key = COALESCE(NULLIF(EXCLUDED.license_key, ''), registered_devices.license_key),
                ip_address = EXCLUDED.ip_address,
                latitude = EXCLUDED.latitude,
                longitude = EXCLUDED.longitude,
                city = EXCLUDED.city,
                country = EXCLUDED.country,
                motherboard_serial = COALESCE(NULLIF(EXCLUDED.motherboard_serial, ''), registered_devices.motherboard_serial),
                motherboard_model = COALESCE(NULLIF(EXCLUDED.motherboard_model, ''), registered_devices.motherboard_model),
                last_seen = NOW(),
                updated_at = NOW()
        `, [
            deviceCode, deviceName || 'جهاز POS', clientName || 'كافيه فرع رئيسي', licenseKey || '',
            clientIp, latitude, longitude, cityStr, countryStr,
            motherboardSerial || '', motherboardModel || ''
        ]);

        const check = await pool.query(`SELECT status FROM registered_devices WHERE device_code = $1`, [deviceCode]);
        const devStatus = check.rows[0]?.status || 'active';

        res.json({
            success: true,
            status: devStatus,
            isBlocked: devStatus === 'blocked'
        });
    } catch (err) {
        console.error('Device heartbeat error:', err);
        res.status(500).json({ error: 'خطأ داخلي أثناء تسجيل الجهاز' });
    }
});

app.post('/api/logout', async (req, res) => {
    const sessionId = req.headers['x-session-id'];
    if (sessionId) await deleteSession(pool, tokenSessions, sessionId).catch(() => {});
    req.session.destroy(() => {
        res.clearCookie('connect.sid');
        res.json({ success: true });
    });
});

app.get('/logout', (_req, res) => res.redirect('/login'));
app.post('/logout', (req, res) => {
    req.session.destroy(() => {
        res.clearCookie('connect.sid');
        res.redirect('/login');
    });
});

// معلومات المستخدم الحالي
app.get('/api/me', isAuthenticated, async (req, res) => {
    try {
        const u = await pool.query(`
            SELECT u.id, u.username, u.role, u.phone, u.email, u.tenant_id, u.permissions, t.name as tenant_name
            FROM users u
            LEFT JOIN tenants t ON u.tenant_id = t.id
            WHERE u.username = $1
        `, [req.session.user]);

        if (u.rows.length === 0) return res.status(401).json({ error: 'المستخدم غير موجود' });

        const user = u.rows[0];
        const isSuper = user.role === 'super_admin';
        const permissions = normalizePermissions(user.permissions, user.role);
        res.json({
            username: user.username,
            role: user.role,
            tenantId: isSuper ? req.tenantId : user.tenant_id,
            tenantName: user.tenant_name,
            isSuperAdmin: isSuper,
            isAdmin: user.role === 'admin' || isSuper,
            permissions,
        });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في جلب بيانات المستخدم' });
    }
});

// ---------------- إدارة الفروع والكافيهات (Multi-Tenancy) للسوبر أدمن ----------------

// عرض الفروع (مع Pagination)
app.get('/api/tenants', isAuthenticated, async (req, res) => {
    try {
        const pagination = parsePagination(req.query, 50, 100);
        if (req.session.role === 'super_admin') {
            const countQ = await pool.query('SELECT COUNT(*)::int as total FROM tenants');
            const total = countQ.rows[0]?.total || 0;
            const tenants = await pool.query(`
                SELECT t.*, 
                       (SELECT COUNT(*) FROM users u WHERE u.tenant_id = t.id) as users_count,
                       (SELECT COUNT(*) FROM products p WHERE p.tenant_id = t.id) as products_count,
                       (SELECT COUNT(*) FROM orders o WHERE o.tenant_id = t.id) as orders_count
                FROM tenants t
                ORDER BY t.id ASC
                LIMIT $1 OFFSET $2
            `, [pagination.limit, pagination.offset]);
            return sendPaginatedArray(res, req, tenants.rows.map(({ kitchen_printer_key, ...tenant }) => tenant), total, pagination);
        }
        // الأدمن العادي يرى الفرع الخاص به فقط
        const myTenant = await pool.query('SELECT * FROM tenants WHERE id = $1', [req.tenantId]);
        return sendPaginatedArray(res, req, myTenant.rows.map(({ kitchen_printer_key, ...tenant }) => tenant), myTenant.rows.length, { page: 1, limit: 1 });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في جلب قائمة الفروع' });
    }
});

// إضافة فرع جديد (سوبر أدمن فقط)
app.post('/api/tenants', isAuthenticated, isSuperAdmin, async (req, res) => {
    try {
        const { name, code, phone, address, taxRate, copyProducts } = req.body;
        if (!name || !code) {
            return res.status(400).json({ error: 'اسم الفرع وكوده مطلوبان' });
        }

        const existing = await pool.query('SELECT id FROM tenants WHERE code = $1', [code.trim()]);
        if (existing.rows.length > 0) {
            return res.status(400).json({ error: 'كود الفرع مستخدم مسبقاً' });
        }

        const insertResult = await pool.query(`
            INSERT INTO tenants (name, code, phone, address, tax_rate)
            VALUES ($1, $2, $3, $4, $5)
            RETURNING *
        `, [name.trim(), code.trim(), phone || '', address || '', parseFloat(taxRate) || 0.10]);

        const newTenant = insertResult.rows[0];

        // نسخ قائمة المشروبات الافتراضية إلى الفرع الجديد تلقائياً
        if (copyProducts !== false) {
            for (const p of initialProducts) {
                await pool.query(`
                    INSERT INTO products (product_code, tenant_id, name, price, cost_price, category, stock, image_url)
                    VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
                    ON CONFLICT (tenant_id, product_code) DO NOTHING
                `, [p.id, newTenant.id, p.name, p.price, p.cost_price || 0, p.category, p.stock, p.image_url || null]);
            }
        }

        res.json({ success: true, message: 'تم إنشاء الفرع بنجاح', tenant: (({ kitchen_printer_key, ...safeTenant }) => safeTenant)(newTenant) });
    } catch (err) {
        console.error('Error adding branch:', err);
        res.status(500).json({ error: 'خطأ في إضافة الفرع' });
    }
});

// تعديل بيانات فرع (سوبر أدمن فقط)
app.put('/api/tenants/:id', isAuthenticated, isSuperAdmin, async (req, res) => {
    try {
        const tenantId = parsePositiveInt(req.params.id);
        if (!tenantId) return res.status(400).json({ error: 'رقم الفرع غير صحيح' });
        const { name, phone, address, taxRate } = req.body;

        await pool.query(`
            UPDATE tenants
            SET name = COALESCE($1, name),
                phone = COALESCE($2, phone),
                address = COALESCE($3, address),
                tax_rate = COALESCE($4, tax_rate)
            WHERE id = $5
        `, [name, phone, address, taxRate !== undefined ? parseFloat(taxRate) : null, tenantId]);

        res.json({ success: true, message: 'تم تحديث بيانات الفرع بنجاح' });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في تحديث بيانات الفرع' });
    }
});

// حذف فرع (سوبر أدمن فقط - لا يمكن حذف الفرع الرئيسي)
app.delete('/api/tenants/:id', isAuthenticated, isSuperAdmin, async (req, res) => {
    try {
        const tenantId = parsePositiveInt(req.params.id);
        if (!tenantId) return res.status(400).json({ error: 'رقم الفرع غير صحيح' });
        if (tenantId === 1) {
            return res.status(400).json({ error: 'لا يمكن حذف الفرع الرئيسي الافتراضي للنظام' });
        }

        await pool.query('DELETE FROM tenants WHERE id = $1', [tenantId]);
        res.json({ success: true, message: 'تم حذف الفرع وجميع بياناته بنجاح' });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في حذف الفرع' });
    }
});

// تبديل الفرع النشط في الجلسة للسوبر أدمن
app.post('/api/tenants/switch', isAuthenticated, isSuperAdmin, async (req, res) => {
    try {
        const tenantId = parsePositiveInt(req.body?.tenantId);
        if (!tenantId) return res.status(400).json({ error: 'رقم الفرع غير صحيح' });
        const tenant = await pool.query('SELECT * FROM tenants WHERE id = $1', [tenantId]);
        if (tenant.rows.length === 0) {
            return res.status(404).json({ error: 'الفرع المطلوب غير موجود' });
        }
        req.session.activeTenantId = tenantId;
        const sessionId = req.headers['x-session-id'];
        if (sessionId) await updateSessionTenant(pool, tokenSessions, sessionId, tenantId).catch(() => {});
        const { kitchen_printer_key, ...safeTenant } = tenant.rows[0];
        res.json({ success: true, activeTenant: safeTenant });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في تبديل الفرع' });
    }
});

// ---------------- إدارة المستخدمين والكاشير (Users & Cashiers Control) ----------------

// جلب المستخدمين (السوبر أدمن يرى الجميع أو يفلتر، والأدمن يرى فرعه فقط) مع Pagination
app.get('/api/users', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const pagination = parsePagination(req.query, 50, 100);
        const conditions = [];
        const params = [];

        if (req.session.role !== 'super_admin') {
            conditions.push(`u.tenant_id = $${params.length + 1}`);
            params.push(req.tenantId);
        } else if (req.query.tenant_id !== undefined && req.query.tenant_id !== '') {
            const filterTenantId = parsePositiveInt(req.query.tenant_id);
            if (!filterTenantId) return res.status(400).json({ error: 'معرف الفرع غير صالح' });
            conditions.push(`u.tenant_id = $${params.length + 1}`);
            params.push(filterTenantId);
        }

        if (req.query.role) {
            const allowedRoles = ['super_admin', 'admin', 'cashier', 'employee'];
            const roleVal = String(req.query.role).trim();
            if (!allowedRoles.includes(roleVal)) {
                return res.status(400).json({ error: 'الدور الوظيفي غير صالح' });
            }
            conditions.push(`u.role = $${params.length + 1}`);
            params.push(roleVal);
        }

        const whereClause = conditions.length > 0 ? ' WHERE ' + conditions.join(' AND ') : '';

        const countRes = await pool.query(
            `SELECT COUNT(*)::int as total FROM users u${whereClause}`,
            params
        );
        const total = countRes.rows[0]?.total || 0;

        const dataParams = [...params, pagination.limit, pagination.offset];
        const query = `
            SELECT u.id, u.username, u.role, u.phone, u.email, u.tenant_id, u.is_active, u.permissions, t.name as tenant_name
            FROM users u
            LEFT JOIN tenants t ON u.tenant_id = t.id
            ${whereClause}
            ORDER BY u.id ASC
            LIMIT $${params.length + 1} OFFSET $${params.length + 2}
        `;
        const users = await pool.query(query, dataParams);
        const mappedUsers = users.rows.map((u) => ({
            ...u,
            permissions: normalizePermissions(u.permissions, u.role),
        }));
        return sendPaginatedArray(res, req, mappedUsers, total, pagination);
    } catch (err) {
        res.status(500).json({ error: 'خطأ في جلب المستخدمين' });
    }
});

// تفعيل أو تعطيل حساب مستخدم (أدمن أو كاشير)
app.put('/api/users/:username/status', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const { username } = req.params;
        const isActive = typeof req.body?.isActive === 'boolean' ? req.body.isActive : req.body?.is_active;

        if (typeof isActive !== 'boolean') {
            return res.status(400).json({ error: 'يجب تحديد حالة الحساب (مفعل أو معطل)' });
        }

        const targetCheck = await pool.query('SELECT * FROM users WHERE username = $1', [username]);
        if (targetCheck.rows.length === 0) {
            return res.status(404).json({ error: 'المستخدم غير موجود' });
        }
        const target = targetCheck.rows[0];
        if (target.role === 'super_admin') {
            return res.status(400).json({ error: 'لا يمكن تعطيل حساب السوبر أدمن' });
        }
        if (username === req.session.user && !isActive) {
            return res.status(400).json({ error: 'لا يمكنك تعطيل حسابك الحالي المسجل به' });
        }

        // الأدمن العادي يمكنه فقط تفعيل/تعطيل كاشير في فرعه
        if (req.session.role !== 'super_admin') {
            if (target.tenant_id !== req.tenantId || target.role !== 'cashier') {
                return res.status(403).json({ error: 'ليس لديك صلاحية لتعديل حالة هذا الحساب' });
            }
        }

        await pool.query('UPDATE users SET is_active = $1 WHERE username = $2', [isActive, username]);
        if (!isActive) await revokeUserSessions(pool, tokenSessions, username).catch(() => {});
        res.json({
            success: true,
            message: isActive ? `تم تفعيل حساب "${username}" بنجاح` : `تم تعطيل حساب "${username}" بنجاح`,
            isActive
        });
    } catch (err) {
        console.error('Error toggling account status:', err);
        res.status(500).json({ error: 'خطأ في تعديل حالة تفعيل الحساب' });
    }
});

// جلب وتحديث إعدادات الضريبة للفرع الحالي (يستخدمه الكاشير والمنيو الإلكتروني)
app.get('/api/tenant/tax-settings', isAuthenticated, async (req, res) => {
    try {
        const q = await pool.query(
            'SELECT COALESCE(tax_enabled, TRUE) as "taxEnabled", COALESCE(tax_rate, 0.10)::float as "taxRate" FROM tenants WHERE id = $1',
            [req.tenantId]
        );
        const row = q.rows[0] || { taxEnabled: true, taxRate: 0.10 };
        res.json({ success: true, taxEnabled: row.taxEnabled !== false, taxRate: Number(row.taxRate) || 0.10 });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في جلب إعدادات الضريبة' });
    }
});

app.put('/api/tenant/tax-settings', isAuthenticated, async (req, res) => {
    try {
        const rawEnabled = req.body?.taxEnabled ?? req.body?.tax_enabled;
        const rawRate = req.body?.taxRate ?? req.body?.tax_rate;
        const taxEnabled = typeof rawEnabled === 'boolean' ? rawEnabled : null;
        const taxRate = rawRate !== undefined && rawRate !== null && !isNaN(Number(rawRate))
            ? Math.max(0, Math.min(1, Number(rawRate)))
            : null;

        const q = await pool.query(`
            UPDATE tenants
            SET tax_enabled = COALESCE($1, tax_enabled),
                tax_rate = COALESCE($2, tax_rate)
            WHERE id = $3
            RETURNING COALESCE(tax_enabled, TRUE) as "taxEnabled", COALESCE(tax_rate, 0.10)::float as "taxRate"
        `, [taxEnabled, taxRate, req.tenantId]);
        const row = q.rows[0] || { taxEnabled: true, taxRate: 0.10 };
        res.json({ success: true, taxEnabled: row.taxEnabled !== false, taxRate: Number(row.taxRate) || 0.10 });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في تحديث إعدادات الضريبة' });
    }
});

// جلب وتحديث إعدادات المطبخ (شاشة المطبخ / ماكينة الطباعة + ربط الطابعة المباشرة) للأدمن
app.get('/api/tenant/kitchen-settings', isAuthenticated, isAdmin, async (req, res) => {
    try {
        let q = await pool.query(
            `SELECT COALESCE(kitchen_screen_enabled, TRUE) as "kitchenScreenEnabled",
                    COALESCE(kitchen_printer_enabled, FALSE) as "kitchenPrinterEnabled",
                    COALESCE(kitchen_print_mode, 'browser') as "kitchenPrintMode",
                    COALESCE(kitchen_printer_type, 'network') as "kitchenPrinterType",
                    COALESCE(kitchen_printer_target, '') as "kitchenPrinterTarget",
                    COALESCE(kitchen_printer_key, '') as "kitchenPrinterKey",
                    kitchen_printer_last_seen as "kitchenPrinterLastSeen"
             FROM tenants WHERE id = $1`,
            [req.tenantId]
        );
        let row = q.rows[0] || {
            kitchenScreenEnabled: true,
            kitchenPrinterEnabled: false,
            kitchenPrintMode: 'browser',
            kitchenPrinterType: 'network',
            kitchenPrinterTarget: '',
            kitchenPrinterKey: '',
            kitchenPrinterLastSeen: null,
        };
        if (q.rows.length > 0 && !row.kitchenPrinterKey) {
            const newKey = generatePrintKey();
            const upd = await pool.query(
                `UPDATE tenants SET kitchen_printer_key = $1 WHERE id = $2 RETURNING kitchen_printer_key as "kitchenPrinterKey"`,
                [newKey, req.tenantId]
            );
            row.kitchenPrinterKey = upd.rows[0]?.kitchenPrinterKey || newKey;
        }
        res.json({
            success: true,
            kitchenScreenEnabled: row.kitchenScreenEnabled !== false,
            kitchenPrinterEnabled: row.kitchenPrinterEnabled === true,
            kitchenPrintMode: row.kitchenPrintMode || 'browser',
            kitchenPrinterType: row.kitchenPrinterType || 'network',
            kitchenPrinterTarget: row.kitchenPrinterTarget || '',
            kitchenPrinterKeySet: Boolean(row.kitchenPrinterKey),
            kitchenPrinterLastSeen: row.kitchenPrinterLastSeen || null,
            bridgeConnected: isBridgeConnected(row.kitchenPrinterLastSeen),
        });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في جلب إعدادات المطبخ' });
    }
});

app.put('/api/tenant/kitchen-settings', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const parsed = normalizeKitchenSettingsInput(req.body);
        if (!parsed.ok) {
            return res.status(400).json({ error: parsed.error });
        }
        const fallbackKey = generatePrintKey();
        const q = await pool.query(
            `UPDATE tenants
             SET kitchen_screen_enabled = COALESCE($1, kitchen_screen_enabled),
                 kitchen_printer_enabled = COALESCE($2, kitchen_printer_enabled),
                 kitchen_print_mode = COALESCE($3, kitchen_print_mode),
                 kitchen_printer_type = COALESCE($4, kitchen_printer_type),
                 kitchen_printer_target = COALESCE($5, kitchen_printer_target),
                 kitchen_printer_key = COALESCE(NULLIF(kitchen_printer_key, ''), $6)
             WHERE id = $7
             RETURNING COALESCE(kitchen_screen_enabled, TRUE) as "kitchenScreenEnabled",
                       COALESCE(kitchen_printer_enabled, FALSE) as "kitchenPrinterEnabled",
                       COALESCE(kitchen_print_mode, 'browser') as "kitchenPrintMode",
                       COALESCE(kitchen_printer_type, 'network') as "kitchenPrinterType",
                       COALESCE(kitchen_printer_target, '') as "kitchenPrinterTarget",
                       COALESCE(kitchen_printer_key, '') as "kitchenPrinterKey",
                       kitchen_printer_last_seen as "kitchenPrinterLastSeen"`,
            [
                parsed.screenEnabled,
                parsed.printerEnabled,
                parsed.printMode,
                parsed.printerType,
                parsed.printerTarget,
                fallbackKey,
                req.tenantId,
            ]
        );
        const row = q.rows[0] || {
            kitchenScreenEnabled: true,
            kitchenPrinterEnabled: false,
            kitchenPrintMode: 'browser',
            kitchenPrinterType: 'network',
            kitchenPrinterTarget: '',
            kitchenPrinterKey: fallbackKey,
            kitchenPrinterLastSeen: null,
        };
        res.json({
            success: true,
            kitchenScreenEnabled: row.kitchenScreenEnabled !== false,
            kitchenPrinterEnabled: row.kitchenPrinterEnabled === true,
            kitchenPrintMode: row.kitchenPrintMode || 'browser',
            kitchenPrinterType: row.kitchenPrinterType || 'network',
            kitchenPrinterTarget: row.kitchenPrinterTarget || '',
            kitchenPrinterKeySet: Boolean(row.kitchenPrinterKey),
            kitchenPrinterLastSeen: row.kitchenPrinterLastSeen || null,
            bridgeConnected: isBridgeConnected(row.kitchenPrinterLastSeen),
        });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في تحديث إعدادات المطبخ' });
    }
});

// تجديد مفتاح ربط وكيل الطباعة المباشرة
app.post('/api/tenant/kitchen-printer/rotate-key', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const newKey = generatePrintKey();
        await pool.query(`UPDATE tenants SET kitchen_printer_key = $1 WHERE id = $2`, [newKey, req.tenantId]);
        res.json({ success: true, kitchenPrinterKey: newKey });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في تجديد مفتاح الطابعة' });
    }
});

// إرسال تذكرة اختبار لطابور الطابعة المباشرة
app.post('/api/tenant/kitchen-printer/test', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const tRes = await pool.query(
            `SELECT name, kitchen_printer_last_seen FROM tenants WHERE id = $1`,
            [req.tenantId]
        );
        const tenantRow = tRes.rows[0];
        if (!tenantRow) return res.status(404).json({ error: 'الفرع غير موجود' });

        const job = await enqueueKitchenPrintJobIfEnabled(pool, {
            tenantId: req.tenantId,
            orderId: null,
            ticketPayload: buildTestKitchenPayload(tenantRow.name || 'ASCS Cafe'),
            force: true,
        });
        res.json({
            success: true,
            jobId: job?.id || null,
            bridgeConnected: isBridgeConnected(tenantRow.kitchen_printer_last_seen),
            message: isBridgeConnected(tenantRow.kitchen_printer_last_seen)
                ? 'تم إرسال تذكرة الاختبار للطابعة الآن!'
                : 'تمت إضافة تذكرة الاختبار للطابور (شغّل وكيل الطباعة على جهاز الكاشير لاستلامها فوراً).',
        });
    } catch (err) {
        res.status(500).json({ error: 'تعذر إرسال تذكرة الاختبار' });
    }
});

// تنزيل ملف تشغيل وكيل الطباعة الجاهز للويندوز بمفتاح الفرع ورابط السيرفر
app.get('/api/tenant/kitchen-printer/download-agent', isAuthenticated, isAdmin, async (req, res) => {
    try {
        let q = await pool.query(
            `SELECT COALESCE(kitchen_printer_key, '') as key, COALESCE(name, 'ASCS Cafe') as name FROM tenants WHERE id = $1`,
            [req.tenantId]
        );
        let printKey = q.rows[0]?.key || '';
        if (!printKey) {
            printKey = generatePrintKey();
            await pool.query(`UPDATE tenants SET kitchen_printer_key = $1 WHERE id = $2`, [printKey, req.tenantId]);
        }

        const agentPath = path.join(__dirname, '..', 'PrintAgent', 'kitchen-print-agent.mjs');
        if (!fs.existsSync(agentPath)) {
            return res.status(404).json({ error: 'ملف وكيل الطباعة غير موجود على السيرفر' });
        }
        const agentSource = fs.readFileSync(agentPath, 'utf8');
        if (String(req.query.file || '').toLowerCase() === 'mjs') {
            res.setHeader('Content-Disposition', 'attachment; filename="kitchen-print-agent.mjs"');
            return res.type('text/javascript').send(agentSource);
        }

        const proto = String(req.headers['x-forwarded-proto'] || req.protocol || 'http').split(',')[0].trim();
        const host = String(req.headers['x-forwarded-host'] || req.get('host') || 'localhost:3000').split(',')[0].trim();
        const serverUrl = `${proto}://${host}`;
        const configJson = JSON.stringify({
            serverUrl,
            printKey,
            pollIntervalMs: 2000,
            overridePrinterType: '',
            overridePrinterTarget: '',
        }, null, 2);

        const agentB64 = Buffer.from(agentSource, 'utf8').toString('base64');
        const configB64 = Buffer.from(configJson, 'utf8').toString('base64');

        const batContent = [
            '@echo off',
            'chcp 65001 >nul',
            'setlocal',
            'title ASCS Cafe - Kitchen Direct Print Agent',
            'set "AGENT_DIR=%LOCALAPPDATA%\\ASCS-KitchenPrint"',
            'if not exist "%AGENT_DIR%" mkdir "%AGENT_DIR%"',
            'where node >nul 2>nul',
            'if errorlevel 1 (',
            '  echo [ERROR] Node.js is not installed on this PC.',
            '  echo Please install Node.js LTS from https://nodejs.org then run this file again.',
            '  pause',
            '  exit /b 1',
            ')',
            `powershell -NoProfile -Command "[IO.File]::WriteAllText('%AGENT_DIR%\\kitchen-print-agent.mjs', [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('${agentB64}')))"`,
            `powershell -NoProfile -Command "[IO.File]::WriteAllText('%AGENT_DIR%\\print-agent.config.json', [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('${configB64}')))"`,
            'echo Starting ASCS Kitchen Print Agent...',
            `echo Server: ${serverUrl}`,
            'cd /d "%AGENT_DIR%"',
            'node kitchen-print-agent.mjs',
            'pause',
        ].join('\r\n');

        res.setHeader('Content-Disposition', 'attachment; filename="ASCS-Kitchen-PrintAgent.bat"');
        res.type('application/x-bat').send(batContent);
    } catch (err) {
        console.error('Error generating agent download:', err);
        res.status(500).json({ error: 'تعذر تجهيز ملف وكيل الطباعة' });
    }
});

// إضافة كاشير سريع للفرع الحالي (مخصص للأدمن بعد تسجيل الدخول)
app.post('/api/cashier/add', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const username = String(req.body.username || '').trim();
        const password = String(req.body.password || '');

        if (!username || !password) {
            return res.status(400).json({ error: 'اسم مستخدم الكاشير وكلمة المرور مطلوبان' });
        }

        const existing = await pool.query('SELECT id FROM users WHERE username = $1', [username]);
        if (existing.rows.length > 0) {
            return res.status(400).json({ error: 'اسم المستخدم مسجل مسبقاً' });
        }

        let phone = null;
        if (req.body.phone && String(req.body.phone).trim()) {
            phone = normalizePhone(req.body.phone);
            if (!phone) return res.status(400).json({ error: 'رقم الموبايل غير صحيح (مثال: 01012345678)' });
            const pCheck = await pool.query('SELECT id FROM users WHERE phone = $1', [phone]);
            if (pCheck.rows.length > 0) return res.status(400).json({ error: 'رقم الموبايل مستخدم لحساب آخر' });
        }

        const hashedPassword = await bcrypt.hash(password, 10);
        const targetTenant = req.tenantId || 1;
        const permissions = normalizePermissions(req.body.permissions, 'cashier');

        await pool.query(`
            INSERT INTO users (username, password, role, tenant_id, phone, is_active, permissions)
            VALUES ($1, $2, 'cashier', $3, $4, TRUE, $5)
        `, [username, hashedPassword, targetTenant, phone, JSON.stringify(permissions)]);

        res.json({
            success: true,
            message: `تم إضافة الكاشير "${username}" بنجاح، ويمكنه تسجيل الدخول فوراً!`
        });
    } catch (err) {
        console.error('Error adding cashier:', err);
        res.status(500).json({ error: 'حدث خطأ أثناء إضافة الكاشير' });
    }
});

// إضافة مستخدم جديد (كاشير أو أدمن)
app.post('/api/users', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const username = String(req.body.username || '').trim();
        const password = String(req.body.password || '');
        let role = String(req.body.role || 'cashier');
        let targetTenantId = req.tenantId;

        if (!username || !password) {
            return res.status(400).json({ error: 'اسم المستخدم وكلمة المرور مطلوبين' });
        }

        // توحيد اسم الدور: employee = cashier
        if (role === 'employee') role = 'cashier';

        // الأدمن العادي يمكنه إضافة كاشير أو أدمن لفرعه فقط، بينما السوبر أدمن يمكنه التحديد بحرية
        if (req.session.role === 'super_admin') {
            if (req.body.tenant_id) targetTenantId = parseInt(req.body.tenant_id, 10);
            if (req.body.role === 'super_admin') role = 'super_admin';
        } else {
            // الأدمن العادي لا يمكنه إنشاء سوبر أدمن
            if (role === 'super_admin') role = 'admin';
        }

        const existing = await pool.query('SELECT id FROM users WHERE username = $1', [username]);
        if (existing.rows.length > 0) {
            return res.status(400).json({ error: 'اسم المستخدم موجود بالفعل' });
        }

        let phone = null;
        if (req.body.phone && String(req.body.phone).trim()) {
            phone = normalizePhone(req.body.phone);
            if (!phone) return res.status(400).json({ error: 'رقم الموبايل غير صحيح (مثال: 01012345678)' });
            const pCheck = await pool.query('SELECT id FROM users WHERE phone = $1', [phone]);
            if (pCheck.rows.length > 0) return res.status(400).json({ error: 'رقم الموبايل مستخدم لحساب آخر' });
        }

        const emailInput = normalizeEmail(req.body.email);
        if (!emailInput.ok) return res.status(400).json({ error: 'البريد الإلكتروني غير صالح' });

        const hashedPassword = await bcrypt.hash(password, 10);
        await pool.query(`
            INSERT INTO users (username, password, role, tenant_id, phone, email)
            VALUES ($1, $2, $3, $4, $5, $6)
        `, [username, hashedPassword, role, targetTenantId, phone, emailInput.value]);

        res.json({ success: true, message: 'تم إضافة المستخدم بنجاح' });
    } catch (err) {
        console.error('Error creating account:', err);
        res.status(500).json({ error: 'حدث خطأ أثناء إنشاء الحساب' });
    }
});

// تعديل صلاحية مستخدم (أدمن / كاشير / سوبر أدمن)
app.put('/api/users/:username/role', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const { username } = req.params;
        const targetQ = await pool.query('SELECT id, role, tenant_id FROM users WHERE username = $1', [username]);
        const target = targetQ.rows[0];
        if (!target) return res.status(404).json({ error: 'المستخدم غير موجود' });
        if (req.session.role !== 'super_admin' && Number(target.tenant_id) !== Number(req.tenantId)) {
            return res.status(403).json({ error: 'ليس لديك صلاحية لتعديل مستخدم في فرع آخر' });
        }
        let { role } = req.body;
        if (role === 'employee') role = 'cashier';

        if (!['super_admin', 'admin', 'cashier'].includes(role)) {
            return res.status(400).json({ error: 'الصلاحية غير صحيحة' });
        }

        if (target.role === 'super_admin' && role !== 'super_admin') {
            return res.status(400).json({ error: 'لا يمكن إلغاء صلاحية السوبر أدمن عن الحساب' });
        }

        // فقط السوبر أدمن يمكنه منح صلاحية سوبر أدمن
        if (role === 'super_admin' && req.session.role !== 'super_admin') {
            return res.status(403).json({ error: 'صلاحية سوبر أدمن يمنحها السوبر أدمن فقط' });
        }

        await pool.query('UPDATE users SET role = $1 WHERE username = $2', [role, username]);
        res.json({ success: true, message: 'تم تحديث الصلاحية بنجاح' });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في تحديث الصلاحية' });
    }
});

// تعديل الصلاحيات التفصيلية للمستخدم (أدمن أو سوبر أدمن)
app.put('/api/users/:username/permissions', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const { username } = req.params;
        const targetCheck = await pool.query('SELECT id, role, tenant_id FROM users WHERE username = $1', [username]);
        if (targetCheck.rows.length === 0) {
            return res.status(404).json({ error: 'المستخدم غير موجود' });
        }
        const target = targetCheck.rows[0];
        if (req.session.role !== 'super_admin' && target.tenant_id !== req.tenantId) {
            return res.status(403).json({ error: 'ليس لديك صلاحية لتعديل مستخدم في فرع آخر' });
        }
        const normalized = normalizePermissions(req.body?.permissions ?? req.body, target.role);
        await pool.query('UPDATE users SET permissions = $1 WHERE id = $2', [JSON.stringify(normalized), target.id]);
        for (const sess of tokenSessions.values()) {
            if (sess.user === username) sess.permissions = normalized;
        }
        res.json({ success: true, permissions: normalized });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في تحديث صلاحيات المستخدم' });
    }
});

// نقل مستخدم أو كاشير إلى فرع آخر (للسوبر أدمن)
app.put('/api/users/:username/tenant', isAuthenticated, isSuperAdmin, async (req, res) => {
    try {
        const { username } = req.params;
        const tenantId = parseInt(req.body.tenant_id, 10);

        const tCheck = await pool.query('SELECT id FROM tenants WHERE id = $1', [tenantId]);
        if (tCheck.rows.length === 0) return res.status(404).json({ error: 'الفرع غير موجود' });

        await pool.query('UPDATE users SET tenant_id = $1 WHERE username = $2', [tenantId, username]);
        res.json({ success: true, message: 'تم نقل المستخدم إلى الفرع الجديد بنجاح' });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في نقل المستخدم للفرع' });
    }
});

// تعديل بيانات الدخول (اسم المستخدم و/أو كلمة المرور) لأي مستخدم بواسطة السوبر أدمن
app.put('/api/users/:username/credentials', isAuthenticated, isSuperAdmin, async (req, res) => {
    try {
        const { username } = req.params;
        const emailProvided = Object.prototype.hasOwnProperty.call(req.body || {}, 'email');
        const emailInput = emailProvided ? normalizeEmail(req.body.email) : { ok: true, value: null };
        if (!emailInput.ok) return res.status(400).json({ error: 'البريد الإلكتروني غير صالح' });
        const newUsername = String(req.body.newUsername || req.body.username || '').trim();
        const newPassword = String(req.body.newPassword || req.body.password || '').trim();

        const userQ = await pool.query('SELECT * FROM users WHERE username = $1', [username]);
        if (userQ.rows.length === 0) {
            return res.status(404).json({ error: 'المستخدم غير موجود بالنظام' });
        }
        const user = userQ.rows[0];

        let targetUsername = user.username;
        if (newUsername && newUsername !== user.username) {
            if (newUsername.length < 3) {
                return res.status(400).json({ error: 'اسم المستخدم الجديد يجب أن يتكون من 3 أحرف على الأقل' });
            }
            const exists = await pool.query('SELECT id FROM users WHERE LOWER(username) = LOWER($1) AND id != $2', [newUsername, user.id]);
            if (exists.rows.length > 0) {
                return res.status(400).json({ error: 'اسم المستخدم الجديد مستخدم بالفعل لمستخدم آخر' });
            }
            targetUsername = newUsername;
        }

        let hashedPassword = null;
        if (newPassword) {
            if (newPassword.length < 6) {
                return res.status(400).json({ error: 'كلمة المرور الجديدة يجب أن لا تقل عن 6 أحرف' });
            }
            hashedPassword = await bcrypt.hash(newPassword, 10);
        }

        if (targetUsername === user.username && !hashedPassword && !emailProvided) {
            return res.status(400).json({ error: 'لم يتم إدخال اسم مستخدم جديد أو كلمة مرور جديدة لتحديثها' });
        }

        if (hashedPassword && targetUsername !== user.username) {
            await pool.query('UPDATE users SET username = $1, password = $2 WHERE id = $3', [targetUsername, hashedPassword, user.id]);
            await pool.query('UPDATE reset_codes SET username = $1 WHERE username = $2', [targetUsername, user.username]);
        } else if (hashedPassword) {
            await pool.query('UPDATE users SET password = $1 WHERE id = $2', [hashedPassword, user.id]);
        } else {
            await pool.query('UPDATE users SET username = $1 WHERE id = $2', [targetUsername, user.id]);
            await pool.query('UPDATE reset_codes SET username = $1 WHERE username = $2', [targetUsername, user.username]);
        }

        if (emailProvided) await pool.query('UPDATE users SET email = $1 WHERE id = $2', [emailInput.value, user.id]);
        if (targetUsername !== user.username) {
            await pool.query('UPDATE user_sessions SET username = $1 WHERE username = $2', [targetUsername, user.username]);
            for (const cachedSession of tokenSessions.values()) {
                if (cachedSession?.user === user.username) cachedSession.user = targetUsername;
            }
        }

        // Keep the current session valid when its username changes or password is updated.
        if (user.username === req.session.user) {
            req.session.user = targetUsername;
        }

        res.json({
            success: true,
            message: `تم تحديث بيانات الدخول للمستخدم ${targetUsername} بنجاح`,
            updatedUsername: targetUsername
        });
    } catch (err) {
        console.error('Error updating user:', err);
        res.status(500).json({ error: 'حدث خطأ أثناء تعديل بيانات المستخدم' });
    }
});

// تغيير كلمة مرور مستخدم أو كاشير (حصرياً للسوبر أدمن)
app.put('/api/users/:username/password', isAuthenticated, async (req, res) => {
    try {
        const { username } = req.params;
        const { newPassword } = req.body;

        if (!newPassword || newPassword.length < 6) {
            return res.status(400).json({ error: 'كلمة المرور يجب أن لا تقل عن 6 أحرف' });
        }

        // فقط السوبر أدمن يتحكم في كلمات مرور المستخدمين
        if (req.session.role !== 'super_admin') {
            return res.status(403).json({ error: 'عذراً، تغيير وتعيين كلمات المرور للمستخدمين مخصص حصرياً للسوبر أدمن' });
        }

        const hashedPassword = await bcrypt.hash(newPassword, 10);
        await pool.query('UPDATE users SET password = $1 WHERE username = $2', [hashedPassword, username]);
        res.json({ success: true, message: `تم تحديث كلمة المرور للمستخدم ${username} بنجاح` });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في تحديث كلمة المرور' });
    }
});

// تعديل أو مسح رقم الهاتف
app.put('/api/users/:username/phone', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const { username } = req.params;
        const targetQ = await pool.query('SELECT id, tenant_id FROM users WHERE username = $1', [username]);
        const target = targetQ.rows[0];
        if (!target) return res.status(404).json({ error: 'المستخدم غير موجود' });
        if (req.session.role !== 'super_admin' && Number(target.tenant_id) !== Number(req.tenantId)) {
            return res.status(403).json({ error: 'ليس لديك صلاحية لتعديل مستخدم في فرع آخر' });
        }
        const raw = (req.body.phone || '').trim();

        if (!raw) {
            await pool.query('UPDATE users SET phone = NULL WHERE username = $1', [username]);
            return res.json({ success: true, message: 'تم مسح رقم الموبايل' });
        }

        const phone = normalizePhone(raw);
        if (!phone) return res.status(400).json({ error: 'رقم الموبايل غير صحيح (مثال: 01012345678)' });

        const other = await pool.query('SELECT id FROM users WHERE phone = $1 AND username != $2', [phone, username]);
        if (other.rows.length > 0) return res.status(400).json({ error: 'الرقم مستخدم لمستخدم آخر' });

        await pool.query('UPDATE users SET phone = $1 WHERE username = $2', [phone, username]);
        res.json({ success: true, message: 'تم تحديث رقم الموبايل' });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في تحديث رقم الموبايل' });
    }
});

// تعديل أو مسح البريد الإلكتروني للمستخدم
app.put('/api/users/:username/email', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const { username } = req.params;
        const targetQ = await pool.query('SELECT id, tenant_id FROM users WHERE username = $1', [username]);
        const target = targetQ.rows[0];
        if (!target) return res.status(404).json({ error: 'المستخدم غير موجود' });
        if (req.session.role !== 'super_admin' && Number(target.tenant_id) !== Number(req.tenantId)) {
            return res.status(403).json({ error: 'ليس لديك صلاحية لتعديل مستخدم في فرع آخر' });
        }
        const emailInput = normalizeEmail(req.body?.email);
        if (!emailInput.ok) return res.status(400).json({ error: 'البريد الإلكتروني غير صالح' });
        await pool.query('UPDATE users SET email = $1 WHERE id = $2', [emailInput.value, target.id]);
        res.json({ success: true, email: emailInput.value });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في تحديث البريد الإلكتروني' });
    }
});

// حذف مستخدم (لا يمكن حذف حساب سوبر أدمن أو الحساب المسجل به حالياً)
app.delete('/api/users/:username', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const { username } = req.params;
        const targetQ = await pool.query('SELECT id, role, tenant_id FROM users WHERE username = $1', [username]);
        const target = targetQ.rows[0];
        if (!target) return res.status(404).json({ error: 'المستخدم غير موجود' });
        if (req.session.role !== 'super_admin' && Number(target.tenant_id) !== Number(req.tenantId)) {
            return res.status(403).json({ error: 'ليس لديك صلاحية لحذف مستخدم في فرع آخر' });
        }
        if (username === req.session.user) {
            return res.status(400).json({ error: 'لا يمكنك حذف حسابك الحالي وأنت مسجل به' });
        }
        if (target.role === 'super_admin') {
            return res.status(400).json({ error: 'لا يمكن حذف حساب سوبر أدمن' });
        }

        await pool.query('DELETE FROM users WHERE username = $1', [username]);
        await revokeUserSessions(pool, tokenSessions, username).catch(() => {});
        res.json({ success: true, message: 'تم حذف المستخدم بنجاح' });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في حذف المستخدم' });
    }
});

// ---------------- Password reset by email ----------------
function createPasswordResetTransport() {
    const port = Number(process.env.SMTP_PORT);
    return nodemailer.createTransport({
        host: process.env.SMTP_HOST,
        port,
        secure: port === 465,
        requireTLS: port === 587,
        auth: { user: process.env.SMTP_USER, pass: process.env.SMTP_PASSWORD },
        tls: { minVersion: 'TLSv1.2' },
    });
}

app.post('/api/forgot/request', async (req, res) => {
    try {
        const username = String(req.body?.username || '').trim();
        if (!username) return res.status(400).json({ error: 'يرجى إدخال اسم المستخدم' });
        if (!isSmtpConfigured()) {
            return res.status(503).json({ error: 'إرسال البريد غير مهيأ. أضف SMTP_HOST وSMTP_PORT وSMTP_USER وSMTP_PASSWORD وSMTP_FROM إلى ملف البيئة.' });
        }

        const transport = createPasswordResetTransport();
        const result = await requestPasswordReset({
            pool,
            bcrypt,
            username,
            deliver: ({ to, code, expiresAt }) => transport.sendMail({
                from: process.env.SMTP_FROM,
                to,
                subject: 'Password reset code',
                text: `Your password reset code is ${code}. It expires at ${expiresAt.toISOString()} (10 minutes). If you did not request this, ignore this email.`,
            }),
        });
        if (result.deliveryFailed) console.error('Password reset email delivery failed.');
        res.json({
            success: true,
            message: 'إذا كان الحساب واسم المستخدم صحيحين ولهما بريد مسجل، فستصل رسالة برمز صالح لمدة 10 دقائق.',
        });
    } catch (err) {
        console.error('Password reset request failed.');
        res.status(500).json({ error: 'تعذر معالجة طلب إعادة تعيين كلمة المرور حالياً.' });
    }
});

app.post('/api/forgot/reset', async (req, res) => {
    try {
        const username = String(req.body?.username || '').trim();
        const code = String(req.body?.code || '').trim();
        const newPassword = String(req.body?.newPassword || '');
        if (!username || !/^\d{6}$/.test(code)) {
            return res.status(400).json({ error: 'اسم المستخدم أو الرمز غير صحيح.' });
        }
        if (newPassword.length < 8) {
            return res.status(400).json({ error: 'كلمة المرور لازم تكون 8 حروف على الأقل' });
        }

        const result = await completePasswordReset({ pool, bcrypt, username, code, newPassword });
        if (!result.ok) {
            if (result.reason === 'attempts_exhausted') {
                return res.status(429).json({ error: 'تم استخدام 5 محاولات. اطلب رمزاً جديداً.' });
            }
            return res.status(400).json({ error: 'اسم المستخدم أو رمز التأكيد غير صحيح أو منتهي الصلاحية.' });
        }
        await revokeUserSessions(pool, tokenSessions, result.username).catch(() => {});
        res.json({ success: true, message: 'تم تغيير كلمة المرور بنجاح' });
    } catch (err) {
        console.error('Password reset completion failed.');
        res.status(500).json({ error: 'تعذر تغيير كلمة المرور حالياً.' });
    }
});

// ---------------- الشيفتات (Shifts) لكل فرع ----------------

// جلب الشيفت النشط للفرع الحالي
app.get('/api/shift/current', isAuthenticated, async (req, res) => {
    try {
        const q = await pool.query(`
            SELECT id, shift_type as "shiftType", employee_name as "employeeName", 
                   start_time as "startTime", order_counter as "orderCounter"
            FROM shifts 
            WHERE tenant_id = $1 AND is_active = TRUE 
            ORDER BY start_time DESC 
            LIMIT 1
        `, [req.tenantId]);

        res.json({ shift: q.rows[0] || null });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في جلب بيانات الشيفت' });
    }
});

// بدء شيفت جديد للفرع
app.post('/api/shift/start', isAuthenticated, async (req, res) => {
    try {
        const { shiftType } = req.body;
        if (!['morning', 'evening'].includes(shiftType)) {
            return res.status(400).json({ error: 'نوع الشيفت غير صحيح (صباحي أو مسائي فقط)' });
        }

        // إغلاق أي شيفتات نشطة في نفس الفرع
        await pool.query(`
            UPDATE shifts 
            SET is_active = FALSE, end_time = NOW() 
            WHERE tenant_id = $1 AND is_active = TRUE
        `, [req.tenantId]);

        const newShift = await pool.query(`
            INSERT INTO shifts (tenant_id, shift_type, employee_name, is_active, order_counter)
            VALUES ($1, $2, $3, TRUE, 0)
            RETURNING id, shift_type as "shiftType", employee_name as "employeeName", 
                      start_time as "startTime", order_counter as "orderCounter"
        `, [req.tenantId, shiftType, req.session.user]);

        res.json({ success: true, shift: newShift.rows[0] });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في بدء الشيفت' });
    }
});

// إنهاء الشيفت النشط
app.post('/api/shift/end', isAuthenticated, async (req, res) => {
    try {
        await pool.query(`
            UPDATE shifts 
            SET is_active = FALSE, end_time = NOW() 
            WHERE tenant_id = $1 AND is_active = TRUE
        `, [req.tenantId]);

        res.json({ success: true });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في إنهاء الشيفت' });
    }
});

// ---------------- رفع صور المنتجات (Cloudinary مع حفظ محلي بديل عند عدم توفر الاتصال/المفاتيح) ----------------
app.post('/api/upload-image', isAuthenticated, isAdmin, (req, res) => {
    const hasCloudinary = Boolean(
        process.env.CLOUDINARY_CLOUD_NAME &&
        process.env.CLOUDINARY_API_KEY &&
        process.env.CLOUDINARY_API_SECRET
    );

    upload.single('image')(req, res, async (err) => {
        if (err) {
            if (err.code === 'LIMIT_FILE_SIZE') {
                return res.status(400).json({ error: 'حجم الصورة كبير جداً (الحد الأقصى 20 ميجابايت قبل الضغط)' });
            }
            return res.status(400).json({ error: err.message || 'خطأ في رفع الصورة' });
        }

        if (!req.file) {
            return res.status(400).json({ error: 'يرجى اختيار صورة أولاً' });
        }

        if (!isSupportedImageMagicBytes(req.file.buffer)) {
            return res.status(400).json({ error: 'الملف المختار ليس صورة صالحة' });
        }

        let bufferToUpload = req.file.buffer;
        let useCloudinaryConvert = false;
        try {
            bufferToUpload = await normalizeAndCompressImage(req.file.buffer);
        } catch (sharpErr) {
            console.warn('Sharp fallback:', sharpErr.message);
            useCloudinaryConvert = true;
        }

        if (hasCloudinary) {
            try {
                const uploadOptions = {
                    folder: 'ascs-cafe/products',
                    resource_type: 'image',
                    ...(useCloudinaryConvert
                        ? { format: 'webp', transformation: [{ width: 1200, height: 1200, crop: 'limit', quality: 'auto:good' }] }
                        : { transformation: [{ quality: 'auto', fetch_format: 'auto' }] }),
                };

                const result = await new Promise((resolve, reject) => {
                    const stream = cloudinary.uploader.upload_stream(
                        uploadOptions,
                        (uploadErr, uploadRes) => {
                            if (uploadErr) reject(uploadErr);
                            else resolve(uploadRes);
                        }
                    );
                    stream.end(bufferToUpload);
                });

                return res.json({ success: true, url: result.secure_url, storage: 'cloudinary' });
            } catch (uploadError) {
                console.warn('Cloudinary failed, falling back to local upload:', uploadError.message);
            }
        }

        try {
            const saved = await saveLocalProductImage(normalizeAndCompressImage, req.file.buffer, productUploadsDir);
            return res.json({ success: true, url: saved.url, storage: 'local' });
        } catch (localErr) {
            console.error('Local image upload error:', localErr);
            return res.status(500).json({ error: 'فشل حفظ الصورة' });
        }
    });
});

// ---------------- المنتجات والمخزن (Products & Stock) لكل فرع ----------------

// جلب قائمة منتجات الفرع الحالي (مع Pagination)
app.get('/api/products', isAuthenticated, async (req, res) => {
    try {
        const pagination = parsePagination(req.query, 100, 200);
        const countQ = await pool.query('SELECT COUNT(*)::int as total FROM products WHERE tenant_id = $1', [req.tenantId]);
        const total = countQ.rows[0]?.total || 0;

        const products = await pool.query(`
            SELECT p.product_code as id, p.name, p.price::float,
                   COALESCE(p.cost_price, 0)::float as cost_price, COALESCE(p.cost_price, 0)::float as "costPrice",
                   COALESCE(p.wholesale_price, 0)::float as "wholesalePrice",
                   COALESCE(p.wholesale_of_wholesale_price, 0)::float as "wholesaleOfWholesalePrice",
                   p.barcode, COALESCE(p.manufacturer, '') as manufacturer,
                   COALESCE(p.manufacturer_code, '') as "manufacturerCode",
                   COALESCE(p.category_code, '') as "categoryCode",
                   COALESCE(p.min_alert, 5) as "minAlert",
                   p.main_warehouse_id as "mainWarehouseId",
                   COALESCE(wp.quantity, p.stock) as "mainWarehouseStock",
                   p.category, p.stock, p.image_url, p.image_url as "imageUrl"
            FROM products p
            LEFT JOIN warehouse_products wp
              ON wp.tenant_id = p.tenant_id AND wp.warehouse_id = p.main_warehouse_id AND wp.product_code = p.product_code
            WHERE p.tenant_id = $1
            ORDER BY p.product_code ASC
            LIMIT $2 OFFSET $3
        `, [req.tenantId, pagination.limit, pagination.offset]);

        return sendPaginatedArray(res, req, products.rows, total, pagination);
    } catch (err) {
        res.status(500).json({ error: 'خطأ في جلب المنتجات' });
    }
});

// تعديل المخزون
app.post('/api/products/update', isAuthenticated, async (req, res) => {
    try {
        const prodId = parsePositiveInt(req.body?.id);
        const newStock = parseNonNegativeInt(req.body?.stock);
        if (!prodId || newStock === null) {
            return res.status(400).json({ error: 'بيانات المنتج أو المخزون غير صحيحة' });
        }
        await pool.query(`
            UPDATE products 
            SET stock = $1 
            WHERE tenant_id = $2 AND product_code = $3
        `, [newStock, req.tenantId, prodId]);

        res.json({ success: true });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في تحديث المخزن' });
    }
});

// تعديل السعر وسعر المخزن / التكلفة (أدمن فقط)
app.post('/api/products/price', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const { id, price, cost_price, costPrice } = req.body;
        const prodId = parsePositiveInt(id);
        const newPrice = parseFloat(price);
        const costVal = cost_price !== undefined ? cost_price : costPrice;
        const newCost = costVal !== undefined && costVal !== null ? parseFloat(costVal) : null;
        if (!prodId || isNaN(newPrice) || newPrice < 0 || (newCost !== null && (isNaN(newCost) || newCost < 0))) {
            return res.status(400).json({ error: 'السعر أو رقم المنتج غير صحيح' });
        }

        await pool.query(`
            UPDATE products 
            SET price = $1,
                cost_price = COALESCE($2, cost_price)
            WHERE tenant_id = $3 AND product_code = $4
        `, [newPrice, newCost, req.tenantId, prodId]);

        res.json({ success: true });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في تحديث السعر' });
    }
});

// تعديل اسم المنتج (أدمن فقط)
app.post('/api/products/name', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const { id, name } = req.body;
        const prodId = parsePositiveInt(id);
        const newName = (name || '').trim();
        if (!prodId || !newName) return res.status(400).json({ error: 'اسم المنتج أو رقمه غير صحيح' });

        await pool.query(`
            UPDATE products 
            SET name = $1 
            WHERE tenant_id = $2 AND product_code = $3
        `, [newName, req.tenantId, prodId]);

        res.json({ success: true });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في تحديث اسم المنتج' });
    }
});

// إضافة منتج جديد (أدمن فقط)
app.post('/api/products/add', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const {
            name, price, cost_price, costPrice, category, stock, image_url, imageUrl,
            wholesalePrice, wholesale_price, wholesaleOfWholesalePrice, wholesale_of_wholesale_price,
            barcode, manufacturer, manufacturerCode, categoryCode, minAlert, mainWarehouseId,
        } = req.body;
        if (!name || price === undefined || !category) {
            return res.status(400).json({ error: 'بيانات المشروب غير مكتملة' });
        }
        const cleanCategory = String(category).trim();
        if (!DRINK_CATEGORY_SET.has(cleanCategory)) {
            return res.status(400).json({ error: INVALID_CATEGORY_MSG });
        }
        const costVal = cost_price !== undefined ? cost_price : (costPrice || 0);
        const imgVal = image_url || imageUrl || null;
        const imageCheck = validateProductImageUrl(imgVal);
        if (!imageCheck.ok) return res.status(400).json({ error: 'رابط الصورة غير صالح' });
        const safeImgVal = imageCheck.value;
        const salePrice = parseFloat(price);
        const wsPrice = parseFloat(wholesalePrice ?? wholesale_price ?? (salePrice * 0.85)) || 0;
        const wsWsPrice = parseFloat(wholesaleOfWholesalePrice ?? wholesale_of_wholesale_price ?? (salePrice * 0.75)) || 0;
        const cleanBarcode = barcode ? String(barcode).trim() : null;
        const mAlert = parseNonNegativeInt(minAlert, 5) ?? 5;

        let whId = parsePositiveInt(mainWarehouseId);
        if (!whId) {
            const whQ = await pool.query(`SELECT id FROM warehouses WHERE tenant_id = $1 ORDER BY is_default DESC, id ASC LIMIT 1`, [req.tenantId]);
            whId = whQ.rows[0]?.id || null;
        }

        const lastProd = await pool.query(`
            SELECT MAX(product_code) as max_id FROM products WHERE tenant_id = $1
        `, [req.tenantId]);

        const nextId = (lastProd.rows[0].max_id || 0) + 1;
        const initStock = parseInt(stock, 10) || 0;

        const inserted = await pool.query(`
            INSERT INTO products (
                product_code, tenant_id, name, price, cost_price, wholesale_price, wholesale_of_wholesale_price,
                barcode, manufacturer, manufacturer_code, category_code, min_alert, main_warehouse_id,
                category, stock, image_url
            )
            VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16)
            RETURNING product_code as id, name, price::float, cost_price::float as cost_price, cost_price::float as "costPrice",
                      wholesale_price::float as "wholesalePrice", wholesale_of_wholesale_price::float as "wholesaleOfWholesalePrice",
                      barcode, manufacturer, manufacturer_code as "manufacturerCode", category_code as "categoryCode",
                      min_alert as "minAlert", main_warehouse_id as "mainWarehouseId",
                      category, stock, image_url, image_url as "imageUrl"
        `, [
            nextId, req.tenantId, name.trim(), salePrice, parseFloat(costVal || 0), wsPrice, wsWsPrice,
            cleanBarcode, String(manufacturer || '').trim(), String(manufacturerCode || '').trim(), String(categoryCode || '').trim(),
            mAlert, whId, cleanCategory, initStock, safeImgVal,
        ]);

        if (whId) {
            await pool.query(
                `INSERT INTO warehouse_products (tenant_id, warehouse_id, product_code, quantity)
                 VALUES ($1, $2, $3, $4)
                 ON CONFLICT (tenant_id, warehouse_id, product_code) DO UPDATE SET quantity = EXCLUDED.quantity`,
                [req.tenantId, whId, nextId, initStock]
            );
        }

        res.json({ success: true, product: inserted.rows[0] });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في إضافة المنتج' });
    }
});

// حذف منتج (أدمن فقط)
app.delete('/api/products/:id', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const prodId = parsePositiveInt(req.params.id);
        if (!prodId) return res.status(400).json({ error: 'رقم المنتج غير صحيح' });
        await pool.query(`
            DELETE FROM products 
            WHERE tenant_id = $1 AND product_code = $2
        `, [req.tenantId, prodId]);

        res.json({ success: true });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في حذف المنتج' });
    }
});

// تعديل شامل لبيانات المنتج (الاسم وسعر البيع وسعر المخزن والتصنيف والصورة والباركود وشرائح الأسعار والمخزن الأساسي) - أدمن فقط
app.put('/api/products/:id', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const id = parsePositiveInt(req.params.id);
        if (!id) return res.status(400).json({ error: 'رقم المنتج غير صحيح' });
        const {
            name, price, cost_price, costPrice, category, stock, image_url, imageUrl,
            wholesalePrice, wholesale_price, wholesaleOfWholesalePrice, wholesale_of_wholesale_price,
            barcode, manufacturer, manufacturerCode, categoryCode, minAlert, mainWarehouseId,
        } = req.body;
        const newPrice = price !== undefined && price !== null ? parseFloat(price) : null;
        const costVal = cost_price !== undefined ? cost_price : costPrice;
        const newCost = costVal !== undefined && costVal !== null ? parseFloat(costVal) : null;
        const wsVal = wholesalePrice !== undefined ? wholesalePrice : wholesale_price;
        const newWs = wsVal !== undefined && wsVal !== null ? parseFloat(wsVal) : null;
        const wsWsVal = wholesaleOfWholesalePrice !== undefined ? wholesaleOfWholesalePrice : wholesale_of_wholesale_price;
        const newWsWs = wsWsVal !== undefined && wsWsVal !== null ? parseFloat(wsWsVal) : null;
        const newName = name ? String(name).trim() : null;
        const newStock = stock !== undefined && stock !== null ? parseNonNegativeInt(stock) : null;
        const newImgRaw = image_url !== undefined ? image_url : (imageUrl !== undefined ? imageUrl : null);
        const imageCheck = validateProductImageUrl(newImgRaw);
        if (!imageCheck.ok) return res.status(400).json({ error: 'رابط الصورة غير صالح' });
        const newImg = imageCheck.value;
        const newBarcode = barcode !== undefined ? String(barcode || '').trim() || null : null;
        const newManufacturer = manufacturer !== undefined ? String(manufacturer || '').trim() : null;
        const newManCode = manufacturerCode !== undefined ? String(manufacturerCode || '').trim() : null;
        const newCatCode = categoryCode !== undefined ? String(categoryCode || '').trim() : null;
        const newMinAlert = minAlert !== undefined && minAlert !== null ? parseNonNegativeInt(minAlert) : null;
        const newMainWhId = mainWarehouseId !== undefined && mainWarehouseId !== null ? parsePositiveInt(mainWarehouseId) : null;

        const newCategory = category !== undefined && category !== null && String(category).trim() !== ''
            ? String(category).trim()
            : null;
        if (newCategory !== null && !DRINK_CATEGORY_SET.has(newCategory)) {
            return res.status(400).json({ error: INVALID_CATEGORY_MSG });
        }
        if ((newPrice !== null && (isNaN(newPrice) || newPrice < 0)) || (newCost !== null && (isNaN(newCost) || newCost < 0)) || (stock !== undefined && stock !== null && newStock === null)) {
            return res.status(400).json({ error: 'بيانات التعديل غير صالحة' });
        }

        await pool.query(`
            UPDATE products 
            SET name = COALESCE($1, name),
                price = COALESCE($2, price),
                cost_price = COALESCE($3, cost_price),
                category = COALESCE($4, category),
                stock = COALESCE($5, stock),
                image_url = COALESCE($6, image_url),
                wholesale_price = COALESCE($7, wholesale_price),
                wholesale_of_wholesale_price = COALESCE($8, wholesale_of_wholesale_price),
                barcode = COALESCE($9, barcode),
                manufacturer = COALESCE($10, manufacturer),
                manufacturer_code = COALESCE($11, manufacturer_code),
                category_code = COALESCE($12, category_code),
                min_alert = COALESCE($13, min_alert),
                main_warehouse_id = COALESCE($14, main_warehouse_id)
            WHERE tenant_id = $15 AND product_code = $16
        `, [
            newName, newPrice, newCost, newCategory, newStock, newImg,
            newWs, newWsWs, newBarcode, newManufacturer, newManCode, newCatCode,
            newMinAlert, newMainWhId, req.tenantId, id,
        ]);

        if (newMainWhId) {
            await pool.query(
                `INSERT INTO warehouse_products (tenant_id, warehouse_id, product_code, quantity)
                 VALUES ($1, $2, $3, 0)
                 ON CONFLICT (tenant_id, warehouse_id, product_code) DO NOTHING`,
                [req.tenantId, newMainWhId, id]
            );
        }

        res.json({ success: true, message: 'تم تحديث بيانات المنتج بنجاح' });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في تحديث المنتج' });
    }
});

// ---------------- قائمة المنيو العامة وكيو آر كود (Public QR Menu API) ----------------

// جلب المنيو مع الأكثر مبيعاً وتقييمات العملاء لكل منتج (مع Pagination كامل من الداتابيز)
app.get('/api/menu', async (req, res) => {
    try {
        const rawTenantId = req.query.tenant_id;
        const tenantId = rawTenantId !== undefined && rawTenantId !== ''
            ? parsePositiveInt(rawTenantId)
            : 1;
        if (!tenantId) {
            return res.status(400).json({ error: 'معرف الفرع غير صالح' });
        }

        const pagination = parsePagination(req.query, 12, 100);
        const categoryFilter = String(req.query.category || 'all').trim();
        const searchFilter = String(req.query.search || '').trim();

        // بيانات الكافيه
        const tenantQuery = await pool.query('SELECT id, name, phone, address, COALESCE(tax_enabled, TRUE) as tax_enabled, COALESCE(tax_rate, 0.10)::float as tax_rate FROM tenants WHERE id = $1', [tenantId]);
        const tenant = tenantQuery.rows[0] || { name: 'ASCS Cafe', phone: '', address: '' };

        // تحديد المنتجات الأكثر مبيعاً من واقع الطلبات الفعلية
        let bestSellerIds = new Set();
        try {
            const bestSellersQuery = await pool.query(`
                SELECT (item->>'id')::int as prod_id, SUM((item->>'qty')::int) as sold_count
                FROM orders, jsonb_array_elements(items) as item
                WHERE tenant_id = $1 AND (item->>'id') ~ '^[0-9]+$'
                GROUP BY prod_id
                ORDER BY sold_count DESC
                LIMIT 8;
            `, [tenantId]);

            for (const r of bestSellersQuery.rows) {
                if (r.prod_id) bestSellerIds.add(r.prod_id);
            }
        } catch (e) {
            console.error('Error fetching best sellers from orders:', e.message);
        }

        if (bestSellerIds.size < 4) {
            const fallbackBest = [1, 4, 7, 8, 16, 17, 26, 29];
            for (const id of fallbackBest) bestSellerIds.add(id);
        }
        const bestSellerArr = Array.from(bestSellerIds);

        // بناء شروط الفلترة الآمنة (مشروبات فقط)
        const conditions = ['tenant_id = $1', 'category = ANY($2::varchar[])'];
        const params = [tenantId, DRINK_CATEGORIES];

        if (categoryFilter === 'bestsellers') {
            conditions.push(`product_code = ANY($${params.length + 1}::int[])`);
            params.push(bestSellerArr);
        } else if (categoryFilter && categoryFilter !== 'all') {
            conditions.push(`category = $${params.length + 1}`);
            params.push(categoryFilter);
        }

        if (searchFilter) {
            conditions.push(`name ILIKE $${params.length + 1} ESCAPE '\\'`);
            params.push(`%${escapeLikePattern(searchFilter)}%`);
        }

        const whereClause = conditions.join(' AND ');

        const [countRes, totalAllRes, productsQuery, reviewStatsRes, featuredReviewsRes, productOptionsRes] = await Promise.all([
            pool.query(`SELECT COUNT(*)::int as total FROM products WHERE ${whereClause}`, params),
            pool.query(`SELECT COUNT(*)::int as total FROM products WHERE tenant_id = $1 AND category = ANY($2::varchar[])`, [tenantId, DRINK_CATEGORIES]),
            pool.query(`
                SELECT product_code as id, name, price::float, category, stock, image_url, image_url as "imageUrl"
                FROM products
                WHERE ${whereClause}
                ORDER BY category ASC, product_code ASC
                LIMIT $${params.length + 1} OFFSET $${params.length + 2}
            `, [...params, pagination.limit, pagination.offset]),
            pool.query(`
                SELECT COUNT(*)::int as count, COALESCE(ROUND(AVG(rating)::numeric, 1), 5.0)::float as avg
                FROM customer_reviews
                WHERE tenant_id = $1
            `, [tenantId]),
            pool.query(`
                SELECT customer_name, rating, comment, product_name
                FROM customer_reviews
                WHERE tenant_id = $1
                ORDER BY created_at DESC
                LIMIT 10
            `, [tenantId]),
            pool.query(`
                SELECT product_code as id, name, price::float
                FROM products
                WHERE tenant_id = $1
                ORDER BY product_code ASC
                LIMIT 200
            `, [tenantId])
        ]);

        const totalFiltered = countRes.rows[0]?.total || 0;
        const pageProductIds = productsQuery.rows.map(p => p.id);

        // جلب إحصائيات وآخر 5 تقييمات فقط لمنتجات الصفحة الحالية
        const reviewsByProduct = {};
        if (pageProductIds.length > 0) {
            const [prodRevAgg, prodTopRevs] = await Promise.all([
                pool.query(`
                    SELECT product_code, COUNT(*)::int as count, ROUND(AVG(rating)::numeric, 1)::float as avg
                    FROM customer_reviews
                    WHERE tenant_id = $1 AND product_code = ANY($2::int[])
                    GROUP BY product_code
                `, [tenantId, pageProductIds]),
                pool.query(`
                    SELECT id, product_code, customer_name, rating, comment, created_at
                    FROM (
                        SELECT id, product_code, customer_name, rating, comment, created_at,
                               ROW_NUMBER() OVER (PARTITION BY product_code ORDER BY created_at DESC) as rn
                        FROM customer_reviews
                        WHERE tenant_id = $1 AND product_code = ANY($2::int[])
                    ) sub
                    WHERE rn <= 5
                    ORDER BY created_at DESC
                `, [tenantId, pageProductIds])
            ]);

            for (const agg of prodRevAgg.rows) {
                reviewsByProduct[agg.product_code] = {
                    avg: agg.avg || 5.0,
                    count: agg.count || 0,
                    list: []
                };
            }
            for (const rev of prodTopRevs.rows) {
                if (!reviewsByProduct[rev.product_code]) {
                    reviewsByProduct[rev.product_code] = { avg: 5.0, count: 0, list: [] };
                }
                reviewsByProduct[rev.product_code].list.push({
                    id: rev.id,
                    customer_name: rev.customer_name,
                    rating: rev.rating,
                    comment: rev.comment,
                    created_at: rev.created_at
                });
            }
        }

        const products = productsQuery.rows.map(p => {
            const revData = reviewsByProduct[p.id];
            return {
                ...p,
                isBestSeller: bestSellerIds.has(p.id),
                ratingAvg: revData ? revData.avg : 5.0,
                reviewsCount: revData ? revData.count : 0,
                topReviews: revData ? revData.list : []
            };
        });

        res.json({
            success: true,
            tenant,
            products,
            pagination: buildPaginationMeta(pagination.page, pagination.limit, totalFiltered),
            meta: {
                totalAllProducts: totalAllRes.rows[0]?.total || 0,
                avgRating: reviewStatsRes.rows[0]?.avg || 5.0,
                totalReviews: reviewStatsRes.rows[0]?.count || 0,
                featuredReviews: featuredReviewsRes.rows,
                allProductOptions: productOptionsRes.rows,
                taxEnabled: tenant.tax_enabled !== false,
                taxRate: Number(tenant.tax_rate) || 0.10
            }
        });
    } catch (err) {
        console.error('Error in /api/menu:', err);
        res.status(500).json({ error: 'خطأ في جلب بيانات المنيو' });
    }
});

// جلب التقييمات العامة للفرع (لصفحة QR التقييمات المنفصلة)
app.get('/api/public/reviews', async (req, res) => {
    try {
        const rawTenantId = req.query.tenant_id;
        const tenantId = rawTenantId !== undefined && rawTenantId !== ''
            ? parsePositiveInt(rawTenantId)
            : 1;
        if (!tenantId) {
            return res.status(400).json({ error: 'معرف الفرع غير صالح' });
        }

        const [tenantRes, statsRes, reviewsRes, productsRes] = await Promise.all([
            pool.query('SELECT id, name, phone, address FROM tenants WHERE id = $1', [tenantId]),
            pool.query(
                `SELECT COUNT(*)::int as total, COALESCE(ROUND(AVG(rating)::numeric, 1), 5.0)::float as avg
                 FROM customer_reviews WHERE tenant_id = $1`,
                [tenantId]
            ),
            pool.query(
                `SELECT id, customer_name, rating, comment, product_code, product_name, created_at
                 FROM customer_reviews WHERE tenant_id = $1
                 ORDER BY created_at DESC LIMIT 30`,
                [tenantId]
            ),
            pool.query(
                `SELECT product_code as id, name, category
                 FROM products WHERE tenant_id = $1
                 ORDER BY category ASC, product_code ASC LIMIT 200`,
                [tenantId]
            ),
        ]);

        res.json({
            success: true,
            tenant: tenantRes.rows[0] || { id: tenantId, name: 'ASCS Cafe', phone: '', address: '' },
            avgRating: statsRes.rows[0]?.avg || 5.0,
            totalReviews: statsRes.rows[0]?.total || 0,
            reviews: reviewsRes.rows,
            products: productsRes.rows,
        });
    } catch (err) {
        console.error('Error in GET /api/public/reviews:', err);
        res.status(500).json({ error: 'تعذر تحميل التقييمات حالياً' });
    }
});

// إضافة تقييم أو رأي من العميل مباشرة عبر المنيو (متاح للجميع)
app.post('/api/reviews', async (req, res) => {
    try {
        const { customer_name, rating, comment, product_code, product_name, tenant_id } = req.body;
        const cName = String(customer_name || '').trim();
        const rVal = parsePositiveInt(rating);
        const tId = tenant_id !== undefined && tenant_id !== '' ? parsePositiveInt(tenant_id) : 1;
        const pCode = product_code !== undefined && product_code !== null && product_code !== '' ? parsePositiveInt(product_code) : null;
        const pName = product_name ? String(product_name).trim() : null;
        const comm = comment ? String(comment).trim() : '';
        const orderId = order_id ? String(order_id).trim() : '';

        if (!tId) {
            return res.status(400).json({ error: 'معرف الفرع غير صالح' });
        }
        if (product_code !== undefined && product_code !== null && product_code !== '' && !pCode) {
            return res.status(400).json({ error: 'رقم الصنف غير صالح' });
        }
        if (!cName) {
            return res.status(400).json({ error: 'يرجى إدخال الاسم' });
        }
        if (!rVal || rVal < 1 || rVal > 5) {
            return res.status(400).json({ error: 'يرجى تحديد التقييم من 1 إلى 5 نجوم' });
        }

        const inserted = await pool.query(`
            INSERT INTO customer_reviews (tenant_id, product_code, product_name, customer_name, rating, comment)
            VALUES ($1, $2, $3, $4, $5, $6)
            RETURNING id, customer_name, rating, comment, product_name, created_at
        `, [tId, pCode, pName, cName, rVal, comm]);

        res.json({
            success: true,
            message: 'شكراً جزيلاً لك! رأيك يسعدنا ويهمنا دائماً ⭐',
            review: inserted.rows[0]
        });
    } catch (err) {
        console.error('Error in POST /api/reviews:', err);
        res.status(500).json({ error: 'حدث خطأ أثناء حفظ تقييمك، يرجى المحاولة لاحقاً' });
    }
});

async function lockAndCheckTableAvailability(client, tenantId, tableName, excludeOrderId = null) {
    const normalized = String(tableName || '').trim();
    const match = normalized.match(/^(طاولة [1-9][0-9]*)(?:\s|$)/);
    if (!match) return true; // Delivery/takeaway orders do not occupy a dining table.
    const baseTable = match[1];
    const tableNumber = Number(baseTable.match(/[0-9]+$/)?.[0]);
    if (!Number.isSafeInteger(tableNumber) || tableNumber < 1 || tableNumber > 50) return true;

    // Serialize all writers for this tenant/table, then inspect the same source used by status reads.
    await client.query('SELECT pg_advisory_xact_lock(hashtext($1), hashtext($2))', [String(tenantId), baseTable]);
    const busy = await client.query(`
        SELECT id
        FROM orders
        WHERE tenant_id = $1
          AND table_closed_at IS NULL
          AND (table_name = $2 OR table_name LIKE $2 || ' (%')
          AND ($3::bigint IS NULL OR id <> $3)
        LIMIT 1
    `, [tenantId, baseTable, excludeOrderId]);
    if (busy.rowCount > 0) {
        const error = new Error('هذه الطاولة مشغولة الآن، يرجى اختيار طاولة أخرى');
        error.statusCode = 409;
        error.code = 'TABLE_BUSY';
        throw error;
    }
    return true;
}

// Read-only customer-facing table occupancy, derived from open order rows.
app.get('/api/public/tables/status', async (req, res) => {
    res.set('Cache-Control', 'no-store, no-cache, must-revalidate');
    try {
        const rawTenant = req.query.tenant_id;
        const tenantId = rawTenant !== undefined && rawTenant !== '' ? parsePositiveInt(rawTenant) : 1;
        if (!tenantId) {
            return res.status(400).json({ success: false, error: 'معرف الفرع غير صالح' });
        }

        const excludeOrderId = String(req.query.exclude_order_id || '').trim();
        const editToken = String(req.headers['x-edit-token'] || '').trim();
        let editableOrder = null;
        if (excludeOrderId && editToken) {
            const orderQ = await pool.query(`
                SELECT order_id, kitchen_status, edit_token
                FROM orders
                WHERE tenant_id = $1 AND order_id = $2 AND table_closed_at IS NULL
                ORDER BY id DESC
                LIMIT 1
            `, [tenantId, excludeOrderId]);
            const check = canCustomerEditOrder(orderQ.rows[0], editToken);
            if (check.allowed) editableOrder = orderQ.rows[0];
        }

        const params = [tenantId];
        let excludeSql = '';
        if (editableOrder) {
            params.push(editableOrder.order_id, editableOrder.edit_token);
            excludeSql = 'AND NOT (order_id = $2 AND edit_token = $3)';
        }
        const result = await pool.query(`
            SELECT DISTINCT substring(table_name FROM '^(طاولة[[:space:]]+[0-9]+)') AS table_name
            FROM orders
            WHERE tenant_id = $1
              AND table_closed_at IS NULL
              AND table_name ~ '^طاولة[[:space:]]+[0-9]+'
              ${excludeSql}
            ORDER BY table_name
        `, params);
        res.json({ success: true, busyTables: result.rows.map((row) => row.table_name) });
    } catch (err) {
        console.error('Error in GET /api/public/tables/status:', err);
        res.status(500).json({ success: false, error: 'خطأ في جلب حالة الطاولات' });
    }
});

// A table is released by closing all of its open orders in the existing orders source.
app.post('/api/tables/free', isAuthenticated, async (req, res) => {
    try {
        const rawTable = String(req.body?.table || '').trim();
        const tableMatch = rawTable.match(/^(طاولة (?:[1-9]|[1-4][0-9]|50))$/);
        if (!tableMatch) {
            return res.status(400).json({ success: false, error: 'رقم الطاولة غير صالح' });
        }
        const tableName = tableMatch[1];
        const result = await pool.query(`
            UPDATE orders
            SET table_closed_at = NOW()
            WHERE tenant_id = $1
              AND table_closed_at IS NULL
              AND (table_name = $2 OR table_name LIKE $2 || ' (%')
            RETURNING order_id
        `, [req.tenantId, tableName]);
        res.json({ success: true, table: tableName, closedOrders: result.rowCount });
    } catch (err) {
        console.error('Error in POST /api/tables/free:', err);
        res.status(500).json({ success: false, error: 'خطأ في إتاحة الطاولة' });
    }
});

// تقديم طلب مباشر من قائمة المنيو العامة (العميل)
app.post('/api/menu/order', async (req, res) => {
    const client = await pool.connect();
    try {
        const {
            tenant_id,
            table,
            customer_name,
            customer_phone,
            notes,
            payment_type,
            paid_amount,
            paidAmount,
            items
        } = req.body;

        const tenantId = tenant_id !== undefined && tenant_id !== '' ? parsePositiveInt(tenant_id) : 1;
        if (!tenantId) {
            return res.status(400).json({ error: 'معرف الفرع غير صالح' });
        }

        if (!items || !Array.isArray(items) || items.length === 0) {
            return res.status(400).json({ error: 'السلة فارغة، يرجى اختيار بعض الأصناف أولاً' });
        }

        const tableName = table ? String(table).trim() : '';
        const custName = customer_name ? String(customer_name).trim() : '';
        if (!tableName) {
            return res.status(400).json({ error: 'يرجى اختيار رقم الطاولة أو طلب تيك أواي' });
        }
        const rawPhone = customer_phone ? String(customer_phone).trim() : '';
        const custPhone = rawPhone ? normalizePhone(rawPhone) : '';
        if (rawPhone && !custPhone) {
            return res.status(400).json({ error: 'رقم الموبايل غير صحيح (مثال: 01012345678)' });
        }
        const orderNotes = notes ? String(notes).trim() : '';
        const payType = payment_type || 'كاش عند الاستلام';

        await client.query('BEGIN');
        await lockAndCheckTableAvailability(client, tenantId, tableName);

        const payload = await buildAndDeductMenuOrderPayload(client, tenantId, {
            items,
            tableName,
            custName,
            custPhone,
            orderNotes,
            parsePositiveInt,
            deductRawMaterialsForOrder,
        });

        const rawPaid = paid_amount ?? paidAmount;
        const paidCheck = resolveMenuOrderPaidAmount(rawPaid, payload.total);
        if (!paidCheck.ok) {
            await client.query('ROLLBACK');
            return res.status(400).json({ error: paidCheck.error });
        }

        // التحقق من وجود شيفت نشط لربط الطلب به إن وُجد
        const shiftQ = await client.query(`
            SELECT id, shift_type, employee_name, order_counter 
            FROM shifts 
            WHERE tenant_id = $1 AND is_active = TRUE 
            ORDER BY start_time DESC LIMIT 1
        `, [tenantId]);

        let activeShift = shiftQ.rows[0] || null;
        let shiftOrderNumber = null;
        let shiftId = null;
        let shiftType = 'أونلاين';
        let employeeName = 'طلب من المنيو أونلاين';

        if (activeShift) {
            shiftId = activeShift.id;
            shiftType = activeShift.shift_type;
            employeeName = activeShift.employee_name;
            const updatedShift = await client.query(`
                UPDATE shifts 
                SET order_counter = order_counter + 1 
                WHERE id = $1 
                RETURNING order_counter
            `, [activeShift.id]);
            shiftOrderNumber = updatedShift.rows[0].order_counter;
        }

        const orderId = crypto.randomBytes(8).toString('hex').toUpperCase();
        const editToken = crypto.randomBytes(16).toString('hex');
        const now = new Date();
        const timeStr = now.toLocaleTimeString('ar-EG');
        const storedPaidAmount = paidCheck.customerPaidAmount !== null ? paidCheck.customerPaidAmount : 0;
        const kSettingsQ = await client.query(
            `SELECT COALESCE(kitchen_screen_enabled, TRUE) as kitchen_screen_enabled FROM tenants WHERE id = $1`,
            [tenantId]
        );
        const initialKitchenStatus = kSettingsQ.rows[0]?.kitchen_screen_enabled === false ? 'ready' : 'pending';

        const insertResult = await client.query(`
            INSERT INTO orders (
                tenant_id, order_id, table_name, items, subtotal, tax_rate, tax, total,
                paid_amount, date_full, time_str, cafe_name, payment_type, shift_id,
                shift_type, employee_name, shift_order_number, material_deductions,
                kitchen_status, edit_token
            )
            VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17, $18, $19, $20)
            RETURNING id as "dbId", order_id as "orderId", table_name as "table", subtotal::float, tax_rate::float as "taxRate", tax::float, total::float,
                      COALESCE(paid_amount, 0)::float as "paidAmount", time_str as "time", date_full as "date"
        `, [
            tenantId, orderId, payload.finalTableName, JSON.stringify(payload.enrichedItems),
            payload.subtotal, payload.taxRate, payload.tax, payload.total,
            storedPaidAmount, now, timeStr, payload.cafeName, payType,
            shiftId, shiftType, employeeName, shiftOrderNumber, JSON.stringify(payload.materialDeductions),
            initialKitchenStatus, editToken
        ]);

        const menuOrderRow = insertResult.rows[0];
        const menuOrderDbId = menuOrderRow?.dbId ?? null;
        if (menuOrderRow) delete menuOrderRow.dbId;

        await enqueueKitchenPrintJobIfEnabled(client, {
            tenantId,
            orderId: menuOrderDbId,
            ticketPayload: buildKitchenTicketPayload({
                orderId,
                shiftOrderNumber,
                table: payload.finalTableName,
                time: timeStr,
                customerName: custName,
                baristaName: '',
                paymentType: payType,
                items: payload.enrichedItems,
                cafeName: payload.cafeName,
            }),
        });

        await client.query('COMMIT');

        res.json({
            success: true,
            message: 'تم إرسال واستلام طلبك بنجاح! جاري تحضيره في الكافيه الآن ☕',
            orderId: orderId,
            editToken,
            taxEnabled: payload.taxEnabled,
            taxRate: payload.taxRate,
            paidAmount: paidCheck.customerPaidAmount,
            customerChangeAmount: paidCheck.customerChangeAmount,
            order: insertResult.rows[0]
        });
    } catch (err) {
        await client.query('ROLLBACK').catch(() => {});
        console.error('Error in POST /api/menu/order:', err);
        const status = err.statusCode || 500;
        res.status(status).json({ error: err.statusCode ? err.message : 'حدث خطأ أثناء إتمام الطلب، يرجى المحاولة مرة أخرى' });
    } finally {
        client.release();
    }
});

// جلب تفاصيل طلب العميل للتعديل قبل استلامه من الباريستا
app.get('/api/menu/order/:orderId', async (req, res) => {
    try {
        const orderId = String(req.params.orderId || '').trim();
        const rawTenant = req.query.tenant_id;
        const tenantId = rawTenant !== undefined && rawTenant !== '' ? parsePositiveInt(rawTenant) : 1;
        const token = String(req.query.token || req.headers['x-edit-token'] || '').trim();
        if (!orderId || !tenantId) {
            return res.status(400).json({ error: 'بيانات الطلب غير صالحة' });
        }

        const q = await pool.query(`
            SELECT order_id, table_name, items, subtotal::float, tax::float, total::float,
                   COALESCE(tax_rate, 0.10)::float as tax_rate,
                   COALESCE(paid_amount, 0)::float as paid_amount,
                   payment_type, kitchen_status, barista_name, edit_token
            FROM orders
            WHERE tenant_id = $1 AND order_id = $2
            ORDER BY id DESC
            LIMIT 1
        `, [tenantId, orderId]);

        const check = canCustomerEditOrder(q.rows[0], token);
        if (!check.allowed) {
            return res.status(check.statusCode).json({
                error: check.error,
                code: check.code,
                status: check.status,
                baristaName: check.baristaName || null,
            });
        }

        const row = q.rows[0];
        const meta = parseStoredOrderMetadata(row);
        res.json({
            success: true,
            canEdit: true,
            orderId: row.order_id,
            status: row.kitchen_status || 'pending',
            subtotal: row.subtotal,
            tax: row.tax,
            total: row.total,
            taxRate: row.tax_rate,
            ...meta,
        });
    } catch (err) {
        console.error('Error in GET /api/menu/order/:orderId:', err);
        res.status(500).json({ error: 'تعذر تحميل بيانات الطلب للتعديل' });
    }
});

// تعديل طلب العميل من المنيو طالما لم يستلمه الباريستا بعد (kitchen_status === 'pending')
app.put('/api/menu/order/:orderId', async (req, res) => {
    const client = await pool.connect();
    try {
        const orderId = String(req.params.orderId || '').trim();
        const {
            tenant_id,
            token,
            edit_token,
            editToken,
            table,
            customer_name,
            customer_phone,
            notes,
            payment_type,
            paid_amount,
            paidAmount,
            items,
        } = req.body || {};

        const tenantId = tenant_id !== undefined && tenant_id !== '' ? parsePositiveInt(tenant_id) : 1;
        const providedToken = String(token || edit_token || editToken || req.headers['x-edit-token'] || '').trim();

        if (!orderId || !tenantId) {
            return res.status(400).json({ error: 'بيانات الطلب غير صالحة' });
        }
        if (!items || !Array.isArray(items) || items.length === 0) {
            return res.status(400).json({ error: 'السلة فارغة، يرجى اختيار بعض الأصناف أولاً' });
        }

        const tableName = table ? String(table).trim() : '';
        const custName = customer_name ? String(customer_name).trim() : '';
        if (!tableName) {
            return res.status(400).json({ error: 'يرجى اختيار رقم الطاولة أو طلب تيك أواي' });
        }

        const rawPhone = customer_phone ? String(customer_phone).trim() : '';
        const custPhone = rawPhone ? normalizePhone(rawPhone) : '';
        if (rawPhone && !custPhone) {
            return res.status(400).json({ error: 'رقم الموبايل غير صحيح (مثال: 01012345678)' });
        }
        const orderNotes = notes ? String(notes).trim() : '';
        const payType = payment_type || 'كاش عند الاستلام';

        await client.query('BEGIN');
        const ordQ = await client.query(`
            SELECT * FROM orders
            WHERE tenant_id = $1 AND order_id = $2
            ORDER BY id DESC
            LIMIT 1
            FOR UPDATE
        `, [tenantId, orderId]);

        const existing = ordQ.rows[0];
        const check = canCustomerEditOrder(existing, providedToken);
        if (!check.allowed) {
            await client.query('ROLLBACK');
            return res.status(check.statusCode).json({
                error: check.error,
                code: check.code,
                status: check.status,
                baristaName: check.baristaName || null,
            });
        }

        await lockAndCheckTableAvailability(client, tenantId, tableName, existing.id);
        await restoreProductsStockForItems(client, tenantId, existing.items);
        await restoreRawMaterialsForOrder(client, tenantId, existing.material_deductions);

        const payload = await buildAndDeductMenuOrderPayload(client, tenantId, {
            items,
            tableName,
            custName,
            custPhone,
            orderNotes,
            parsePositiveInt,
            deductRawMaterialsForOrder,
        });

        const rawPaid = paid_amount ?? paidAmount;
        const paidCheck = resolveMenuOrderPaidAmount(rawPaid, payload.total);
        if (!paidCheck.ok) {
            await client.query('ROLLBACK');
            return res.status(400).json({ error: paidCheck.error });
        }

        const storedPaidAmount = paidCheck.customerPaidAmount !== null ? paidCheck.customerPaidAmount : 0;

        const updQ = await client.query(`
            UPDATE orders
            SET table_name = $3,
                items = $4::jsonb,
                subtotal = $5,
                tax_rate = $6,
                tax = $7,
                total = $8,
                paid_amount = $9,
                payment_type = $10,
                material_deductions = $11::jsonb
            WHERE id = $1 AND tenant_id = $2
            RETURNING order_id as "orderId", table_name as "table", subtotal::float, tax_rate::float as "taxRate",
                      tax::float, total::float, COALESCE(paid_amount, 0)::float as "paidAmount",
                      time_str as "time", date_full as "date"
        `, [
            existing.id,
            tenantId,
            payload.finalTableName,
            JSON.stringify(payload.enrichedItems),
            payload.subtotal,
            payload.taxRate,
            payload.tax,
            payload.total,
            storedPaidAmount,
            payType,
            JSON.stringify(payload.materialDeductions),
        ]);

        await client.query('COMMIT');

        res.json({
            success: true,
            message: 'تم تعديل طلبك بنجاح قبل استلام الباريستا ✅',
            orderId: existing.order_id,
            editToken: existing.edit_token,
            taxEnabled: payload.taxEnabled,
            taxRate: payload.taxRate,
            paidAmount: paidCheck.customerPaidAmount,
            customerChangeAmount: paidCheck.customerChangeAmount,
            order: updQ.rows[0],
        });
    } catch (err) {
        await client.query('ROLLBACK').catch(() => {});
        console.error('Error in PUT /api/menu/order/:orderId:', err);
        const status = err.statusCode || 500;
        res.status(status).json({ error: err.statusCode ? err.message : 'حدث خطأ أثناء تعديل الطلب، يرجى المحاولة مرة أخرى' });
    } finally {
        client.release();
    }
});

function tokenMatches(expected, provided) {
    const a = Buffer.from(String(expected || ''), 'utf8');
    const b = Buffer.from(String(provided || '').trim(), 'utf8');
    return a.length > 0 && a.length === b.length && crypto.timingSafeEqual(a, b);
}

// تسجيل المبلغ الذي سيدفعه العميل بعد تأكيد الطلب من المنيو
app.post('/api/menu/order/:orderId/paid-amount', async (req, res) => {
    try {
        const orderId = String(req.params.orderId || '').trim();
        const rawTenant = req.body?.tenant_id ?? req.query.tenant_id;
        const tenantId = rawTenant !== undefined && rawTenant !== '' ? parsePositiveInt(rawTenant) : 1;
        const paidAmount = req.body?.paidAmount ?? req.body?.paid_amount;
        const token = req.headers['x-edit-token'] || req.body?.token || req.body?.edit_token;
        if (!orderId || !tenantId) return res.status(400).json({ error: 'بيانات الطلب غير صالحة' });
        const orderQ = await pool.query(`
            SELECT id, order_id, edit_token, kitchen_status, barista_name, total::float
            FROM orders WHERE tenant_id = $1 AND order_id = $2 ORDER BY id DESC LIMIT 1
        `, [tenantId, orderId]);
        const order = orderQ.rows[0];
        const check = canCustomerEditOrder(order, token);
        if (!check.allowed) return res.status(check.statusCode).json({ error: check.error, code: check.code });
        const paidCheck = resolveMenuOrderPaidAmount(paidAmount, order.total);
        if (!paidCheck.ok || paidCheck.customerPaidAmount === null) return res.status(400).json({ error: paidCheck.error || 'يرجى إدخال مبلغ صحيح' });

        const q = await pool.query(`
            UPDATE orders
            SET paid_amount = $1
            WHERE id = $2 AND tenant_id = $3
            RETURNING order_id as "orderId", total::float, paid_amount::float as "paidAmount"
        `, [paidCheck.customerPaidAmount, order.id, tenantId]);

        if (q.rows.length === 0) return res.status(404).json({ error: 'الطلب غير موجود' });
        const row = q.rows[0];
        const change = Math.max(0, Number((row.paidAmount - row.total).toFixed(2)));
        res.json({ success: true, orderId: row.orderId, total: row.total, paidAmount: row.paidAmount, change });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في حفظ المبلغ المدفوع' });
    }
});

// متابعة حالة تجهيز الطلب من صفحة المنيو (للعميل)
app.get('/api/menu/order/:orderId/status', async (req, res) => {
    try {
        const orderId = String(req.params.orderId || '').trim();
        const rawTenant = req.query.tenant_id;
        const tenantId = rawTenant !== undefined && rawTenant !== '' ? parsePositiveInt(rawTenant) : 1;
        if (!orderId || !tenantId) {
            return res.status(400).json({ error: 'بيانات متابعة الطلب غير صالحة' });
        }

        const q = await pool.query(`
            SELECT id, order_id, edit_token, table_name, kitchen_status, kitchen_ready_at, barista_name, customer_reviewed, time_str
            FROM orders
            WHERE tenant_id = $1 AND order_id = $2
            ORDER BY id DESC
            LIMIT 1
        `, [tenantId, orderId]);

        if (q.rows.length === 0) {
            return res.status(404).json({ error: 'الطلب غير موجود' });
        }

        const row = q.rows[0];
        if (!tokenMatches(row.edit_token, req.headers['x-edit-token'])) {
            return res.status(404).json({ error: 'الطلب غير موجود' });
        }
        const status = row.kitchen_status || 'pending';
        res.json({
            success: true,
            orderId: row.order_id,
            table: row.table_name,
            status,
            canEdit: status === 'pending',
            baristaName: row.barista_name || null,
            readyAt: row.kitchen_ready_at,
            reviewed: Boolean(row.customer_reviewed),
            time: row.time_str,
        });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في التحقق من حالة الطلب' });
    }
});

// ---------------- إدارة وتحليلات آراء العملاء في لوحة التحكم (Feedback Analytics) ----------------

async function buildTenantSalesDecisions(tenantId) {
    const [reviewsRes, productsRes, ordersRes] = await Promise.all([
        pool.query(`
            SELECT product_code, product_name, rating, comment, created_at
            FROM customer_reviews
            WHERE tenant_id = $1
            ORDER BY created_at DESC
            LIMIT 500
        `, [tenantId]),
        pool.query(`
            SELECT product_code, name, price::float, COALESCE(cost_price, 0)::float as cost_price, category, stock
            FROM products
            WHERE tenant_id = $1
        `, [tenantId]),
        pool.query(`
            SELECT total::float, items, date_full
            FROM orders
            WHERE tenant_id = $1 AND date_full >= NOW() - INTERVAL '90 days'
            ORDER BY date_full DESC
            LIMIT 2000
        `, [tenantId]),
    ]);

    return generateSalesDecisions({
        reviews: reviewsRes.rows,
        products: productsRes.rows,
        orders: ordersRes.rows,
    });
}

// جلب قرارات زيادة المبيعات المبنية على آراء العملاء والمبيعات (أدمن فقط)
app.get('/api/reviews/sales-decisions', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const salesDecisions = await buildTenantSalesDecisions(req.tenantId);
        res.json({ success: true, ...salesDecisions });
    } catch (err) {
        console.error('Error in GET /api/reviews/sales-decisions:', err);
        res.status(500).json({ error: 'خطأ في توليد قرارات زيادة المبيعات' });
    }
});

// جلب لوحة تحليلات آراء العملاء (مع Pagination وحساب الإحصائيات في قاعدة البيانات)
app.get('/api/reviews', isAuthenticated, async (req, res) => {
    try {
        const pagination = parsePagination(req.query, 25, 100);
        const isAdminRole = req.session?.role === 'admin' || req.session?.role === 'super_admin';

        const [aggRes, prodRankRes, reviewsQuery, salesDecisions] = await Promise.all([
            pool.query(`
                SELECT 
                    COUNT(*)::int as total,
                    COALESCE(SUM(rating), 0)::int as sum_rating,
                    COUNT(*) FILTER (WHERE rating >= 4)::int as positive_count,
                    COUNT(*) FILTER (WHERE rating = 3)::int as neutral_count,
                    COUNT(*) FILTER (WHERE rating <= 2)::int as negative_count,
                    COUNT(*) FILTER (WHERE rating = 5)::int as star5,
                    COUNT(*) FILTER (WHERE rating = 4)::int as star4,
                    COUNT(*) FILTER (WHERE rating = 3)::int as star3,
                    COUNT(*) FILTER (WHERE rating = 2)::int as star2,
                    COUNT(*) FILTER (WHERE rating = 1)::int as star1
                FROM customer_reviews
                WHERE tenant_id = $1
            `, [req.tenantId]),
            pool.query(`
                SELECT 
                    product_name as name,
                    MAX(product_code) as code,
                    ROUND(AVG(rating)::numeric, 1)::float as average,
                    COUNT(*)::int as count
                FROM customer_reviews
                WHERE tenant_id = $1 AND product_name IS NOT NULL AND product_name <> ''
                GROUP BY product_name
            `, [req.tenantId]),
            pool.query(`
                SELECT id, product_code, product_name, customer_name, rating, comment, created_at
                FROM customer_reviews
                WHERE tenant_id = $1
                ORDER BY created_at DESC
                LIMIT $2 OFFSET $3
            `, [req.tenantId, pagination.limit, pagination.offset]),
            isAdminRole ? buildTenantSalesDecisions(req.tenantId) : Promise.resolve(undefined)
        ]);

        const agg = aggRes.rows[0] || {};
        const totalReviews = agg.total || 0;
        const positiveCount = agg.positive_count || 0;
        const neutralCount = agg.neutral_count || 0;
        const negativeCount = agg.negative_count || 0;

        const averageRating = totalReviews > 0 ? parseFloat((agg.sum_rating / totalReviews).toFixed(1)) : 5.0;
        const satisfactionRate = totalReviews > 0 ? Math.round((positiveCount / totalReviews) * 100) : 100;

        const stars = {
            5: agg.star5 || 0,
            4: agg.star4 || 0,
            3: agg.star3 || 0,
            2: agg.star2 || 0,
            1: agg.star1 || 0
        };

        const productRankings = prodRankRes.rows;
        const topRatedProducts = [...productRankings].sort((a, b) => b.average - a.average || b.count - a.count).slice(0, 5);
        const lowRatedProducts = [...productRankings].filter(p => p.average < 4.5).sort((a, b) => a.average - b.average).slice(0, 5);

        res.json({
            success: true,
            totalReviews,
            averageRating,
            satisfactionRate,
            sentiment: {
                positive: positiveCount,
                neutral: neutralCount,
                negative: negativeCount,
                positivePercent: totalReviews > 0 ? Math.round((positiveCount / totalReviews) * 100) : 100,
                neutralPercent: totalReviews > 0 ? Math.round((neutralCount / totalReviews) * 100) : 0,
                negativePercent: totalReviews > 0 ? Math.round((negativeCount / totalReviews) * 100) : 0,
            },
            stars,
            topRatedProducts,
            lowRatedProducts,
            ...(salesDecisions ? { salesDecisions } : {}),
            reviews: reviewsQuery.rows,
            pagination: buildPaginationMeta(pagination.page, pagination.limit, totalReviews)
        });
    } catch (err) {
        console.error('Error in GET /api/reviews:', err);
        res.status(500).json({ error: 'خطأ في جلب تحليلات آراء العملاء' });
    }
});

// حذف رأي أو تقييم (أدمن فقط)
app.delete('/api/reviews/:id', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const id = parsePositiveInt(req.params.id);
        if (!id) return res.status(400).json({ error: 'معرف التقييم غير صحيح' });
        await pool.query('DELETE FROM customer_reviews WHERE id = $1 AND tenant_id = $2', [id, req.tenantId]);
        res.json({ success: true, message: 'تم حذف التقييم بنجاح' });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في حذف التقييم' });
    }
});

// ---------------- إدارة مخزون المواد الخام والمكونات (Raw Materials Inventory) ----------------

// جلب قائمة المواد الخام للفرع الحالي (مع Pagination)
app.get('/api/materials', isAuthenticated, async (req, res) => {
    try {
        const pagination = parsePagination(req.query, 100, 200);
        const countQ = await pool.query('SELECT COUNT(*)::int as total FROM raw_materials WHERE tenant_id = $1', [req.tenantId]);
        const total = countQ.rows[0]?.total || 0;

        const result = await pool.query(`
            SELECT id, name, category, quantity::float, unit, min_alert::float, COALESCE(price_per_kg, 0)::float as price_per_kg, created_at, updated_at
            FROM raw_materials
            WHERE tenant_id = $1
            ORDER BY id ASC
            LIMIT $2 OFFSET $3
        `, [req.tenantId, pagination.limit, pagination.offset]);

        return sendPaginatedArray(res, req, result.rows, total, pagination);
    } catch (err) {
        res.status(500).json({ error: 'خطأ في جلب مخزون المواد الخام' });
    }
});

// إضافة مادة خام جديدة (أدمن فقط)
app.post('/api/materials', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const { name, quantity, unit, min_alert, category, price_per_kg, pricePerKg } = req.body;
        if (!name || !String(name).trim()) {
            return res.status(400).json({ error: 'اسم المادة الخام مطلوب' });
        }
        const qty = parseFloat(quantity) || 0;
        const u = String(unit || 'كجم').trim();
        const alert = parseFloat(min_alert) || 5.0;
        const cat = String(category || 'ingredients').trim();
        const kgPrice = Math.max(0, parseFloat(price_per_kg ?? pricePerKg) || 0);

        const inserted = await pool.query(`
            INSERT INTO raw_materials (tenant_id, name, quantity, unit, min_alert, category, price_per_kg)
            VALUES ($1, $2, $3, $4, $5, $6, $7)
            RETURNING id, name, category, quantity::float, unit, min_alert::float, COALESCE(price_per_kg, 0)::float as price_per_kg
        `, [req.tenantId, String(name).trim(), qty, u, alert, cat, kgPrice]);

        res.json({ success: true, material: inserted.rows[0] });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في إضافة المادة الخام' });
    }
});

// تعديل بيانات مادة خام (الاسم، الوحدة، حد التنبيه، الكمية المتاحة) - أدمن فقط
app.put('/api/materials/:id', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const id = parsePositiveInt(req.params.id);
        if (!id) return res.status(400).json({ error: 'معرف المادة غير صحيح' });
        const { name, quantity, unit, min_alert, category, price_per_kg, pricePerKg } = req.body;
        const qty = quantity !== undefined ? parseFloat(quantity) : null;
        const alert = min_alert !== undefined ? parseFloat(min_alert) : null;
        const rawKg = price_per_kg ?? pricePerKg;
        const kgPrice = rawKg !== undefined && rawKg !== null ? Math.max(0, parseFloat(rawKg)) : null;

        await pool.query(`
            UPDATE raw_materials
            SET name = COALESCE($1, name),
                quantity = COALESCE($2, quantity),
                unit = COALESCE($3, unit),
                min_alert = COALESCE($4, min_alert),
                category = COALESCE($5, category),
                price_per_kg = COALESCE($6, price_per_kg),
                updated_at = NOW()
            WHERE tenant_id = $7 AND id = $8
        `, [name?.trim() || null, qty !== null && !isNaN(qty) ? qty : null, unit?.trim() || null, alert !== null && !isNaN(alert) ? alert : null, category?.trim() || null, kgPrice !== null && !isNaN(kgPrice) ? kgPrice : null, req.tenantId, id]);

        res.json({ success: true, message: 'تم تحديث بيانات المادة الخام بنجاح' });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في تحديث المادة الخام' });
    }
});

// زيادة أو صرف كمية من المادة الخام (+ وارد / - استهلاك)
app.put('/api/materials/:id/adjust', isAuthenticated, async (req, res) => {
    try {
        const id = parsePositiveInt(req.params.id);
        if (!id) return res.status(400).json({ error: 'معرف المادة غير صحيح' });
        const delta = parseFloat(req.body.delta !== undefined ? req.body.delta : req.body.amount);
        if (isNaN(delta)) return res.status(400).json({ error: 'الكمية غير صحيحة' });

        const updated = await pool.query(`
            UPDATE raw_materials
            SET quantity = GREATEST(0, quantity + $1),
                updated_at = NOW()
            WHERE tenant_id = $2 AND id = $3
            RETURNING id, name, quantity::float, unit, min_alert::float
        `, [delta, req.tenantId, id]);

        res.json({ success: true, material: updated.rows[0] });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في تعديل كمية المخزن' });
    }
});

// حذف مادة خام من المخزن (أدمن فقط)
app.delete('/api/materials/:id', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const id = parsePositiveInt(req.params.id);
        if (!id) return res.status(400).json({ error: 'معرف المادة غير صحيح' });
        await pool.query(`
            DELETE FROM raw_materials
            WHERE tenant_id = $1 AND id = $2
        `, [req.tenantId, id]);

        res.json({ success: true, message: 'تم حذف المادة الخام' });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في حذف المادة الخام' });
    }
});

// ---------------- قواعد الخصم التلقائي من المخزن حسب القسم ----------------

async function deductRawMaterialsForOrder(client, tenantId, orderItems) {
    const categoryQty = new Map();
    for (const it of orderItems) {
        const cat = String(it.category || '').trim();
        const qty = Number(it.qty) || 0;
        if (!cat || qty <= 0) continue;
        categoryQty.set(cat, (categoryQty.get(cat) || 0) + qty);
    }
    if (categoryQty.size === 0) return [];

    const categories = Array.from(categoryQty.keys());
    const rulesRes = await client.query(`
        SELECT category, material_id, quantity_per_unit::float as qty_per_unit
        FROM category_material_rules
        WHERE tenant_id = $1 AND category = ANY($2::varchar[])
    `, [tenantId, categories]);
    if (rulesRes.rows.length === 0) return [];

    const matTotals = new Map();
    for (const r of rulesRes.rows) {
        const count = categoryQty.get(r.category) || 0;
        const amount = count * Number(r.qty_per_unit || 0);
        if (amount > 0) {
            matTotals.set(r.material_id, (matTotals.get(r.material_id) || 0) + amount);
        }
    }
    if (matTotals.size === 0) return [];

    const matIds = Array.from(matTotals.keys()).sort((a, b) => a - b);
    const lockedRes = await client.query(`
        SELECT id, quantity::float as qty
        FROM raw_materials
        WHERE tenant_id = $1 AND id = ANY($2::int[])
        ORDER BY id ASC
        FOR UPDATE
    `, [tenantId, matIds]);

    const deductions = [];
    for (const row of lockedRes.rows) {
        const requested = Number((matTotals.get(row.id) || 0).toFixed(3));
        if (requested <= 0) continue;
        const currentQty = Number(row.qty) || 0;
        const actualDeducted = Number(Math.min(currentQty, requested).toFixed(3));
        await client.query(`
            UPDATE raw_materials
            SET quantity = GREATEST(0, ROUND((quantity - $1)::numeric, 3)),
                updated_at = NOW()
            WHERE tenant_id = $2 AND id = $3
        `, [requested, tenantId, row.id]);
        if (actualDeducted > 0) {
            deductions.push({ material_id: row.id, quantity: actualDeducted });
        }
    }
    return deductions;
}

async function restoreRawMaterialsForOrder(client, tenantId, rawDeductions) {
    const deductions = typeof rawDeductions === 'string'
        ? (() => { try { return JSON.parse(rawDeductions); } catch (_) { return []; } })()
        : rawDeductions;
    if (!Array.isArray(deductions) || deductions.length === 0) return;

    const sorted = [...deductions]
        .filter((d) => parsePositiveInt(d?.material_id) && Number(d?.quantity) > 0)
        .sort((a, b) => Number(a.material_id) - Number(b.material_id));

    for (const d of sorted) {
        const matId = parsePositiveInt(d.material_id);
        const qty = Number(Number(d.quantity).toFixed(3));
        if (!matId || qty <= 0) continue;
        await client.query(`
            UPDATE raw_materials
            SET quantity = ROUND((quantity + $1)::numeric, 3),
                updated_at = NOW()
            WHERE tenant_id = $2 AND id = $3
        `, [qty, tenantId, matId]);
    }
}

// جلب قواعد الخصم التلقائي حسب القسم للفرع الحالي
app.get('/api/material-rules', isAuthenticated, async (req, res) => {
    try {
        const result = await pool.query(`
            SELECT
                r.id,
                r.category,
                r.material_id,
                r.quantity_per_unit::float as quantity_per_unit,
                m.name as material_name,
                m.unit
            FROM category_material_rules r
            JOIN raw_materials m ON m.id = r.material_id AND m.tenant_id = r.tenant_id
            WHERE r.tenant_id = $1
            ORDER BY r.category ASC, r.id ASC
        `, [req.tenantId]);
        res.json(result.rows);
    } catch (err) {
        res.status(500).json({ error: 'خطأ في جلب قواعد الخصم التلقائي' });
    }
});

// إضافة أو تحديث قاعدة خصم تلقائي لقسم (أدمن فقط)
app.post('/api/material-rules', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const category = String(req.body.category || '').trim();
        const materialId = parsePositiveInt(req.body.material_id ?? req.body.materialId);
        const qtyPerUnit = parseFloat(req.body.quantity_per_unit ?? req.body.quantityPerUnit);

        if (!category || category.length > 50 || !DRINK_CATEGORY_SET.has(category)) {
            return res.status(400).json({ error: INVALID_CATEGORY_MSG });
        }
        if (!materialId) {
            return res.status(400).json({ error: 'يرجى اختيار مادة خام صحيحة' });
        }
        if (isNaN(qtyPerUnit) || qtyPerUnit <= 0 || qtyPerUnit > 100000) {
            return res.status(400).json({ error: 'الكمية المخصومة يجب أن تكون أكبر من صفر' });
        }

        const matCheck = await pool.query(
            'SELECT id, name, unit FROM raw_materials WHERE tenant_id = $1 AND id = $2',
            [req.tenantId, materialId]
        );
        if (matCheck.rows.length === 0) {
            return res.status(404).json({ error: 'المادة الخام غير موجودة في مخزن هذا الفرع' });
        }

        const roundedQty = Number(qtyPerUnit.toFixed(3));
        const saved = await pool.query(`
            INSERT INTO category_material_rules (tenant_id, category, material_id, quantity_per_unit)
            VALUES ($1, $2, $3, $4)
            ON CONFLICT (tenant_id, category, material_id)
            DO UPDATE SET quantity_per_unit = EXCLUDED.quantity_per_unit, updated_at = NOW()
            RETURNING id, category, material_id, quantity_per_unit::float as quantity_per_unit
        `, [req.tenantId, category, materialId, roundedQty]);

        res.json({
            success: true,
            rule: {
                ...saved.rows[0],
                material_name: matCheck.rows[0].name,
                unit: matCheck.rows[0].unit,
            }
        });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في حفظ قاعدة الخصم التلقائي' });
    }
});

// حذف قاعدة خصم تلقائي (أدمن فقط)
app.delete('/api/material-rules/:id', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const id = parsePositiveInt(req.params.id);
        if (!id) return res.status(400).json({ error: 'معرف القاعدة غير صحيح' });
        await pool.query(
            'DELETE FROM category_material_rules WHERE tenant_id = $1 AND id = $2',
            [req.tenantId, id]
        );
        res.json({ success: true, message: 'تم حذف القاعدة بنجاح' });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في حذف قاعدة الخصم التلقائي' });
    }
});

// ---------------- إدارة طاقم العمل والموظفين والرواتب (Staff & Payroll Management) ----------------

// جلب قائمة موظفي الفرع الحالي مع حساب ملخص مستحقات الشهر الحالي (مع Pagination)
app.get('/api/staff', isAuthenticated, async (req, res) => {
    try {
        const pagination = parsePagination(req.query, 50, 100);
        const countQ = await pool.query('SELECT COUNT(*)::int as total FROM staff WHERE tenant_id = $1', [req.tenantId]);
        const total = countQ.rows[0]?.total || 0;

        const query = await pool.query(`
            SELECT 
                s.id, 
                s.name, 
                s.role, 
                s.phone, 
                s.national_id as "nationalId",
                COALESCE(s.fingerprint_id, '') as "fingerprintId", 
                s.salary::float, 
                s.salary_type as "salaryType", 
                s.shift_preference as "shiftPreference", 
                TO_CHAR(s.hire_date, 'YYYY-MM-DD') as "hireDate", 
                s.status, 
                s.notes,
                s.created_at as "createdAt",
                COALESCE((
                    SELECT SUM(amount)::float FROM staff_transactions 
                    WHERE staff_id = s.id AND type = 'advance' 
                    AND date >= DATE_TRUNC('month', CURRENT_DATE)
                ), 0) as "currentMonthAdvances",
                COALESCE((
                    SELECT SUM(amount)::float FROM staff_transactions 
                    WHERE staff_id = s.id AND type = 'bonus' 
                    AND date >= DATE_TRUNC('month', CURRENT_DATE)
                ), 0) as "currentMonthBonuses",
                COALESCE((
                    SELECT SUM(amount)::float FROM staff_transactions 
                    WHERE staff_id = s.id AND type = 'deduction' 
                    AND date >= DATE_TRUNC('month', CURRENT_DATE)
                ), 0) as "currentMonthDeductions"
            FROM staff s
            WHERE s.tenant_id = $1
            ORDER BY s.id ASC
            LIMIT $2 OFFSET $3
        `, [req.tenantId, pagination.limit, pagination.offset]);

        return sendPaginatedArray(res, req, query.rows, total, pagination);
    } catch (err) {
        console.error('Error fetching staff:', err);
        res.status(500).json({ error: 'خطأ في جلب بيانات الموظفين' });
    }
});

// إضافة موظف جديد (أدمن فقط)
app.post('/api/staff', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const { name, role, phone, national_id, nationalId, fingerprint_id, fingerprintId, salary, salary_type, salaryType, shift_preference, shiftPreference, notes } = req.body;
        const empName = (name || '').trim();
        if (!empName) return res.status(400).json({ error: 'اسم الموظف مطلوب' });

        const inserted = await pool.query(`
            INSERT INTO staff (
                tenant_id, name, role, phone, national_id, fingerprint_id, salary, 
                salary_type, shift_preference, notes
            )
            VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
            RETURNING id, name, role, phone, national_id as "nationalId", COALESCE(fingerprint_id, '') as "fingerprintId", salary::float, salary_type as "salaryType", shift_preference as "shiftPreference", status, notes
        `, [
            req.tenantId,
            empName,
            (role || 'باريستا').trim(),
            (phone || '').trim(),
            (national_id || nationalId || '').trim(),
            String(fingerprint_id ?? fingerprintId ?? '').trim() || null,
            parseFloat(salary || 0),
            salary_type || salaryType || 'monthly',
            shift_preference || shiftPreference || 'morning',
            notes || ''
        ]);

        res.json({ success: true, staff: inserted.rows[0] });
    } catch (err) {
        console.error('Error adding staff member:', err);
        res.status(500).json({ error: 'خطأ في إضافة الموظف' });
    }
});

// تعديل بيانات موظف (أدمن فقط)
app.put('/api/staff/:id', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const id = parsePositiveInt(req.params.id);
        if (!id) return res.status(400).json({ error: 'معرف الموظف غير صحيح' });
        const { name, role, phone, national_id, nationalId, fingerprint_id, fingerprintId, salary, salary_type, salaryType, shift_preference, shiftPreference, status, notes } = req.body;
        const fpVal = fingerprint_id !== undefined || fingerprintId !== undefined
            ? (String(fingerprint_id ?? fingerprintId ?? '').trim() || '')
            : null;

        const updated = await pool.query(`
            UPDATE staff 
            SET name = COALESCE($1, name),
                role = COALESCE($2, role),
                phone = COALESCE($3, phone),
                national_id = COALESCE($4, national_id),
                fingerprint_id = COALESCE($5, fingerprint_id),
                salary = COALESCE($6, salary),
                salary_type = COALESCE($7, salary_type),
                shift_preference = COALESCE($8, shift_preference),
                status = COALESCE($9, status),
                notes = COALESCE($10, notes),
                updated_at = NOW()
            WHERE tenant_id = $11 AND id = $12
            RETURNING id, name, role, phone, national_id as "nationalId", COALESCE(fingerprint_id, '') as "fingerprintId", salary::float, salary_type as "salaryType", shift_preference as "shiftPreference", status, notes
        `, [
            name ? String(name).trim() : null,
            role ? String(role).trim() : null,
            phone !== undefined ? String(phone).trim() : null,
            national_id !== undefined || nationalId !== undefined ? String(national_id || nationalId || '').trim() : null,
            fpVal,
            salary !== undefined ? parseFloat(salary) : null,
            salary_type || salaryType || null,
            shift_preference || shiftPreference || null,
            status || null,
            notes !== undefined ? notes : null,
            req.tenantId,
            id
        ]);

        if (updated.rowCount === 0) return res.status(404).json({ error: 'الموظف غير موجود' });
        res.json({ success: true, staff: updated.rows[0] });
    } catch (err) {
        console.error('Error updating staff member:', err);
        res.status(500).json({ error: 'خطأ في تحديث بيانات الموظف' });
    }
});

// حذف موظف (أدمن فقط)
app.delete('/api/staff/:id', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const id = parsePositiveInt(req.params.id);
        if (!id) return res.status(400).json({ error: 'معرف الموظف غير صحيح' });
        await pool.query(`
            DELETE FROM staff 
            WHERE tenant_id = $1 AND id = $2
        `, [req.tenantId, id]);

        res.json({ success: true, message: 'تم حذف الموظف بنجاح' });
    } catch (err) {
        console.error('Error deleting staff member:', err);
        res.status(500).json({ error: 'خطأ في حذف الموظف' });
    }
});

// جلب كشف حساب ومعاملات موظف (سلفيات، مكافآت، خصومات) مع Pagination
app.get('/api/staff/:id/transactions', isAuthenticated, hasPermission('canManagePayroll'), async (req, res) => {
    try {
        const id = parsePositiveInt(req.params.id);
        if (!id) return res.status(400).json({ error: 'معرف الموظف غير صحيح' });
        const pagination = parsePagination(req.query, 50, 100);

        const countQ = await pool.query(
            'SELECT COUNT(*)::int as total FROM staff_transactions WHERE tenant_id = $1 AND staff_id = $2',
            [req.tenantId, id]
        );
        const total = countQ.rows[0]?.total || 0;

        const query = await pool.query(`
            SELECT id, staff_id as "staffId", type, amount::float, TO_CHAR(date, 'YYYY-MM-DD') as date,
                   COALESCE(cycle_year, EXTRACT(YEAR FROM date)::int) as "cycleYear",
                   COALESCE(cycle_month, EXTRACT(MONTH FROM date)::int) as "cycleMonth",
                   notes, created_at as "createdAt"
            FROM staff_transactions
            WHERE tenant_id = $1 AND staff_id = $2
            ORDER BY date DESC, id DESC
            LIMIT $3 OFFSET $4
        `, [req.tenantId, id, pagination.limit, pagination.offset]);

        return sendPaginatedArray(res, req, query.rows, total, pagination);
    } catch (err) {
        res.status(500).json({ error: 'خطأ في جلب معاملات الموظف' });
    }
});

// تفاصيل دورة الراتب الشهرية لموظف (Monthly Payroll Cycle Summary from Ziyad)
app.get('/api/staff/:id/payroll', isAuthenticated, hasPermission('canManagePayroll'), async (req, res) => {
    try {
        const id = parsePositiveInt(req.params.id);
        if (!id) return res.status(400).json({ error: 'معرف الموظف غير صحيح' });
        const details = await getEmployeePayrollDetails(pool, req.tenantId, id, req.query.month, req.query.year);
        if (!details) return res.status(404).json({ error: 'الموظف غير موجود' });
        res.json(details);
    } catch (err) {
        res.status(500).json({ error: 'خطأ في جلب ملخص الراتب الشهري' });
    }
});

// تسجيل معاملة مالية لموظف (سلفة، مكافأة، خصم، صرف راتب) مع حارس منع تجاوز المستحق الشهري
app.post('/api/staff/:id/transactions', isAuthenticated, hasPermission('canManagePayroll'), async (req, res) => {
    try {
        const staffId = parsePositiveInt(req.params.id);
        if (!staffId) return res.status(400).json({ error: 'معرف الموظف غير صحيح' });
        const { type, amount, notes, date, month, year } = req.body;
        const txType = type || 'advance';
        const transAmount = parseFloat(amount);
        if (isNaN(transAmount) || transAmount <= 0) {
            return res.status(400).json({ error: 'المبلغ غير صحيح' });
        }

        const cycle = normalizeCycle(month, year, date);
        const details = await getEmployeePayrollDetails(pool, req.tenantId, staffId, cycle.month, cycle.year);
        if (!details) return res.status(404).json({ error: 'الموظف غير موجود' });

        const check = validatePayrollPayment(details.summary, txType, transAmount);
        if (!check.ok) {
            return res.status(400).json({ error: check.error });
        }

        const inserted = await pool.query(`
            INSERT INTO staff_transactions (tenant_id, staff_id, type, amount, date, cycle_year, cycle_month, notes)
            VALUES ($1, $2, $3, $4, COALESCE($5, CURRENT_DATE), $6, $7, $8)
            RETURNING id, staff_id as "staffId", type, amount::float, TO_CHAR(date, 'YYYY-MM-DD') as date,
                      cycle_year as "cycleYear", cycle_month as "cycleMonth", notes, created_at as "createdAt"
        `, [
            req.tenantId,
            staffId,
            txType,
            transAmount,
            date || null,
            cycle.year,
            cycle.month,
            notes || ''
        ]);

        res.json({ success: true, transaction: inserted.rows[0] });
    } catch (err) {
        console.error('Error recording staff transaction:', err);
        res.status(500).json({ error: 'خطأ في تسجيل المعاملة المالية للموظف' });
    }
});

// حذف معاملة مالية لموظف (أدمن فقط)
app.delete('/api/staff/transactions/:transId', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const transId = parsePositiveInt(req.params.transId);
        if (!transId) return res.status(400).json({ error: 'معرف المعاملة غير صحيح' });
        await pool.query(`
            DELETE FROM staff_transactions 
            WHERE tenant_id = $1 AND id = $2
        `, [req.tenantId, transId]);

        res.json({ success: true, message: 'تم حذف المعاملة المالية بنجاح' });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في حذف المعاملة المالية' });
    }
});

// ---------------- بصمة الموظفين وسجل الحضور والانصراف (Fingerprint Attendance) ----------------

async function recordAttendancePunch(dbClient, { tenantId, staffId = null, fingerprintId = '', timestamp = null, punchType = 'auto', source = 'manual', deviceSn = '', notes = '' }) {
    const punchTime = timestamp ? new Date(timestamp) : new Date();
    if (isNaN(punchTime.getTime())) {
        throw new Error('توقيت البصمة غير صالح');
    }
    const workDate = punchTime.toISOString().slice(0, 10);
    const cleanFp = String(fingerprintId || '').trim();

    let staffRow = null;
    if (staffId) {
        const sq = await dbClient.query('SELECT id, name, fingerprint_id FROM staff WHERE tenant_id = $1 AND id = $2', [tenantId, staffId]);
        staffRow = sq.rows[0] || null;
    } else if (cleanFp) {
        const sq = await dbClient.query('SELECT id, name, fingerprint_id FROM staff WHERE tenant_id = $1 AND fingerprint_id = $2 LIMIT 1', [tenantId, cleanFp]);
        staffRow = sq.rows[0] || null;
    }

    const resolvedStaffId = staffRow?.id || staffId || null;
    const resolvedFp = cleanFp || (staffRow?.fingerprint_id || '');
    const resolvedName = staffRow?.name || (resolvedFp ? `موظف #${resolvedFp}` : 'موظف غير مسجل');

    const existingQ = await dbClient.query(`
        SELECT * FROM staff_attendance
        WHERE tenant_id = $1
          AND work_date = $2
          AND COALESCE(staff_id, 0) = $3
          AND COALESCE(fingerprint_id, '') = $4
        LIMIT 1
    `, [tenantId, workDate, resolvedStaffId || 0, resolvedFp]);

    const existing = existingQ.rows[0];
    if (!existing) {
        const checkIn = punchType === 'out' ? null : punchTime;
        const checkOut = punchType === 'out' ? punchTime : null;
        const punches = [{ time: punchTime.toISOString(), type: punchType, source }];
        const inserted = await dbClient.query(`
            INSERT INTO staff_attendance (
                tenant_id, staff_id, fingerprint_id, staff_name, work_date,
                check_in, check_out, work_minutes, raw_punches, source, device_sn, notes
            )
            VALUES ($1, $2, $3, $4, $5, $6, $7, 0, $8::jsonb, $9, $10, $11)
            RETURNING *
        `, [
            tenantId, resolvedStaffId, resolvedFp, resolvedName, workDate,
            checkIn, checkOut, JSON.stringify(punches), source, deviceSn || null, notes || null
        ]);
        return inserted.rows[0];
    }

    let checkIn = existing.check_in ? new Date(existing.check_in) : null;
    let checkOut = existing.check_out ? new Date(existing.check_out) : null;
    if (punchType === 'in') {
        if (!checkIn || punchTime < checkIn) checkIn = punchTime;
    } else if (punchType === 'out') {
        if (!checkOut || punchTime > checkOut) checkOut = punchTime;
    } else {
        if (!checkIn) {
            checkIn = punchTime;
        } else if (punchTime < checkIn) {
            if (!checkOut) checkOut = checkIn;
            checkIn = punchTime;
        } else if (!checkOut || punchTime > checkOut) {
            checkOut = punchTime;
        }
    }

    const workMinutes = (checkIn && checkOut && checkOut > checkIn)
        ? Math.round((checkOut.getTime() - checkIn.getTime()) / 60000)
        : 0;

    const punches = Array.isArray(existing.raw_punches) ? existing.raw_punches : [];
    punches.push({ time: punchTime.toISOString(), type: punchType, source });

    const updated = await dbClient.query(`
        UPDATE staff_attendance
        SET staff_id = COALESCE($1, staff_id),
            staff_name = COALESCE($2, staff_name),
            check_in = $3,
            check_out = $4,
            work_minutes = $5,
            raw_punches = $6::jsonb,
            source = $7,
            device_sn = COALESCE(NULLIF($8, ''), device_sn),
            updated_at = NOW()
        WHERE id = $9
        RETURNING *
    `, [
        resolvedStaffId, resolvedName, checkIn, checkOut, workMinutes,
        JSON.stringify(punches), source, deviceSn || '', existing.id
    ]);
    return updated.rows[0];
}

// جلب سجل الحضور والانصراف
app.get('/api/attendance', isAuthenticated, async (req, res) => {
    try {
        const { startDate, endDate } = parseDateRange(req.query.startDate, req.query.endDate);
        const staffId = req.query.staffId ? parsePositiveInt(req.query.staffId) : null;
        const params = [req.tenantId];
        let where = 'WHERE a.tenant_id = $1';
        if (startDate) { params.push(startDate); where += ` AND a.work_date >= $${params.length}`; }
        if (endDate) { params.push(endDate); where += ` AND a.work_date <= $${params.length}`; }
        if (staffId) { params.push(staffId); where += ` AND a.staff_id = $${params.length}`; }

        const q = await pool.query(`
            SELECT
                a.id,
                a.staff_id as "staffId",
                COALESCE(s.name, a.staff_name, 'موظف غير معروف') as "staffName",
                COALESCE(a.fingerprint_id, s.fingerprint_id, '') as "fingerprintId",
                TO_CHAR(a.work_date, 'YYYY-MM-DD') as "workDate",
                a.check_in as "checkIn",
                a.check_out as "checkOut",
                COALESCE(a.work_minutes, 0)::int as "workMinutes",
                a.source,
                COALESCE(a.device_sn, '') as "deviceSn",
                COALESCE(a.notes, '') as notes
            FROM staff_attendance a
            LEFT JOIN staff s ON s.id = a.staff_id
            ${where}
            ORDER BY a.work_date DESC, a.check_in DESC NULLS LAST, a.id DESC
            LIMIT 200
        `, params);

        res.json(q.rows);
    } catch (err) {
        console.error('Error fetching attendance:', err);
        res.status(500).json({ error: 'خطأ في جلب سجل الحضور والانصراف' });
    }
});

// تسجيل بصمة حضور/انصراف يدوياً أو من تطبيق محلي
app.post('/api/attendance/punch', isAuthenticated, async (req, res) => {
    try {
        const staffId = req.body?.staffId ? parsePositiveInt(req.body.staffId) : null;
        const fingerprintId = String(req.body?.fingerprintId || req.body?.fingerprint_id || '').trim();
        const punchType = String(req.body?.type || 'auto').trim();
        const timestamp = req.body?.timestamp || null;

        if (!staffId && !fingerprintId) {
            return res.status(400).json({ error: 'يرجى تحديد الموظف أو رقم البصمة' });
        }

        const record = await recordAttendancePunch(pool, {
            tenantId: req.tenantId,
            staffId,
            fingerprintId,
            timestamp,
            punchType,
            source: 'manual',
            notes: req.body?.notes || '',
        });
        res.json({ success: true, attendance: record });
    } catch (err) {
        console.error('Error recording punch:', err);
        res.status(500).json({ error: err.message || 'خطأ في تسجيل البصمة' });
    }
});

// استيراد جماعي لملف البصمة (CSV / TSV / ZKTeco .dat / JSON)
app.post('/api/attendance/import', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const rawText = String(req.body?.rawText || req.body?.csv || '').trim();
        const records = Array.isArray(req.body?.records) ? req.body.records : [];
        const parsed = [...records];

        if (rawText) {
            const lines = rawText.split(/\r?\n/).map(l => l.trim()).filter(Boolean);
            for (const line of lines) {
                if (line.toLowerCase().includes('userid') || line.toLowerCase().includes('timestamp')) continue;
                const parts = line.split(/[\t,;]+/).map(p => p.trim()).filter(Boolean);
                if (parts.length >= 2) {
                    const fpId = parts[0];
                    const ts = parts[1].match(/^\d{4}-\d{2}-\d{2}$/) && parts[2] ? `${parts[1]} ${parts[2]}` : parts[1];
                    parsed.push({ fingerprintId: fpId, timestamp: ts });
                }
            }
        }

        if (parsed.length === 0) {
            return res.status(400).json({ error: 'لا توجد بيانات بصمة صالحة للاستيراد' });
        }

        let importedCount = 0;
        for (const item of parsed) {
            const fpId = String(item.fingerprintId || item.pin || item.userId || item.id || '').trim();
            const ts = item.timestamp || item.time || item.dateTime;
            if (!fpId || !ts) continue;
            await recordAttendancePunch(pool, {
                tenantId: req.tenantId,
                fingerprintId: fpId,
                timestamp: ts,
                punchType: item.type || 'auto',
                source: 'csv_import',
            });
            importedCount++;
        }

        await pool.query(
            `UPDATE fingerprint_devices SET last_sync_at = NOW(), updated_at = NOW() WHERE tenant_id = $1`,
            [req.tenantId]
        ).catch(() => {});

        res.json({ success: true, importedCount, message: `تم استيراد ${importedCount} حركة بصمة بنجاح` });
    } catch (err) {
        console.error('Error importing attendance:', err);
        res.status(500).json({ error: 'خطأ أثناء استيراد بيانات البصمة' });
    }
});

// جلب وحفظ إعدادات جهاز البصمة للفرع
app.get('/api/attendance/device-config', isAuthenticated, isAdmin, async (req, res) => {
    try {
        let q = await pool.query('SELECT * FROM fingerprint_devices WHERE tenant_id = $1 LIMIT 1', [req.tenantId]);
        if (q.rows.length === 0) {
            const generatedKey = crypto.randomBytes(16).toString('hex');
            q = await pool.query(`
                INSERT INTO fingerprint_devices (tenant_id, api_key)
                VALUES ($1, $2)
                ON CONFLICT (tenant_id) DO UPDATE SET updated_at = NOW()
                RETURNING *
            `, [req.tenantId, generatedKey]);
        }
        const d = q.rows[0];
        res.json({
            deviceName: d.device_name,
            brand: d.brand,
            ipAddress: d.ip_address || '',
            port: d.port || 4370,
            serialNumber: d.serial_number || '',
            apiKeySet: Boolean(d.api_key),
            isActive: d.is_active !== false,
            lastSyncAt: d.last_sync_at,
            webhookUrl: `${req.protocol}://${req.get('host')}/api/attendance/webhook`,
            admsUrl: `${req.protocol}://${req.get('host')}/iclock/cdata`,
        });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في جلب إعدادات جهاز البصمة' });
    }
});

app.put('/api/attendance/device-config', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const { deviceName, brand, ipAddress, port, serialNumber, isActive } = req.body || {};
        const existing = await pool.query('SELECT api_key FROM fingerprint_devices WHERE tenant_id = $1', [req.tenantId]);
        const apiKey = existing.rows[0]?.api_key || crypto.randomBytes(16).toString('hex');

        const q = await pool.query(`
            INSERT INTO fingerprint_devices (tenant_id, device_name, brand, ip_address, port, serial_number, api_key, is_active)
            VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
            ON CONFLICT (tenant_id) DO UPDATE SET
                device_name = COALESCE($2, fingerprint_devices.device_name),
                brand = COALESCE($3, fingerprint_devices.brand),
                ip_address = COALESCE($4, fingerprint_devices.ip_address),
                port = COALESCE($5, fingerprint_devices.port),
                serial_number = COALESCE($6, fingerprint_devices.serial_number),
                is_active = COALESCE($8, fingerprint_devices.is_active),
                updated_at = NOW()
            RETURNING *
        `, [
            req.tenantId,
            deviceName || 'جهاز البصمة الرئيسي',
            brand || 'ZKTeco',
            ipAddress || '',
            parseInt(port, 10) || 4370,
            serialNumber || '',
            apiKey,
            typeof isActive === 'boolean' ? isActive : true
        ]);

        const saved = q.rows[0];
        const { api_key, ...safeConfig } = saved;
        res.json({ success: true, config: { ...safeConfig, apiKeySet: Boolean(api_key) } });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في حفظ إعدادات جهاز البصمة' });
    }
});

// Webhook مباشر لاستقبال البصمة من جهاز الشبكة أو برنامج وسيط (Bridge)
app.post('/api/attendance/device-config/rotate-key', isAuthenticated, isAdmin, async (req, res) => {
    try {
        const apiKey = crypto.randomBytes(32).toString('hex');
        const updated = await pool.query(`
            INSERT INTO fingerprint_devices (tenant_id, api_key)
            VALUES ($1, $2)
            ON CONFLICT (tenant_id) DO UPDATE SET api_key = $2, updated_at = NOW()
            RETURNING id
        `, [req.tenantId, apiKey]);
        res.json({ success: true, apiKey, apiKeySet: true });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في تجديد مفتاح جهاز البصمة' });
    }
});

app.post('/api/attendance/webhook', async (req, res) => {
    try {
        const apiKey = String(req.headers['x-device-key'] || req.query.key || req.body?.apiKey || '').trim();
        const serialNumber = String(req.body?.serialNumber || req.body?.sn || req.query.sn || '').trim();
        if (!apiKey) {
            return res.status(401).json({ error: 'مفتاح الجهاز (x-device-key) مطلوب' });
        }

        const devQ = await pool.query(
            `SELECT * FROM fingerprint_devices WHERE is_active = TRUE AND api_key <> '' AND api_key = $1 LIMIT 1`,
            [apiKey]
        );
        if (devQ.rows.length === 0) {
            return res.status(403).json({ error: 'جهاز البصمة غير مصرح به' });
        }
        const dev = devQ.rows[0];
        const punches = Array.isArray(req.body?.punches) ? req.body.punches : [req.body];
        let count = 0;
        for (const p of punches) {
            const fpId = String(p?.fingerprintId || p?.pin || p?.userId || '').trim();
            if (!fpId) continue;
            await recordAttendancePunch(pool, {
                tenantId: dev.tenant_id,
                fingerprintId: fpId,
                timestamp: p?.timestamp || p?.time || null,
                punchType: p?.type || 'auto',
                source: 'device_push',
                deviceSn: dev.serial_number || serialNumber,
            });
            count++;
        }
        await pool.query('UPDATE fingerprint_devices SET last_sync_at = NOW() WHERE id = $1', [dev.id]);
        res.json({ success: true, processed: count });
    } catch (err) {
        console.error('Webhook attendance error:', err);
        res.status(500).json({ error: 'خطأ في معالجة بصمة الجهاز' });
    }
});

// دعم بروتوكول ZKTeco ADMS / iClock Push مباشرة
app.get('/iclock/cdata', (req, res) => {
    res.type('text/plain').send('GET OPTION FROM: ' + (req.query.SN || '') + '\nStamp=0\nOpStamp=0\nErrorDelay=30\nDelay=10\nRealtime=1\n');
});

app.post('/iclock/cdata', express.text({ type: '*/*', limit: '2mb' }), async (req, res) => {
    try {
        const sn = String(req.query.SN || '').trim();
        const table = String(req.query.table || '').trim().toUpperCase();
        if (!sn) return res.status(400).type('text/plain').send('ERR');

        const devQ = await pool.query('SELECT * FROM fingerprint_devices WHERE is_active = TRUE AND serial_number = $1 LIMIT 1', [sn]);
        if (devQ.rows.length === 0) return res.status(403).type('text/plain').send('UNKNOWN DEVICE');
        const dev = devQ.rows[0];

        if (table === 'ATTLOG' && typeof req.body === 'string') {
            const lines = req.body.split(/\r?\n/).map(l => l.trim()).filter(Boolean);
            for (const line of lines) {
                const cols = line.split('\t');
                if (cols.length >= 2) {
                    const fpId = cols[0].trim();
                    const ts = cols[1].trim();
                    await recordAttendancePunch(pool, {
                        tenantId: dev.tenant_id,
                        fingerprintId: fpId,
                        timestamp: ts,
                        source: 'zkteco_adms',
                        deviceSn: sn,
                    });
                }
            }
            await pool.query('UPDATE fingerprint_devices SET last_sync_at = NOW() WHERE id = $1', [dev.id]);
        }
        res.type('text/plain').send('OK');
    } catch (err) {
        console.error('ADMS error:', err);
        res.status(500).type('text/plain').send('ERR');
    }
});

// ---------------- إتمام الطلبات والفواتير (Checkout & Orders) ----------------

app.post('/api/checkout', isAuthenticated, async (req, res) => {
    const client = await pool.connect();
    try {
        const {
            table, items, subtotal, tax, total, paymentType,
            discountAmount, discountValue, discountIsPercent, discountType, taxRate, taxEnabled,
            priceType, customerName, customerPhone, dueDate, initialPayment,
        } = req.body;
        if (!items || items.length === 0) {
            return res.status(400).json({ error: 'السلة فارغة' });
        }

        const requestedPriceOverride = Array.isArray(items) && items.some((item) =>
            item?.useCustomPrice === true || item?.use_custom_price === true ||
            Number(item?.itemDiscount ?? item?.item_discount ?? 0) > 0
        );
        const canOverridePrices = req.session?.role === 'admin' || req.session?.role === 'super_admin' ||
            normalizePermissions(req.session?.permissions, req.session?.role).canGiveDiscount === true;
        if ((Number(discountAmount) > 0 || Number(discountValue) > 0 || requestedPriceOverride) && !canOverridePrices) {
            return res.status(403).json({ error: 'ليس لديك صلاحية منح خصومات أو تعديل أسعار الأصناف' });
        }

        // التحقق من وجود شيفت نشط للفرع
        const shiftQ = await client.query(`
            SELECT * FROM shifts 
            WHERE tenant_id = $1 AND is_active = TRUE 
            ORDER BY start_time DESC LIMIT 1
        `, [req.tenantId]);

        if (shiftQ.rows.length === 0) {
            return res.status(400).json({ error: 'يجب بدء الشيفت أولاً قبل تسجيل أي فاتورة' });
        }

        const activeShift = shiftQ.rows[0];
        await client.query('BEGIN');
        await lockAndCheckTableAvailability(client, req.tenantId, table || 'طاولة 1');

        const { order } = await processOrderCheckoutTransaction({
            client,
            tenantId: req.tenantId,
            activeShift,
            table: table || 'طاولة 1',
            paymentType: paymentType || 'كاش',
            items,
            subtotal,
            tax,
            total,
            discountAmount,
            discountValue,
            discountIsPercent,
            discountType,
            taxRate,
            taxEnabled,
            priceType,
            customerName,
            customerPhone,
            dueDate,
            initialPayment,
            allowPriceOverrides: canOverridePrices,
            createdBy: req.session?.user || null,
            deductRawMaterialsForOrder,
        });

        await client.query('COMMIT');
        res.json({ success: true, order });
    } catch (err) {
        await client.query('ROLLBACK');
        console.error('Error completing order:', err);
        const statusCode = err.statusCode || 500;
        res.status(statusCode).json({ error: err.statusCode ? err.message : 'حدث خطأ أثناء إتمام الطلب' });
    } finally {
        client.release();
    }
});

// جلب طلبات المطبخ قيد الانتظار والتحضير للفرع الحالي (من الكاشير والمنيو معاً)
app.get('/api/kitchen/orders', isAuthenticated, async (req, res) => {
    try {
        const result = await pool.query(`
            SELECT
                order_id as id,
                table_name as table,
                payment_type as "paymentType",
                items,
                total::float,
                COALESCE(paid_amount, 0)::float as "paidAmount",
                time_str as time,
                COALESCE(kitchen_status, 'pending') as "kitchenStatus",
                barista_name as "baristaName",
                kitchen_accepted_at as "acceptedAt"
            FROM orders
            WHERE tenant_id = $1 AND COALESCE(kitchen_status, 'pending') IN ('pending', 'accepted')
            ORDER BY CASE WHEN COALESCE(kitchen_status, 'pending') = 'pending' THEN 0 ELSE 1 END ASC, date_full ASC, id ASC
            LIMIT 100
        `, [req.tenantId]);
        res.json(result.rows);
    } catch (err) {
        res.status(500).json({ error: 'خطأ في جلب طلبات المطبخ' });
    }
});

// تحديد اسم الباريستا على الطلب مباشرة من قائمة الباريستا
app.post('/api/kitchen/orders/:orderId/barista', isAuthenticated, async (req, res) => {
    try {
        const orderId = String(req.params.orderId || '').trim();
        const baristaName = String(req.body?.baristaName || '').trim().slice(0, 100);
        if (!orderId) return res.status(400).json({ error: 'رقم الطلب غير صحيح' });
        if (!baristaName) return res.status(400).json({ error: 'يرجى اختيار اسم الباريستا' });

        const updated = await pool.query(`
            UPDATE orders
            SET barista_name = $3
            WHERE tenant_id = $1 AND order_id = $2
            RETURNING order_id as "orderId", barista_name as "baristaName"
        `, [req.tenantId, orderId, baristaName]);

        if (updated.rows.length === 0) return res.status(404).json({ error: 'الطلب غير موجود' });
        res.json({ success: true, order: updated.rows[0] });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في تحديد اسم الباريستا' });
    }
});

// إرسال طلب حالي للطباعة المباشرة عبر طابور المطبخ
app.post('/api/kitchen/orders/:orderId/print', isAuthenticated, async (req, res) => {
    try {
        const orderId = String(req.params.orderId || '').trim();
        if (!orderId) return res.status(400).json({ error: 'رقم الطلب غير صحيح' });

        const ordQ = await pool.query(
            `SELECT id, order_id, shift_order_number, table_name, time_str, payment_type,
                    customer_name, barista_name, items, cafe_name
             FROM orders
             WHERE tenant_id = $1 AND order_id = $2
             LIMIT 1`,
            [req.tenantId, orderId]
        );
        if (ordQ.rows.length === 0) return res.status(404).json({ error: 'الطلب غير موجود' });
        const o = ordQ.rows[0];

        const tRes = await pool.query(`SELECT kitchen_printer_last_seen FROM tenants WHERE id = $1`, [req.tenantId]);
        const job = await enqueueKitchenPrintJobIfEnabled(pool, {
            tenantId: req.tenantId,
            orderId: o.id,
            force: true,
            ticketPayload: buildKitchenTicketPayload({
                orderId: o.order_id,
                shiftOrderNumber: o.shift_order_number,
                table: o.table_name,
                time: o.time_str,
                customerName: o.customer_name || '',
                baristaName: o.barista_name || '',
                paymentType: o.payment_type || '',
                items: o.items,
                cafeName: o.cafe_name || 'ASCS Cafe',
            }),
        });
        const connected = isBridgeConnected(tRes.rows[0]?.kitchen_printer_last_seen);
        res.json({
            success: true,
            jobId: job?.id || null,
            bridgeConnected: connected,
            message: connected
                ? `تم إرسال تذكرة الطلب #${orderId} لطابعة المطبخ مباشرة.`
                : `تمت إضافة تذكرة الطلب #${orderId} لطابور الطباعة المباشرة.`,
        });
    } catch (err) {
        res.status(500).json({ error: 'تعذر إرسال تذكرة الطلب للطباعة' });
    }
});

// بوابة وكيل الطباعة المحلي (Local Print Agent Polling & Acknowledgement)
app.get('/api/print-agent/jobs', async (req, res) => {
    const printKey = String(req.headers['x-print-key'] || '').trim();
    if (!printKey) {
        return res.status(401).json({ error: 'مفتاح وكيل الطباعة مطلوب (x-print-key)' });
    }

    const client = await pool.connect();
    try {
        await client.query('BEGIN');
        const tQ = await client.query(
            `UPDATE tenants
             SET kitchen_printer_last_seen = NOW()
             WHERE kitchen_printer_key = $1 AND kitchen_printer_key <> ''
             RETURNING id, name,
                       COALESCE(kitchen_printer_enabled, FALSE) as "printerEnabled",
                       COALESCE(kitchen_print_mode, 'browser') as "printMode",
                       COALESCE(kitchen_printer_type, 'network') as "printerType",
                       COALESCE(kitchen_printer_target, '') as "printerTarget"`,
            [printKey]
        );
        if (tQ.rows.length === 0) {
            await client.query('ROLLBACK');
            return res.status(403).json({ error: 'مفتاح وكيل الطباعة غير صالح' });
        }
        const tenant = tQ.rows[0];

        const claimed = await client.query(
            `WITH next_jobs AS (
                 SELECT id FROM kitchen_print_jobs
                 WHERE tenant_id = $1
                   AND (
                       status = 'pending'
                       OR (status = 'printing' AND created_at < NOW() - INTERVAL '60 seconds' AND attempts < 3)
                   )
                 ORDER BY id ASC
                 LIMIT 5
                 FOR UPDATE SKIP LOCKED
             )
             UPDATE kitchen_print_jobs j
             SET status = 'printing', attempts = j.attempts + 1
             FROM next_jobs
             WHERE j.id = next_jobs.id
             RETURNING j.id, j.order_id as "orderId", j.payload, j.attempts, j.created_at as "createdAt"`,
            [tenant.id]
        );

        await client.query('COMMIT');
        res.json({
            success: true,
            tenantName: tenant.name,
            printerEnabled: tenant.printerEnabled === true,
            printMode: tenant.printMode,
            printerType: tenant.printerType,
            printerTarget: tenant.printerTarget,
            jobs: claimed.rows,
        });
    } catch (err) {
        await client.query('ROLLBACK').catch(() => {});
        console.error('Error in GET /api/print-agent/jobs:', err);
        res.status(500).json({ error: 'خطأ في جلب مهام الطباعة' });
    } finally {
        client.release();
    }
});

app.post('/api/print-agent/jobs/:jobId/ack', async (req, res) => {
    try {
        const printKey = String(req.headers['x-print-key'] || '').trim();
        const jobId = parsePositiveInt(req.params.jobId);
        if (!printKey) return res.status(401).json({ error: 'مفتاح وكيل الطباعة مطلوب' });
        if (!jobId) return res.status(400).json({ error: 'معرف المهمة غير صالح' });

        const tQ = await pool.query(
            `UPDATE tenants SET kitchen_printer_last_seen = NOW() WHERE kitchen_printer_key = $1 RETURNING id`,
            [printKey]
        );
        if (tQ.rows.length === 0) return res.status(403).json({ error: 'مفتاح غير صالح' });

        const success = req.body?.success !== false;
        const errorMsg = String(req.body?.error || '').trim().slice(0, 500);
        const upd = await pool.query(
            `UPDATE kitchen_print_jobs
             SET status = $1,
                 last_error = $2,
                 printed_at = CASE WHEN $1 = 'printed' THEN NOW() ELSE printed_at END
             WHERE id = $3 AND tenant_id = $4
             RETURNING id, status`,
            [success ? 'printed' : 'failed', success ? '' : errorMsg, jobId, tQ.rows[0].id]
        );
        if (upd.rows.length === 0) return res.status(404).json({ error: 'مهمة الطباعة غير موجودة' });
        res.json({ success: true, job: upd.rows[0] });
    } catch (err) {
        res.status(500).json({ error: 'تعذر تحديث حالة مهمة الطباعة' });
    }
});

// استلام الطلب من الباريستا وتحديد اسمه
app.post('/api/kitchen/orders/:orderId/accept', isAuthenticated, async (req, res) => {
    try {
        const orderId = String(req.params.orderId || '').trim();
        const baristaName = String(req.body?.baristaName || req.session?.user || '').trim().slice(0, 100);
        if (!orderId) return res.status(400).json({ error: 'رقم الطلب غير صحيح' });
        if (!baristaName) return res.status(400).json({ error: 'يرجى تحديد اسم الباريستا أولاً' });

        const updated = await pool.query(`
            UPDATE orders
            SET kitchen_status = 'accepted',
                barista_name = $3,
                kitchen_accepted_at = NOW()
            WHERE tenant_id = $1 AND order_id = $2 AND COALESCE(kitchen_status, 'pending') = 'pending'
            RETURNING order_id as "orderId", kitchen_status as status, barista_name as "baristaName"
        `, [req.tenantId, orderId, baristaName]);

        if (updated.rows.length === 0) {
            const exists = await pool.query(
                `SELECT kitchen_status FROM orders WHERE tenant_id = $1 AND order_id = $2`,
                [req.tenantId, orderId]
            );
            if (exists.rows.length === 0) return res.status(404).json({ error: 'الطلب غير موجود' });
            return res.status(400).json({ error: 'تم استلام الطلب أو تجهيزه بالفعل' });
        }
        res.json({ success: true, order: updated.rows[0] });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في استلام الطلب' });
    }
});

// تحديد الطلب كجاهز من شاشة المطبخ لإشعار العميل
app.post('/api/kitchen/orders/:orderId/ready', isAuthenticated, async (req, res) => {
    try {
        const orderId = String(req.params.orderId || '').trim();
        const baristaName = String(req.body?.baristaName || '').trim().slice(0, 100);
        if (!orderId) return res.status(400).json({ error: 'رقم الطلب غير صحيح' });

        const updated = await pool.query(`
            UPDATE orders
            SET kitchen_status = 'ready',
                kitchen_ready_at = NOW(),
                barista_name = COALESCE(NULLIF($3, ''), barista_name)
            WHERE tenant_id = $1 AND order_id = $2
            RETURNING order_id as "orderId", kitchen_status as status, barista_name as "baristaName"
        `, [req.tenantId, orderId, baristaName]);

        if (updated.rows.length === 0) {
            return res.status(404).json({ error: 'الطلب غير موجود' });
        }
        res.json({ success: true, order: updated.rows[0] });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في تحديث حالة تجهيز الطلب' });
    }
});

// جلب سجل فواتير الفرع الحالي (مع Pagination وفلتر التاريخ)
app.get('/api/orders', isAuthenticated, async (req, res) => {
    try {
        const pagination = parsePagination(req.query, 50, 100);
        const { startDate, endDate } = parseDateRange(req.query.startDate, req.query.endDate);
        const params = [req.tenantId];
        let where = 'WHERE tenant_id = $1';
        if (startDate) { params.push(startDate); where += ` AND date_full >= $${params.length}`; }
        if (endDate) { params.push(endDate); where += ` AND date_full <= $${params.length}`; }

        const countQ = await pool.query(`SELECT COUNT(*)::int as total FROM orders ${where}`, params);
        const total = countQ.rows[0]?.total || 0;

        const orders = await pool.query(`
            SELECT 
                order_id as "orderId", table_name as table, items, subtotal::float, 
                COALESCE(discount_amount, 0)::float as "discountAmount",
                COALESCE(discount_value, 0)::float as "discountValue",
                COALESCE(discount_type, 'percent') as "discountType",
                COALESCE(tax_rate, 0.10)::float as "taxRate",
                tax::float, total::float,
                COALESCE(returned_amount, 0)::float as "returnedAmount",
                COALESCE(paid_amount, total)::float as "paidAmount",
                COALESCE(is_paid, TRUE) as "isPaid",
                TO_CHAR(due_date, 'YYYY-MM-DD') as "dueDate",
                customer_name as "customerName", customer_phone as "customerPhone",
                COALESCE(price_type, 'RETAIL') as "priceType",
                date_full as "dateFull", time_str as time, 
                payment_type as "paymentType", shift_type as "shiftType", 
                employee_name as "employeeName", shift_order_number as "shiftOrderNumber",
                COALESCE(kitchen_status, 'pending') as "kitchenStatus",
                barista_name as "baristaName"
            FROM orders
            ${where}
            ORDER BY date_full DESC
            LIMIT $${params.length + 1} OFFSET $${params.length + 2}
        `, [...params, pagination.limit, pagination.offset]);

        return sendPaginatedArray(res, req, orders.rows, total, pagination);
    } catch (err) {
        res.status(500).json({ error: 'خطأ في جلب سجل الطلبات' });
    }
});

// تصدير سجل الفواتير إلى Excel
app.get('/api/orders/export/excel', isAuthenticated, async (req, res) => {
    try {
        const { startDate, endDate } = parseDateRange(req.query.startDate, req.query.endDate);
        const params = [req.tenantId];
        let where = 'WHERE tenant_id = $1';
        if (startDate) { params.push(startDate); where += ` AND date_full >= $${params.length}`; }
        if (endDate) { params.push(endDate); where += ` AND date_full <= $${params.length}`; }

        const ordQ = await pool.query(
            `SELECT order_id as "orderId", shift_order_number as "shiftOrderNumber", table_name as table, items,
                    payment_type as "paymentType", employee_name as "employeeName", subtotal::float,
                    COALESCE(discount_amount, 0)::float as "discountAmount", tax::float, total::float,
                    COALESCE(returned_amount, 0)::float as "returnedAmount", date_full as "dateFull"
             FROM orders ${where} ORDER BY date_full DESC LIMIT 1000`,
            params
        );
        const tQ = await pool.query('SELECT name FROM tenants WHERE id = $1', [req.tenantId]);
        const buf = await buildOrdersExcelBuffer({ orders: ordQ.rows, tenantName: tQ.rows[0]?.name || 'ASCS Cafe' });
        res.setHeader('Content-Type', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
        res.setHeader('Content-Disposition', 'attachment; filename="orders-export.xlsx"');
        res.send(Buffer.from(buf));
    } catch (err) {
        res.status(500).json({ error: 'خطأ في تصدير الفواتير إلى Excel' });
    }
});

// إلغاء فاتورة وإرجاع كمياتها للمخزن (أدمن فقط)
// تعديل طلب قبل استلام الباريستا له (فقط عندما تكون الحالة pending)
app.put('/api/orders/:orderId', isAuthenticated, async (req, res) => {
    const client = await pool.connect();
    try {
        const orderId = String(req.params.orderId || '').trim();
        const { table, paymentType, items, customerName, customerPhone } = req.body || {};
        if (!orderId) return res.status(400).json({ error: 'رقم الطلب غير صحيح' });
        if (!Array.isArray(items) || items.length === 0) {
            return res.status(400).json({ error: 'يجب أن يحتوي الطلب على صنف واحد على الأقل' });
        }

        await client.query('BEGIN');

        const ordQ = await client.query(
            `SELECT * FROM orders WHERE tenant_id = $1 AND order_id = $2 FOR UPDATE`,
            [req.tenantId, orderId]
        );
        if (ordQ.rows.length === 0) {
            await client.query('ROLLBACK');
            return res.status(404).json({ error: 'الطلب غير موجود' });
        }

        const existing = ordQ.rows[0];
        if ((existing.kitchen_status || 'pending') !== 'pending') {
            await client.query('ROLLBACK');
            return res.status(400).json({ error: 'لا يمكن تعديل الطلب بعد استلامه من الباريستا' });
        }

        const requestedPriceOverride = items.some((item) => item?.useCustomPrice === true || item?.use_custom_price === true || Number(item?.itemDiscount ?? item?.item_discount ?? 0) > 0);
        const canOverridePrices = req.session?.role === 'admin' || req.session?.role === 'super_admin' ||
            normalizePermissions(req.session?.permissions, req.session?.role).canGiveDiscount === true;
        if (requestedPriceOverride && !canOverridePrices) {
            await client.query('ROLLBACK');
            return res.status(403).json({ error: 'ليس لديك صلاحية منح خصومات أو تعديل أسعار الأصناف' });
        }

        await lockAndCheckTableAvailability(client, req.tenantId, table || existing.table_name, existing.id);
        const oldItems = typeof existing.items === 'string' ? JSON.parse(existing.items) : (existing.items || []);
        for (const it of oldItems) {
            const pId = parseInt(it.id, 10);
            const qty = parseInt(it.qty, 10);
            if (Number.isFinite(pId) && Number.isFinite(qty) && qty > 0) {
                await client.query(
                    `UPDATE products SET stock = stock + $1 WHERE tenant_id = $2 AND product_code = $3`,
                    [qty, req.tenantId, pId]
                );
            }
        }
        await restoreRawMaterialsForOrder(client, req.tenantId, existing.material_deductions);

        const normalizedItems = [];
        let subtotal = 0;
        for (const it of items) {
            const qty = parseInt(it.qty, 10);
            const pId = parseInt(it.id, 10);
            if (!Number.isFinite(qty) || qty <= 0 || !Number.isFinite(pId)) {
                await client.query('ROLLBACK');
                return res.status(400).json({ error: 'بيانات الأصناف غير صالحة' });
            }
            const productQ = await client.query(
                `SELECT product_code, name, category, price::float, cost_price::float,
                        COALESCE(wholesale_price, 0)::float as wholesale_price,
                        COALESCE(wholesale_of_wholesale_price, 0)::float as wholesale_of_wholesale_price
                 FROM products WHERE tenant_id = $1 AND product_code = $2 FOR UPDATE`,
                [req.tenantId, pId]
            );
            const product = productQ.rows[0];
            const isSyntheticNote = pId === 9999 && String(it.name || '').startsWith('ملاحظة:');
            if (!product && !isSyntheticNote) {
                await client.query('ROLLBACK');
                return res.status(400).json({ error: 'أحد الأصناف غير موجود في الفرع الحالي' });
            }
            const linePricing = isSyntheticNote
                ? { unitPrice: 0, netUnitPrice: 0, itemDiscount: 0, itemCost: 0, priceType: 'RETAIL', useCustomPrice: false }
                : resolveCheckoutLinePrice(product, it, { allowPriceOverrides: canOverridePrices, fallbackPriceType: existing.price_type || 'RETAIL' });
            subtotal += linePricing.netUnitPrice * qty;

            normalizedItems.push({
                id: pId,
                name: product?.name || String(it.name || ''),
                price: linePricing.netUnitPrice,
                original_price: linePricing.unitPrice,
                costPrice: linePricing.itemCost,
                category: product?.category || String(it.category || ''),
                qty,
                note: String(it.note || ''),
                useCustomPrice: linePricing.useCustomPrice,
                customPrice: linePricing.useCustomPrice ? linePricing.unitPrice : null,
                itemDiscount: linePricing.itemDiscount,
                priceType: linePricing.priceType,
            });

            await client.query(
                `UPDATE products SET stock = stock - $1 WHERE tenant_id = $2 AND product_code = $3`,
                [qty, req.tenantId, pId]
            );
        }

        const newDeductions = await deductRawMaterialsForOrder(client, req.tenantId, normalizedItems);

        const discountType = existing.discount_type || 'percent';
        const discountVal = Number(existing.discount_value || 0);
        let discountAmount = 0;
        if (discountVal > 0) {
            discountAmount = discountType === 'percent'
                ? Math.min(subtotal, subtotal * (discountVal / 100))
                : Math.min(subtotal, discountVal);
        }
        const afterDiscount = Math.max(0, subtotal - discountAmount);
        const taxRate = Number(existing.tax_rate ?? 0.10);
        const hadTax = Number(existing.tax || 0) > 0;
        const tax = hadTax ? Number((afterDiscount * taxRate).toFixed(2)) : 0;
        const total = Number((afterDiscount + tax).toFixed(2));
        const newPaidAmount = existing.is_paid !== false ? total : Number(existing.paid_amount || 0);

        const updQ = await client.query(`
            UPDATE orders
            SET table_name = $3,
                payment_type = $4,
                items = $5::jsonb,
                subtotal = $6,
                discount_amount = $7,
                tax = $8,
                total = $9,
                paid_amount = $10,
                material_deductions = $11::jsonb,
                customer_name = COALESCE($12, customer_name),
                customer_phone = COALESCE($13, customer_phone)
            WHERE tenant_id = $1 AND order_id = $2
            RETURNING
                order_id as "orderId", table_name as table, items, subtotal::float,
                COALESCE(discount_amount, 0)::float as "discountAmount",
                COALESCE(discount_value, 0)::float as "discountValue",
                COALESCE(discount_type, 'percent') as "discountType",
                COALESCE(tax_rate, 0.10)::float as "taxRate",
                tax::float, total::float,
                COALESCE(returned_amount, 0)::float as "returnedAmount",
                COALESCE(paid_amount, total)::float as "paidAmount",
                COALESCE(is_paid, TRUE) as "isPaid",
                TO_CHAR(due_date, 'YYYY-MM-DD') as "dueDate",
                customer_name as "customerName", customer_phone as "customerPhone",
                COALESCE(price_type, 'RETAIL') as "priceType",
                date_full as "dateFull", time_str as time,
                payment_type as "paymentType", shift_type as "shiftType",
                employee_name as "employeeName", shift_order_number as "shiftOrderNumber",
                COALESCE(kitchen_status, 'pending') as "kitchenStatus",
                barista_name as "baristaName"
        `, [
            req.tenantId,
            orderId,
            String(table || existing.table_name || 'طاولة 1').trim(),
            String(paymentType || existing.payment_type || 'كاش').trim(),
            JSON.stringify(normalizedItems),
            subtotal,
            discountAmount,
            tax,
            total,
            newPaidAmount,
            JSON.stringify(newDeductions),
            customerName !== undefined ? (customerName ? String(customerName).trim() : null) : null,
            customerPhone !== undefined ? (customerPhone ? String(customerPhone).trim() : null) : null,
        ]);

        await client.query('COMMIT');
        res.json({ success: true, order: updQ.rows[0] });
    } catch (err) {
        await client.query('ROLLBACK');
        console.error('Error updating order:', err);
        res.status(500).json({ error: 'خطأ أثناء تعديل الطلب' });
    } finally {
        client.release();
    }
});

app.delete('/api/orders/:orderId', isAuthenticated, isAdmin, async (req, res) => {
    const client = await pool.connect();
    try {
        const { orderId } = req.params;
        await client.query('BEGIN');

        const ordQ = await client.query(`
            SELECT * FROM orders WHERE tenant_id = $1 AND order_id = $2 FOR UPDATE
        `, [req.tenantId, orderId]);

        if (ordQ.rows.length === 0) {
            await client.query('ROLLBACK');
            return res.status(404).json({ error: 'الطلب غير موجود' });
        }

        const order = ordQ.rows[0];
        const items = typeof order.items === 'string' ? JSON.parse(order.items) : order.items;

        // إرجاع الكميات للمخزن
        for (const item of items) {
            await client.query(`
                UPDATE products 
                SET stock = stock + $1 
                WHERE tenant_id = $2 AND product_code = $3
            `, [parseInt(item.qty, 10), req.tenantId, parseInt(item.id, 10)]);
        }

        // إرجاع المواد الخام المخصومة تلقائياً لهذه الفاتورة
        await restoreRawMaterialsForOrder(client, req.tenantId, order.material_deductions);

        // حذف الطلب
        await client.query(`
            DELETE FROM orders WHERE tenant_id = $1 AND order_id = $2
        `, [req.tenantId, orderId]);

        await client.query('COMMIT');
        res.json({ success: true, message: 'تم إلغاء الفاتورة وإعادة الكميات للمخزن بنجاح' });
    } catch (err) {
        await client.query('ROLLBACK');
        res.status(500).json({ error: 'خطأ أثناء إلغاء الطلب' });
    } finally {
        client.release();
    }
});

// ---------------- التقارير والأرباح وتحليل البيانات (Reports & Data Analysis) ----------------

async function computeReportsPayload(tenantId, { startDate = null, endDate = null } = {}) {
    const prodQuery = await pool.query(`
        SELECT product_code as id, name, price::float, COALESCE(cost_price, 0)::float as cost_price,
               stock, COALESCE(min_alert, 5) as min_alert, category
        FROM products
        WHERE tenant_id = $1
    `, [tenantId]);
    const costMapById = new Map();
    const costMapByName = new Map();
    const lowStockProducts = [];
    prodQuery.rows.forEach(p => {
        costMapById.set(p.id, p.cost_price || 0);
        costMapByName.set(p.name, p.cost_price || 0);
        if (Number(p.stock || 0) <= Number(p.min_alert || 5)) {
            lowStockProducts.push({ id: p.id, name: p.name, category: p.category, stock: p.stock, minAlert: p.min_alert });
        }
    });

    const lowMatQ = await pool.query(
        `SELECT id, name, category, quantity::float, unit, min_alert::float as "minAlert"
         FROM raw_materials WHERE tenant_id = $1 AND quantity <= min_alert ORDER BY quantity ASC`,
        [tenantId]
    );

    const ordersQuery = await pool.query(`
        SELECT id, order_id, total::float, subtotal::float, COALESCE(discount_amount, 0)::float as discount_amount,
               tax::float, items, date_full, time_str, payment_type, shift_type, employee_name
        FROM orders
        WHERE tenant_id = $1
        ORDER BY date_full DESC
    `, [tenantId]);

    const orders = ordersQuery.rows;
    let dailySales = 0, dailyCost = 0, monthlySales = 0, monthlyCost = 0, yearlySales = 0, yearlyCost = 0, totalItemsCount = 0;
    let periodSales = 0, periodCost = 0, periodDiscounts = 0, filteredOrdersCount = 0;

    const now = new Date();
    const currentDay = now.toDateString();
    const currentMonth = now.getMonth();
    const currentYear = now.getFullYear();

    const productStats = {};
    const categoryStats = {
        hot_drinks: { label: 'مشروبات ساخنة', total: 0, cost: 0, profit: 0, count: 0 },
        cold_drinks: { label: 'مشروبات باردة', total: 0, cost: 0, profit: 0, count: 0 },
        juices: { label: 'عصائر فريش', total: 0, cost: 0, profit: 0, count: 0 }
    };
    const paymentStats = {
        cash: { label: 'كاش (نقدي)', total: 0, count: 0 },
        card: { label: 'إلكتروني / فيزا', total: 0, count: 0 }
    };
    const shiftStats = {
        morning: { label: 'الشيفت الصباحي', total: 0, count: 0 },
        evening: { label: 'الشيفت المسائي', total: 0, count: 0 }
    };
    const hourlyStats = Array.from({ length: 24 }, (_, i) => ({
        hour: i, label: `${i < 10 ? '0' + i : i}:00`, ordersCount: 0, sales: 0, cost: 0, profit: 0
    }));

    orders.forEach(ord => {
        const orderDate = new Date(ord.date_full);
        const total = ord.total || 0;
        const isToday = orderDate.toDateString() === currentDay;
        const isThisMonth = orderDate.getMonth() === currentMonth && orderDate.getFullYear() === currentYear;
        const isThisYear = orderDate.getFullYear() === currentYear;
        const inRange = (!startDate || orderDate >= startDate) && (!endDate || orderDate <= endDate);

        if (isToday) dailySales += total;
        if (isThisMonth) monthlySales += total;
        if (isThisYear) yearlySales += total;
        if (inRange) {
            periodSales += total;
            periodDiscounts += Number(ord.discount_amount || 0);
            filteredOrdersCount++;

            const hour = orderDate.getHours();
            if (hour >= 0 && hour < 24) { hourlyStats[hour].ordersCount++; hourlyStats[hour].sales += total; }
            const pType = String(ord.payment_type || '').includes('فيزا') || String(ord.payment_type || '').toLowerCase().includes('card') ? 'card' : 'cash';
            paymentStats[pType].total += total;
            paymentStats[pType].count++;
            const sType = ord.shift_type === 'evening' ? 'evening' : 'morning';
            shiftStats[sType].total += total;
            shiftStats[sType].count++;
        }

        let orderCost = 0;
        const items = Array.isArray(ord.items) ? ord.items : [];
        items.forEach(it => {
            const qty = parseInt(it.qty, 10) || 1;
            const price = parseFloat(it.price) || 0;
            const costPrice = it.cost_price !== undefined && it.cost_price !== null && !isNaN(parseFloat(it.cost_price))
                ? parseFloat(it.cost_price)
                : (it.costPrice !== undefined && it.costPrice !== null && !isNaN(parseFloat(it.costPrice))
                    ? parseFloat(it.costPrice)
                    : (costMapById.get(it.id) ?? costMapByName.get(it.name) ?? 0));
            const itemTotal = price * qty;
            const itemCost = costPrice * qty;
            const itemProfit = itemTotal - itemCost;
            const cat = it.category || 'hot_drinks';
            orderCost += itemCost;

            if (inRange) {
                totalItemsCount += qty;
                if (!productStats[it.name]) {
                    productStats[it.name] = { name: it.name, category: cat, qty: 0, revenue: 0, cost: 0, profit: 0, orderCount: 0 };
                }
                productStats[it.name].qty += qty;
                productStats[it.name].revenue += itemTotal;
                productStats[it.name].cost += itemCost;
                productStats[it.name].profit += itemProfit;
                productStats[it.name].orderCount += 1;

                if (!categoryStats[cat]) categoryStats[cat] = { label: cat, total: 0, cost: 0, profit: 0, count: 0 };
                categoryStats[cat].total += itemTotal;
                categoryStats[cat].cost = (categoryStats[cat].cost || 0) + itemCost;
                categoryStats[cat].profit = (categoryStats[cat].profit || 0) + itemProfit;
                categoryStats[cat].count += qty;
            }
        });

        if (isToday) dailyCost += orderCost;
        if (isThisMonth) monthlyCost += orderCost;
        if (isThisYear) yearlyCost += orderCost;
        if (inRange) {
            periodCost += orderCost;
            const hour = orderDate.getHours();
            if (hour >= 0 && hour < 24) { hourlyStats[hour].cost += orderCost; hourlyStats[hour].profit += (total - orderCost); }
        }
    });

    const budgetData = await getBudgetReportData(pool, tenantId, { startDate, endDate });
    const periodReturns = Number(budgetData.summary?.customerRefunds || 0);
    const periodExpenses = Number(budgetData.summary?.manualExpenses || 0);
    const periodPayroll = Number(budgetData.summary?.payrollExpenses || 0);
    const periodGrossProfit = periodSales - periodCost;
    const periodNetProfit = periodGrossProfit - periodReturns - periodExpenses - periodPayroll;

    const dailyProfit = dailySales - dailyCost;
    const monthlyProfit = monthlySales - monthlyCost;
    const yearlyProfit = yearlySales - yearlyCost;
    const profitMargin = periodSales > 0 ? ((periodGrossProfit / periodSales) * 100) : 0;

    const topProducts = Object.values(productStats)
        .map(p => ({
            ...p,
            revenue: parseFloat(p.revenue.toFixed(2)),
            cost: parseFloat(p.cost.toFixed(2)),
            profit: parseFloat(p.profit.toFixed(2)),
            profitMargin: p.revenue > 0 ? parseFloat(((p.profit / p.revenue) * 100).toFixed(1)) : 0
        }))
        .sort((a, b) => b.profit - a.profit)
        .slice(0, 10);

    const totalOrdersCount = filteredOrdersCount;
    const avgOrderValue = totalOrdersCount > 0 ? (periodSales / totalOrdersCount) : 0;
    let busiestHourObj = hourlyStats[0];
    hourlyStats.forEach(h => { if (h.sales > busiestHourObj.sales) busiestHourObj = h; });
    const busiestHour = busiestHourObj.sales > 0 ? `${busiestHourObj.hour}:00 - ${busiestHourObj.hour + 1}:00` : '—';

    return {
        dailySales: parseFloat(dailySales.toFixed(2)),
        dailyCost: parseFloat(dailyCost.toFixed(2)),
        dailyProfit: parseFloat(dailyProfit.toFixed(2)),
        monthlySales: parseFloat(monthlySales.toFixed(2)),
        monthlyCost: parseFloat(monthlyCost.toFixed(2)),
        monthlyProfit: parseFloat(monthlyProfit.toFixed(2)),
        yearlySales: parseFloat(yearlySales.toFixed(2)),
        yearlyCost: parseFloat(yearlyCost.toFixed(2)),
        yearlyProfit: parseFloat(yearlyProfit.toFixed(2)),
        periodSales: parseFloat(periodSales.toFixed(2)),
        periodCost: parseFloat(periodCost.toFixed(2)),
        periodDiscounts: parseFloat(periodDiscounts.toFixed(2)),
        periodReturns: parseFloat(periodReturns.toFixed(2)),
        periodExpenses: parseFloat(periodExpenses.toFixed(2)),
        periodPayroll: parseFloat(periodPayroll.toFixed(2)),
        periodNetProfit: parseFloat(periodNetProfit.toFixed(2)),
        lowStockProducts,
        lowStockMaterials: lowMatQ.rows,
        profitMargin: parseFloat(profitMargin.toFixed(1)),
        totalOrdersCount,
        totalItemsCount,
        avgOrderValue: parseFloat(avgOrderValue.toFixed(2)),
        busiestHour,
        topProducts,
        categoryStats,
        paymentStats,
        shiftStats,
        hourlyStats
    };
}

app.get('/api/reports', isAuthenticated, hasPermission('canViewReports'), async (req, res) => {
    try {
        const { startDate, endDate } = parseDateRange(req.query.startDate, req.query.endDate);
        const data = await computeReportsPayload(req.tenantId, { startDate, endDate });
        res.json(data);
    } catch (err) {
        console.error('Error fetching analytics and profit reports:', err);
        res.status(500).json({ error: 'خطأ في جلب تقارير تحليل البيانات والأرباح' });
    }
});

app.get('/api/reports/export/excel', isAuthenticated, hasPermission('canViewReports'), async (req, res) => {
    try {
        const { startDate, endDate } = parseDateRange(req.query.startDate, req.query.endDate);
        const reports = await computeReportsPayload(req.tenantId, { startDate, endDate });
        const ordParams = [req.tenantId];
        let ordWhere = 'WHERE tenant_id = $1';
        if (startDate) { ordParams.push(startDate); ordWhere += ` AND date_full >= $${ordParams.length}`; }
        if (endDate) { ordParams.push(endDate); ordWhere += ` AND date_full <= $${ordParams.length}`; }
        const ordQ = await pool.query(
            `SELECT order_id as "orderId", table_name as table, payment_type as "paymentType",
                    employee_name as "employeeName", subtotal::float, COALESCE(discount_amount, 0)::float as "discountAmount",
                    tax::float, total::float, COALESCE(returned_amount, 0)::float as "returnedAmount", date_full as "dateFull"
             FROM orders ${ordWhere} ORDER BY date_full DESC LIMIT 500`,
            ordParams
        );
        const retParams = [req.tenantId];
        let retWhere = 'WHERE tenant_id = $1';
        if (startDate) { retParams.push(startDate); retWhere += ` AND return_date >= $${retParams.length}`; }
        if (endDate) { retParams.push(endDate); retWhere += ` AND return_date <= $${retParams.length}`; }
        const retQ = await pool.query(
            `SELECT order_id as "orderId", product_name as "productName", quantity, unit_price::float as "unitPrice",
                    refund_amount::float as "refundAmount", reason, processed_by as "processedBy", return_date as "returnDate"
             FROM order_returns ${retWhere} ORDER BY return_date DESC LIMIT 500`,
            retParams
        );
        const cashFlow = await getCashFlowDetailsData(pool, req.tenantId, { startDate, endDate });
        const tQ = await pool.query('SELECT name FROM tenants WHERE id = $1', [req.tenantId]);
        const buf = await buildReportsExcelBuffer({
            reports,
            orders: ordQ.rows,
            returns: retQ.rows,
            cashFlow,
            tenantName: tQ.rows[0]?.name || 'ASCS Cafe',
        });
        res.setHeader('Content-Type', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
        res.setHeader('Content-Disposition', 'attachment; filename="cafe-reports.xlsx"');
        res.send(Buffer.from(buf));
    } catch (err) {
        console.error('Excel report export error:', err);
        res.status(500).json({ error: 'خطأ في تصدير التقرير إلى Excel' });
    }
});

// مسح تقارير الفرع الحالي (أدمن فقط)
app.delete('/api/reports/reset', isAuthenticated, isAdmin, async (req, res) => {
    try {
        await pool.query('DELETE FROM orders WHERE tenant_id = $1', [req.tenantId]);
        res.json({ success: true });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في مسح التقارير' });
    }
});

// تقرير مجمع لجميع الفروع (سوبر أدمن فقط)
app.get('/api/reports/all-tenants', isAuthenticated, isSuperAdmin, async (req, res) => {
    try {
        const stats = await pool.query(`
            SELECT 
                t.id as tenant_id,
                t.name as tenant_name,
                COUNT(o.id) as orders_count,
                COALESCE(SUM(o.total), 0)::float as total_sales,
                COALESCE(SUM(CASE WHEN DATE(o.date_full) = CURRENT_DATE THEN o.total ELSE 0 END), 0)::float as today_sales
            FROM tenants t
            LEFT JOIN orders o ON t.id = o.tenant_id
            GROUP BY t.id, t.name
            ORDER BY total_sales DESC
        `);

        res.json({
            tenantsStats: stats.rows,
            grandTotal: stats.rows.reduce((sum, r) => sum + r.total_sales, 0)
        });
    } catch (err) {
        res.status(500).json({ error: 'خطأ في جلب تقرير جميع الفروع' });
    }
});
registerReservationRoutes(app, { pool, isAuthenticated, isAdmin, parsePositiveInt, normalizePhone });

// ربط جميع موديولات Ziyad (الخزينة، الموردين والمشتريات، المسودات، المرتجعات، المخازن المتعددة، التجار، الفواتير الآجلة ومعالجة المرتجعات)
const noopBroadcast = () => {};
app.use(createBudgetRouter({
    pool,
    isAuthenticated,
    requireBudgetPerm: hasPermission('canManageBudget', 'ليس لديك صلاحية إدارة الخزينة والميزانية'),
    parsePositiveInt,
    parsePagination,
    sendPaginatedArray,
}));
app.use(createSuppliersRouter({
    pool,
    isAuthenticated,
    requireSupplierPerm: hasPermission(['canViewTradersAndSuppliers', 'canViewPurchases', 'canManageWarehouse'], 'ليس لديك صلاحية إدارة الموردين والمشتريات'),
    parsePositiveInt,
    parsePagination,
    sendPaginatedArray,
}));
app.use(createDraftsRouter({
    pool,
    isAuthenticated,
    parsePositiveInt,
    deductRawMaterialsForOrder,
    canOverridePrices: (req) => req.session?.role === 'admin' || req.session?.role === 'super_admin' ||
        normalizePermissions(req.session?.permissions, req.session?.role).canGiveDiscount === true,
    broadcastTenantEvent: noopBroadcast,
}));
app.use(createReturnsRouter({
    pool,
    isAuthenticated,
    requireReturnPerm: hasPermission('canProcessReturns', 'ليس لديك صلاحية تسجيل أو معالجة المرتجعات'),
    parsePositiveInt,
}));
app.use(createWarehousesRouter({
    pool,
    isAuthenticated,
    requireWarehousePerm: hasPermission(['canManageWarehouses', 'canManageWarehouse'], 'ليس لديك صلاحية إدارة المخازن'),
    parsePositiveInt,
}));
app.use(createTradersRouter({
    pool,
    isAuthenticated,
    requireTraderPerm: hasPermission('canViewTradersAndSuppliers', 'ليس لديك صلاحية إدارة التجار'),
    parsePositiveInt,
    parsePagination,
    sendPaginatedArray,
}));
app.use(createReturnedItemsAndCreditRouter({
    pool,
    isAuthenticated,
    isAdmin,
    requireReturnPerm: hasPermission('canProcessReturns', 'ليس لديك صلاحية معالجة المرتجعات'),
    requireReportPerm: hasPermission('canViewReports', 'ليس لديك صلاحية عرض التقارير'),
    parsePositiveInt,
}));
// ---------------- خدمة الصفحات والواجهات (Frontend & Standalone Super Admin) ----------------

const COMPRESSIBLE_MIME = {
    '.html': 'text/html; charset=utf-8',
    '.js': 'application/javascript; charset=utf-8',
    '.css': 'text/css; charset=utf-8',
    '.json': 'application/json; charset=utf-8',
    '.svg': 'image/svg+xml',
    '.wasm': 'application/wasm'
};
const compressedAssetCache = new Map();

function pickEncoding(req) {
    const ae = String(req.headers['accept-encoding'] || '').toLowerCase();
    if (ae.includes('br')) return 'br';
    if (ae.includes('gzip')) return 'gzip';
    return null;
}

function getCacheControlForFile(filePath) {
    const base = path.basename(filePath).toLowerCase();
    const isEntrypoint = base === 'index.html' || base === 'flutter_bootstrap.js' ||
        base === 'flutter_service_worker.js' || base === 'manifest.json' || base === 'version.json';
    if (isEntrypoint) {
        return 'no-cache, no-store, must-revalidate';
    }
    return 'public, max-age=86400';
}

function sendCompressedAsset(req, res, filePath, cacheControlOverride = null) {
    let stat;
    try {
        stat = fs.statSync(filePath);
    } catch {
        return false;
    }
    if (!stat.isFile()) return false;

    const ext = path.extname(filePath).toLowerCase();
    const mime = COMPRESSIBLE_MIME[ext];
    if (!mime) return false;

    const cacheControl = cacheControlOverride || getCacheControlForFile(filePath);
    const etag = `W/"${stat.size}-${Math.floor(stat.mtimeMs)}"`;

    res.setHeader('Content-Type', mime);
    res.setHeader('Cache-Control', cacheControl);
    res.setHeader('ETag', etag);
    res.setHeader('Vary', 'Accept-Encoding');

    if (req.headers['if-none-match'] === etag) {
        res.status(304).end();
        return true;
    }

    const encoding = pickEncoding(req);
    if (!encoding) {
        res.sendFile(filePath);
        return true;
    }

    const cacheKey = `${filePath}:${Math.floor(stat.mtimeMs)}:${encoding}`;
    let compressed = compressedAssetCache.get(cacheKey);
    if (!compressed) {
        const raw = fs.readFileSync(filePath);
        compressed = encoding === 'br'
            ? zlib.brotliCompressSync(raw, {
                params: { [zlib.constants.BROTLI_PARAM_QUALITY]: 5 }
            })
            : zlib.gzipSync(raw, { level: 6 });
        if (compressedAssetCache.size >= 64) {
            const oldestKey = compressedAssetCache.keys().next().value;
            compressedAssetCache.delete(oldestKey);
        }
        compressedAssetCache.set(cacheKey, compressed);
    }

    res.setHeader('Content-Encoding', encoding);
    res.setHeader('Content-Length', compressed.length);
    res.status(200).send(compressed);
    return true;
}

function createCompressedStatic(rootDir) {
    const resolvedRoot = path.resolve(rootDir);
    return (req, res, next) => {
        if (req.method !== 'GET' || req.headers.range) return next();
        let relPath;
        try {
            relPath = decodeURIComponent(req.path || '/');
        } catch {
            return next();
        }
        const stripped = relPath.replace(/^\/+/, '');
        if (!stripped) return next();
        const candidate = path.resolve(resolvedRoot, stripped);
        if (!candidate.startsWith(resolvedRoot + path.sep)) return next();
        if (sendCompressedAsset(req, res, candidate)) return;
        next();
    };
}

const flutterStaticOpts = {
    setHeaders: (res, filePath) => {
        res.setHeader('Cache-Control', getCacheControlForFile(filePath));
    }
};

// ملفات المجلد العام ومجلد الويب في مجلد Frontend (مع ضغط Brotli/Gzip لتسريع النفق)
function resolveFrontendAssetDir(folderName) {
    if (process.env.FRONTEND_DIR) {
        return path.resolve(process.env.FRONTEND_DIR, folderName);
    }
    const frontendTarget = path.resolve(__dirname, '..', 'Frontend', folderName);
    if (fs.existsSync(frontendTarget)) {
        return frontendTarget;
    }
    return path.join(__dirname, folderName);
}

const publicDir = resolveFrontendAssetDir('public');
const flutterWebDir = resolveFrontendAssetDir('flutter_web');

app.use('/public', createCompressedStatic(publicDir));
app.use('/public', express.static(publicDir));
app.use('/app', createCompressedStatic(flutterWebDir));
app.use('/app', express.static(flutterWebDir, flutterStaticOpts));
app.use(createCompressedStatic(flutterWebDir));
app.use(express.static(flutterWebDir, flutterStaticOpts));

// 1. رابط لوحة تحكم السوبر أدمن المستقلة والمباشرة (تعديل أسماء المستخدمين والباسوردات)
app.get('/super-admin', (req, res) => {
    const adminPage = path.join(publicDir, 'super_admin.html');
    if (sendCompressedAsset(req, res, adminPage, 'no-cache, no-store, must-revalidate')) return;
    res.redirect('/app/super-admin');
});

// 2. رابط منيو الزبائن التفاعلي عبر QR Code (سريع ومباشر للهواتف)
app.get(['/menu', '/qr-menu'], (req, res) => {
    const qrPage = path.join(publicDir, 'qr_menu.html');
    if (sendCompressedAsset(req, res, qrPage, 'no-cache, no-store, must-revalidate')) return;
    res.status(404).send('صفحة المنيو غير موجودة');
});

// 2.0.1 رابط صفحة تقييمات العملاء المنفصلة عبر QR Code
app.get(['/reviews', '/qr-reviews'], (req, res) => {
    const reviewsPage = path.join(publicDir, 'qr_reviews.html');
    if (sendCompressedAsset(req, res, reviewsPage, 'no-cache, no-store, must-revalidate')) return;
    res.status(404).send('صفحة تقييمات العملاء غير موجودة');
});

// 2.1 رابط صفحة طباعة وتخصيص كيو آر كود ستاند الطاولات (Print Table Stand & QR)
app.get(['/qr', '/print-qr', '/table-qr', '/reviews-qr'], (req, res) => {
    const printPage = path.join(publicDir, 'print_qr.html');
    if (sendCompressedAsset(req, res, printPage, 'no-cache, no-store, must-revalidate')) return;
    res.status(404).send('صفحة الكيو آر غير موجودة');
});

function sendFlutterIndex(req, res) {
    const flutterIndex = path.join(flutterWebDir, 'index.html');
    return sendCompressedAsset(req, res, flutterIndex, 'no-cache, no-store, must-revalidate');
}

// 3. روابط تطبيق الكافيه العادي والكاشير (POS)
app.get('/cafe', (req, res) => {
    if (sendFlutterIndex(req, res)) return;
    res.redirect('/');
});

app.get('/login', (req, res) => {
    if (sendFlutterIndex(req, res)) return;
    res.redirect('/');
});

// الصفحة الرئيسية (نظام الكافيه)
app.get('/', (req, res) => {
    if (sendFlutterIndex(req, res)) return;
    res.json({
        app: 'كافيه الباشمهندس API (PostgreSQL Multi-Tenant)',
        status: 'online',
        links: {
            cafe: `http://localhost:${PORT}/`,
            superAdmin: `http://localhost:${PORT}/super-admin`
        }
    });
});

// دعم التوجيه المباشر في تطبيق Flutter Web
app.get('/app/*splat', (req, res) => {
    if (sendFlutterIndex(req, res)) return;
    res.status(404).send('Flutter web build not found');
});

// تشغيل الخادم وعرض الرابطين في الكونسول بوضوح
app.listen(PORT, () => {
    console.log('\n========================================================================');
    console.log('☕ ASCS Cafe Server (POS & Management System) is running successfully!');
    console.log('------------------------------------------------------------------------');
    console.log(`👉 1. POS / Cashier System:       http://localhost:${PORT}/`);
    console.log(`👉 2. Super Admin Portal:         http://localhost:${PORT}/super-admin`);
    console.log(`👉 3. Customer QR Menu:           http://localhost:${PORT}/menu`);
    console.log(`👉 4. Customer QR Reviews:        http://localhost:${PORT}/reviews`);
    console.log(`👉 5. Print QR Stands:            http://localhost:${PORT}/qr`);
    console.log('------------------------------------------------------------------------');
    console.log(`🐘 Database: PostgreSQL Connected Successfully`);
    console.log('========================================================================\n');
});
