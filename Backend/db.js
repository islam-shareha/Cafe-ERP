import pg from 'pg';
import bcrypt from 'bcryptjs';
import dotenv from 'dotenv';
import path from 'path';
import { fileURLToPath } from 'url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

// تحميل المتغيرات البيئية من .env
dotenv.config({ path: path.join(__dirname, '.env') });

const { Pool } = pg;

// إعداد اتصال PostgreSQL
const pool = process.env.DATABASE_URL
    ? new Pool({ connectionString: process.env.DATABASE_URL })
    : new Pool({
        host: process.env.PGHOST || 'localhost',
        port: parseInt(process.env.PGPORT || '5432', 10),
        user: process.env.PGUSER || 'postgres',
        password: process.env.PGPASSWORD,
        database: process.env.PGDATABASE || 'cafe_db',
    });

pool.on('error', (err) => {
    console.error('⚠️ Unexpected PostgreSQL pool error:', err.message);
});

// أقسام المشروبات المعتمدة في النظام (مشروبات فقط)
export const DRINK_CATEGORIES = ['hot_drinks', 'cold_drinks', 'juices'];

// روابط صور جذابة وعالية الدقة لجميع مشروبات المنيو
export const productImages = {
    1: 'https://images.unsplash.com/photo-1514432324607-a09d9b4aefdd?auto=format&fit=crop&w=500&q=80',
    2: 'https://images.unsplash.com/photo-1514432324607-a09d9b4aefdd?auto=format&fit=crop&w=500&q=80',
    3: 'https://images.unsplash.com/photo-1514432324607-a09d9b4aefdd?auto=format&fit=crop&w=500&q=80',
    4: 'https://images.unsplash.com/photo-1510591509098-f4fdc6d0ff04?auto=format&fit=crop&w=500&q=80',
    5: 'https://images.unsplash.com/photo-1510591509098-f4fdc6d0ff04?auto=format&fit=crop&w=500&q=80',
    6: 'https://images.unsplash.com/photo-1485808191679-5f86510681a2?auto=format&fit=crop&w=500&q=80',
    7: 'https://images.unsplash.com/photo-1572442388796-11668a67e53d?auto=format&fit=crop&w=500&q=80',
    8: 'https://images.unsplash.com/photo-1561047029-3000c68339ca?auto=format&fit=crop&w=500&q=80',
    9: 'https://images.unsplash.com/photo-1578314675249-a6910f80cc4e?auto=format&fit=crop&w=500&q=80',
    10: 'https://images.unsplash.com/photo-1542990253-0d0f5be5f0ed?auto=format&fit=crop&w=500&q=80',
    11: 'https://images.unsplash.com/photo-1576092768241-dec231879fc3?auto=format&fit=crop&w=500&q=80',
    12: 'https://images.unsplash.com/photo-1576092768241-dec231879fc3?auto=format&fit=crop&w=500&q=80',
    13: 'https://images.unsplash.com/photo-1627435601361-ec25f5b1d0e5?auto=format&fit=crop&w=500&q=80',
    14: 'https://images.unsplash.com/photo-1544787219-7f47ccb76574?auto=format&fit=crop&w=500&q=80',
    15: 'https://images.unsplash.com/photo-1517256064527-09c73fc73e38?auto=format&fit=crop&w=500&q=80',
    16: 'https://images.unsplash.com/photo-1517701550927-30cf4ba1dba5?auto=format&fit=crop&w=500&q=80',
    17: 'https://images.unsplash.com/photo-1461023058943-07fcbe16d735?auto=format&fit=crop&w=500&q=80',
    18: 'https://images.unsplash.com/photo-1551024709-8f23befc6f87?auto=format&fit=crop&w=500&q=80',
    19: 'https://images.unsplash.com/photo-1572490122747-3968b75cc699?auto=format&fit=crop&w=500&q=80',
    20: 'https://images.unsplash.com/photo-1505252585461-04db1eb84625?auto=format&fit=crop&w=500&q=80',
    21: 'https://images.unsplash.com/photo-1572490122747-3968b75cc699?auto=format&fit=crop&w=500&q=80',
    22: 'https://images.unsplash.com/photo-1572490122747-3968b75cc699?auto=format&fit=crop&w=500&q=80',
    23: 'https://images.unsplash.com/photo-1622543925917-763c34d1a86e?auto=format&fit=crop&w=500&q=80',
    24: 'https://images.unsplash.com/photo-1548839140-29a749e1bc4e?auto=format&fit=crop&w=500&q=80',
    25: 'https://images.unsplash.com/photo-1629203851122-3726ecdf080e?auto=format&fit=crop&w=500&q=80',
    26: 'https://images.unsplash.com/photo-1613478223719-2ab802602423?auto=format&fit=crop&w=500&q=80',
    27: 'https://images.unsplash.com/photo-1546173159-315724a31696?auto=format&fit=crop&w=500&q=80',
    28: 'https://images.unsplash.com/photo-1553530666-ba11a7da3888?auto=format&fit=crop&w=500&q=80',
    29: 'https://images.unsplash.com/photo-1513558161293-cdaf765ed2fd?auto=format&fit=crop&w=500&q=80',
    30: 'https://images.unsplash.com/photo-1505252585461-04db1eb84625?auto=format&fit=crop&w=500&q=80',
    31: 'https://images.unsplash.com/photo-1534353473418-4cfa6c56fd38?auto=format&fit=crop&w=500&q=80'
};

// قائمة المشروبات الافتراضية مع سعر البيع وسعر التكلفة ورابط الصورة
const rawProducts = [
    { id: 1, name: 'قهوة تركي سادة', price: 30, cost_price: 10, category: 'hot_drinks', stock: 50 },
    { id: 2, name: 'قهوة تركي مظبوط', price: 30, cost_price: 10, category: 'hot_drinks', stock: 50 },
    { id: 3, name: 'قهوة تركي زيادة', price: 30, cost_price: 10, category: 'hot_drinks', stock: 50 },
    { id: 4, name: 'إسبريسو فردي', price: 35, cost_price: 12, category: 'hot_drinks', stock: 40 },
    { id: 5, name: 'إسبريسو دابل', price: 50, cost_price: 18, category: 'hot_drinks', stock: 35 },
    { id: 6, name: 'مكياتو', price: 45, cost_price: 16, category: 'hot_drinks', stock: 30 },
    { id: 7, name: 'كابتشينو', price: 50, cost_price: 18, category: 'hot_drinks', stock: 45 },
    { id: 8, name: 'كافيه لاتيه', price: 55, cost_price: 20, category: 'hot_drinks', stock: 40 },
    { id: 9, name: 'موكا ساخنة', price: 60, cost_price: 22, category: 'hot_drinks', stock: 25 },
    { id: 10, name: 'هوت شوكليت', price: 55, cost_price: 20, category: 'hot_drinks', stock: 30 },
    { id: 11, name: 'شاي كشري', price: 15, cost_price: 5, category: 'hot_drinks', stock: 100 },
    { id: 12, name: 'شاي براد', price: 25, cost_price: 8, category: 'hot_drinks', stock: 80 },
    { id: 13, name: 'شاي أخضر / نعناع', price: 20, cost_price: 6, category: 'hot_drinks', stock: 60 },
    { id: 14, name: 'حليب بالزنجبيل / قرفة', price: 35, cost_price: 12, category: 'hot_drinks', stock: 25 },
    { id: 15, name: 'ينسون / حلبة / سحلب', price: 30, cost_price: 10, category: 'hot_drinks', stock: 40 },
    { id: 16, name: 'آيس كوفي كلاسيك', price: 55, cost_price: 20, category: 'cold_drinks', stock: 40 },
    { id: 17, name: 'آيس لاتيه فانيليا', price: 60, cost_price: 22, category: 'cold_drinks', stock: 35 },
    { id: 18, name: 'آيس موكا شوكولاتة', price: 65, cost_price: 24, category: 'cold_drinks', stock: 30 },
    { id: 19, name: 'فرابيه كاراميل', price: 70, cost_price: 25, category: 'cold_drinks', stock: 25 },
    { id: 20, name: 'سموذي مانجو / فراولة', price: 60, cost_price: 22, category: 'cold_drinks', stock: 30 },
    { id: 21, name: 'ميلك شيك أوريو', price: 65, cost_price: 24, category: 'cold_drinks', stock: 25 },
    { id: 22, name: 'ميلك شيك مانجو / شوكولاتة', price: 60, cost_price: 22, category: 'cold_drinks', stock: 25 },
    { id: 23, name: 'مشروب طاقة (ريد بول)', price: 60, cost_price: 42, category: 'cold_drinks', stock: 50 },
    { id: 24, name: 'مياه معدنية صغيرة', price: 10, cost_price: 4, category: 'cold_drinks', stock: 200 },
    { id: 25, name: 'مياه غازية (بيبسي / سفن)', price: 20, cost_price: 11, category: 'cold_drinks', stock: 120 },
    { id: 26, name: 'عصير برتقال فريش', price: 40, cost_price: 15, category: 'juices', stock: 30 },
    { id: 27, name: 'عصير مانجو فريش', price: 45, cost_price: 18, category: 'juices', stock: 30 },
    { id: 28, name: 'عصير فراولة فريش', price: 40, cost_price: 15, category: 'juices', stock: 30 },
    { id: 29, name: 'عصير ليمون نعناع', price: 35, cost_price: 12, category: 'juices', stock: 40 },
    { id: 30, name: 'كوكتيل الفواكه الطبيعية', price: 50, cost_price: 20, category: 'juices', stock: 20 },
    { id: 31, name: 'عصير جوافة بالحليب', price: 40, cost_price: 15, category: 'juices', stock: 25 }
];

export const initialProducts = rawProducts.map(p => ({
    ...p,
    image_url: productImages[p.id] || 'https://images.unsplash.com/photo-1514432324607-a09d9b4aefdd?auto=format&fit=crop&w=500&q=80'
}));

// قائمة التقييمات والآراء الافتراضية للعملاء (Customer Reviews - مشروبات فقط)
export const initialCustomerReviews = [
    { product_code: 2, product_name: 'قهوة تركي مظبوط', customer_name: 'م. أحمد سمير', rating: 5, comment: 'أفضل فنجان قهوة مظبوط ممكن تشربه، الوش مظبوط والبن طازة ومحوج ممتاز!' },
    { product_code: 8, product_name: 'كافيه لاتيه', customer_name: 'سارة محمود', rating: 5, comment: 'الآرت جميل جداً وتبخير الحليب ممتاز بدون فقاعات، الباريستا فنان.' },
    { product_code: 4, product_name: 'إسبريسو فردي', customer_name: 'د. خالد عبد الرحمن', rating: 5, comment: 'الكريمة غنية وحموضة الإسبريسو متوازنة جداً، جودة الحبوب عالية.' },
    { product_code: 17, product_name: 'آيس لاتيه فانيليا', customer_name: 'نوران حسام', rating: 5, comment: 'نكهة الفانيليا متوازنة مع الإسبريسو البارد والقوام كريمي ومنعش 10/10.' },
    { product_code: 19, product_name: 'فرابيه كاراميل', customer_name: 'عمر إبراهيم', rating: 5, comment: 'الكراميل غني وقوامه مضبوط جداً والثلج ناعم ومثالي للصيف.' },
    { product_code: 16, product_name: 'آيس كوفي كلاسيك', customer_name: 'ياسمين علي', rating: 4, comment: 'منعش وممتاز في الجو الحار، السكر كان مظبوط جداً.' },
    { product_code: 21, product_name: 'ميلك شيك أوريو', customer_name: 'كريم عادل', rating: 5, comment: 'قوامه تقيل وغني وطعم الأوريو واضح جداً، تجربة ممتازة.' },
    { product_code: 26, product_name: 'عصير برتقال فريش', customer_name: 'منى الشريف', rating: 5, comment: 'طبيعي فريش 100% بدون أي إضافات، نظيف ومبرد بطريقة رائعة.' },
    { product_code: 10, product_name: 'هوت شوكليت', customer_name: 'حازم مصطفى', rating: 5, comment: 'الشوكولاتة الساخنة غنية ودافية وطعمها مميز جداً!' },
    { product_code: 29, product_name: 'عصير ليمون نعناع', customer_name: 'طارق يحيى', rating: 4, comment: 'منعش جداً والنعناع طازة والسكر متوازن، خدمة سريعة ونظيفة.' },
    { product_code: 7, product_name: 'كابتشينو', customer_name: 'ريهام مدحت', rating: 5, comment: 'رغوة الكابتشينو كثيفة وطعم الإسبريسو قوي ومميز.' },
    { product_code: 11, product_name: 'شاي كشري', customer_name: 'عماد فوزي', rating: 5, comment: 'شاي خمسينة مظبوط ونعناع فريش، أحسن قعدة كافيه.' }
];

// قائمة مخزون المواد الخام والمكونات الافتراضية للمشروبات (بالكيلو واللتر والعبوة - بدون أسعار)
export const initialRawMaterials = [
    { name: 'بن قهوة تركي (سادة / محوج)', quantity: 25.0, unit: 'كجم', min_alert: 5.0, category: 'coffee' },
    { name: 'حبوب بن إسبريسو كلاسيك', quantity: 20.0, unit: 'كجم', min_alert: 4.0, category: 'coffee' },
    { name: 'حليب / لبن طبيعي كامل الدسم', quantity: 45.0, unit: 'لتر', min_alert: 10.0, category: 'dairy' },
    { name: 'سكر أبيض ناعم', quantity: 50.0, unit: 'كجم', min_alert: 10.0, category: 'basics' },
    { name: 'شاي أسود خرز وفصوص', quantity: 15.0, unit: 'كجم', min_alert: 3.0, category: 'tea' },
    { name: 'شاي أخضر ونعناع مجفف', quantity: 8.0, unit: 'كجم', min_alert: 2.0, category: 'tea' },
    { name: 'بودرة كاكاو وشوكولاتة ساخنة', quantity: 12.0, unit: 'كجم', min_alert: 3.0, category: 'syrups' },
    { name: 'صوص شوكولاتة ونوتيلا للمشروبات', quantity: 10.0, unit: 'كجم', min_alert: 2.0, category: 'syrups' },
    { name: 'سيرب كاراميل وفانيليا مركز', quantity: 8.0, unit: 'لتر', min_alert: 2.0, category: 'syrups' },
    { name: 'بسكويت أوريو وبوريو للميلك شيك', quantity: 30.0, unit: 'علبة', min_alert: 5.0, category: 'toppings' },
    { name: 'مانجو طبيعي بيوريه مجمد', quantity: 25.0, unit: 'كجم', min_alert: 5.0, category: 'fruits' },
    { name: 'فراولة طبيعية مجمدة', quantity: 25.0, unit: 'كجم', min_alert: 5.0, category: 'fruits' },
    { name: 'ليمون ونعناع فريش', quantity: 15.0, unit: 'كجم', min_alert: 3.0, category: 'fruits' },
    { name: 'أكواب ورقية تيك أواي 9 أونص مع الأغطية', quantity: 500.0, unit: 'قطعة', min_alert: 100.0, category: 'packaging' },
    { name: 'أكواب بلاستيك للعصائر مع شاليموه', quantity: 400.0, unit: 'قطعة', min_alert: 80.0, category: 'packaging' }
];

// قائمة طاقم العمل والموظفين الافتراضية (Staff & Employees)
export const initialStaff = [
    { name: 'محمد أحمد', role: 'كاشير رئيسي', phone: '01011112222', national_id: '29501012501234', salary: 4500, salary_type: 'monthly', shift_preference: 'morning', status: 'active', notes: 'مسؤول الشيفت الصباحي ومطابقة الخزينة' },
    { name: 'محمود سامي', role: 'باريستا محترف', phone: '01033334444', national_id: '29805052505678', salary: 5200, salary_type: 'monthly', shift_preference: 'all', status: 'active', notes: 'خبير إعداد القهوة والمشروبات الباردة والساخنة' },
    { name: 'أحمد علي', role: 'باريستا عصائر ومشروبات', phone: '01055556666', national_id: '29208082509101', salary: 5000, salary_type: 'monthly', shift_preference: 'evening', status: 'active', notes: 'مسؤول بار العصائر الفريش والسموذي والميلك شيك' },
    { name: 'كريم حسن', role: 'ويتر صالة', phone: '01077778888', national_id: '29912122501213', salary: 3800, salary_type: 'monthly', shift_preference: 'morning', status: 'active', notes: 'خدمة واستقبال العملاء في الصالة' },
    { name: 'يوسف مصطفى', role: 'ويتر صالة', phone: '01099990000', national_id: '30103032501415', salary: 3800, salary_type: 'monthly', shift_preference: 'evening', status: 'active', notes: 'خدمة العملاء في الشيفت المسائي' },
    { name: 'إبراهيم السيد', role: 'مساعد وعامل نظافة', phone: '01022223333', national_id: '28906062501617', salary: 3500, salary_type: 'monthly', shift_preference: 'all', status: 'active', notes: 'نظافة الصالة والمخزن وتجهيز أكواب البار' }
];

// قائمة الطاولات الافتراضية لكل صالة (VIP / داخلية / خارجية)
export const initialCafeTables = [
    { table_number: 'VIP-1', hall_type: 'vip', capacity: 6 },
    { table_number: 'VIP-2', hall_type: 'vip', capacity: 8 },
    { table_number: 'VIP-3', hall_type: 'vip', capacity: 10 },
    { table_number: 'IN-1', hall_type: 'indoor', capacity: 2 },
    { table_number: 'IN-2', hall_type: 'indoor', capacity: 4 },
    { table_number: 'IN-3', hall_type: 'indoor', capacity: 4 },
    { table_number: 'IN-4', hall_type: 'indoor', capacity: 6 },
    { table_number: 'OUT-1', hall_type: 'outdoor', capacity: 2 },
    { table_number: 'OUT-2', hall_type: 'outdoor', capacity: 4 },
    { table_number: 'OUT-3', hall_type: 'outdoor', capacity: 6 }
];

// دالة تهيئة الجداول والبيانات
export async function initDb(dbPool = pool) {
    try {
        console.log('🔄 Checking PostgreSQL tables...');

        // 1. جدول المستأجرين / الفروع (Tenants for Multi-tenancy)
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS tenants (
                id SERIAL PRIMARY KEY,
                name VARCHAR(150) NOT NULL,
                code VARCHAR(50) UNIQUE NOT NULL,
                phone VARCHAR(50),
                address VARCHAR(255),
                tax_rate NUMERIC(5, 2) DEFAULT 0.10,
                tax_enabled BOOLEAN DEFAULT TRUE,
                kitchen_screen_enabled BOOLEAN DEFAULT TRUE,
                kitchen_printer_enabled BOOLEAN DEFAULT FALSE,
                kitchen_print_mode VARCHAR(20) DEFAULT 'browser',
                kitchen_printer_type VARCHAR(20) DEFAULT 'network',
                kitchen_printer_target VARCHAR(255) DEFAULT '',
                kitchen_printer_key VARCHAR(120),
                kitchen_printer_last_seen TIMESTAMP WITH TIME ZONE,
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
            ALTER TABLE tenants ADD COLUMN IF NOT EXISTS tax_enabled BOOLEAN DEFAULT TRUE;
            ALTER TABLE tenants ADD COLUMN IF NOT EXISTS kitchen_screen_enabled BOOLEAN DEFAULT TRUE;
            ALTER TABLE tenants ADD COLUMN IF NOT EXISTS kitchen_printer_enabled BOOLEAN DEFAULT FALSE;
            ALTER TABLE tenants ADD COLUMN IF NOT EXISTS kitchen_print_mode VARCHAR(20) DEFAULT 'browser';
            ALTER TABLE tenants ADD COLUMN IF NOT EXISTS kitchen_printer_type VARCHAR(20) DEFAULT 'network';
            ALTER TABLE tenants ADD COLUMN IF NOT EXISTS kitchen_printer_target VARCHAR(255) DEFAULT '';
            ALTER TABLE tenants ADD COLUMN IF NOT EXISTS kitchen_printer_key VARCHAR(120);
            ALTER TABLE tenants ADD COLUMN IF NOT EXISTS kitchen_printer_last_seen TIMESTAMP WITH TIME ZONE;
        `);

        // 2. جدول المستخدمين (Users with roles: super_admin, admin, cashier)
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS users (
                id SERIAL PRIMARY KEY,
                username VARCHAR(100) UNIQUE NOT NULL,
                password VARCHAR(255) NOT NULL,
                role VARCHAR(50) NOT NULL DEFAULT 'cashier',
                phone VARCHAR(50),
                email VARCHAR(254),
                tenant_id INTEGER REFERENCES tenants(id) ON DELETE SET NULL,
                is_active BOOLEAN DEFAULT TRUE,
                permissions JSONB DEFAULT '{}'::jsonb,
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
            ALTER TABLE users ADD COLUMN IF NOT EXISTS is_active BOOLEAN DEFAULT TRUE;
            ALTER TABLE users ADD COLUMN IF NOT EXISTS permissions JSONB DEFAULT '{}'::jsonb;
            ALTER TABLE users ADD COLUMN IF NOT EXISTS email VARCHAR(254);
            CREATE INDEX IF NOT EXISTS idx_users_username ON users(username);
            CREATE INDEX IF NOT EXISTS idx_users_tenant ON users(tenant_id);
        `);

        // 3. جدول أكواد استعادة كلمة المرور
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS reset_codes (
                id SERIAL PRIMARY KEY,
                username VARCHAR(100) UNIQUE NOT NULL,
                code_hash VARCHAR(255) NOT NULL,
                attempts INTEGER DEFAULT 0,
                expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
        `);

        // 4. جدول محاولات تسجيل الدخول، مخزن في قاعدة البيانات ليبقى القفل بعد إعادة التشغيل
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS login_attempts (
                username_key VARCHAR(150) PRIMARY KEY,
                failed_attempts INTEGER NOT NULL DEFAULT 0,
                locked_until TIMESTAMP WITH TIME ZONE,
                updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
            CREATE INDEX IF NOT EXISTS idx_login_attempts_updated_at ON login_attempts(updated_at);
        `);

        // 5. جدول المنتجات مرتبط بكل فرع / مستأجر
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS products (
                id SERIAL PRIMARY KEY,
                product_code INTEGER NOT NULL,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                name VARCHAR(150) NOT NULL,
                price NUMERIC(10, 2) NOT NULL,
                cost_price NUMERIC(10, 2) DEFAULT 0,
                category VARCHAR(50) NOT NULL,
                stock INTEGER DEFAULT 0,
                image_url TEXT,
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                CONSTRAINT unique_tenant_product UNIQUE (tenant_id, product_code)
            );
            ALTER TABLE products ADD COLUMN IF NOT EXISTS cost_price NUMERIC(10, 2) DEFAULT 0;
            ALTER TABLE products ADD COLUMN IF NOT EXISTS image_url TEXT;
            ALTER TABLE products ADD COLUMN IF NOT EXISTS barcode VARCHAR(50);
            ALTER TABLE products ADD COLUMN IF NOT EXISTS manufacturer VARCHAR(150) DEFAULT '';
            ALTER TABLE products ADD COLUMN IF NOT EXISTS manufacturer_code VARCHAR(30) DEFAULT '';
            ALTER TABLE products ADD COLUMN IF NOT EXISTS category_code VARCHAR(30) DEFAULT '';
            ALTER TABLE products ADD COLUMN IF NOT EXISTS wholesale_price NUMERIC(10, 2) DEFAULT 0;
            ALTER TABLE products ADD COLUMN IF NOT EXISTS wholesale_of_wholesale_price NUMERIC(10, 2) DEFAULT 0;
            ALTER TABLE products ADD COLUMN IF NOT EXISTS min_alert INTEGER DEFAULT 5;
            ALTER TABLE products ADD COLUMN IF NOT EXISTS main_warehouse_id INTEGER;
            CREATE INDEX IF NOT EXISTS idx_products_tenant ON products(tenant_id);
            CREATE INDEX IF NOT EXISTS idx_products_barcode ON products(tenant_id, barcode);
        `);

        // 5. جدول الشيفتات لكل فرع
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS shifts (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                shift_type VARCHAR(50) NOT NULL,
                employee_name VARCHAR(100) NOT NULL,
                start_time TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                end_time TIMESTAMP WITH TIME ZONE,
                is_active BOOLEAN DEFAULT TRUE,
                order_counter INTEGER DEFAULT 0,
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
            CREATE INDEX IF NOT EXISTS idx_shifts_tenant ON shifts(tenant_id);
        `);

        // 6. جدول الطلبات والفواتير
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS orders (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                order_id VARCHAR(50) NOT NULL,
                table_name VARCHAR(100) NOT NULL,
                items JSONB NOT NULL DEFAULT '[]',
                subtotal NUMERIC(10, 2) NOT NULL,
                tax NUMERIC(10, 2) NOT NULL,
                total NUMERIC(10, 2) NOT NULL,
                date_full TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                time_str VARCHAR(50),
                cafe_name VARCHAR(150) DEFAULT 'ASCS Cafe',
                payment_type VARCHAR(50) DEFAULT 'كاش',
                shift_id INTEGER REFERENCES shifts(id) ON DELETE SET NULL,
                shift_type VARCHAR(50),
                employee_name VARCHAR(100),
                shift_order_number INTEGER,
                material_deductions JSONB NOT NULL DEFAULT '[]',
                kitchen_status VARCHAR(30) NOT NULL DEFAULT 'pending',
                kitchen_ready_at TIMESTAMP WITH TIME ZONE,
                table_closed_at TIMESTAMP WITH TIME ZONE,
                edit_token VARCHAR(100),
                customer_reviewed BOOLEAN NOT NULL DEFAULT FALSE,
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
            ALTER TABLE orders ADD COLUMN IF NOT EXISTS material_deductions JSONB NOT NULL DEFAULT '[]';
            ALTER TABLE orders ADD COLUMN IF NOT EXISTS kitchen_status VARCHAR(30) NOT NULL DEFAULT 'ready';
            ALTER TABLE orders ALTER COLUMN kitchen_status SET DEFAULT 'pending';
            ALTER TABLE orders ADD COLUMN IF NOT EXISTS kitchen_ready_at TIMESTAMP WITH TIME ZONE;
            ALTER TABLE orders ADD COLUMN IF NOT EXISTS barista_name VARCHAR(100);
            ALTER TABLE orders ADD COLUMN IF NOT EXISTS kitchen_accepted_at TIMESTAMP WITH TIME ZONE;
            ALTER TABLE orders ADD COLUMN IF NOT EXISTS edit_token VARCHAR(100);
            ALTER TABLE orders ADD COLUMN IF NOT EXISTS customer_reviewed BOOLEAN NOT NULL DEFAULT FALSE;
            ALTER TABLE orders ADD COLUMN IF NOT EXISTS discount_amount NUMERIC(10, 2) DEFAULT 0;
            ALTER TABLE orders ADD COLUMN IF NOT EXISTS discount_value NUMERIC(10, 2) DEFAULT 0;
            ALTER TABLE orders ADD COLUMN IF NOT EXISTS discount_type VARCHAR(20) DEFAULT 'percent';
            ALTER TABLE orders ADD COLUMN IF NOT EXISTS tax_rate NUMERIC(5, 4) DEFAULT 0.10;
            ALTER TABLE orders ADD COLUMN IF NOT EXISTS returned_amount NUMERIC(10, 2) DEFAULT 0;
            DO $$
            BEGIN
                IF NOT EXISTS (
                    SELECT 1 FROM information_schema.columns
                    WHERE table_schema = current_schema()
                      AND table_name = 'orders'
                      AND column_name = 'table_closed_at'
                ) THEN
                    ALTER TABLE orders ADD COLUMN IF NOT EXISTS table_closed_at TIMESTAMP WITH TIME ZONE;
                    UPDATE orders
                    SET table_closed_at = NOW()
                    WHERE COALESCE(date_full, created_at) < NOW() - INTERVAL '6 hours';
                END IF;
            END
            $$;
            ALTER TABLE orders ADD COLUMN IF NOT EXISTS customer_name VARCHAR(150);
            ALTER TABLE orders ADD COLUMN IF NOT EXISTS customer_phone VARCHAR(50);
            ALTER TABLE orders ADD COLUMN IF NOT EXISTS is_paid BOOLEAN DEFAULT TRUE;
            ALTER TABLE orders ADD COLUMN IF NOT EXISTS due_date DATE;
            ALTER TABLE orders ADD COLUMN IF NOT EXISTS paid_amount NUMERIC(10, 2) DEFAULT 0;
            ALTER TABLE orders ADD COLUMN IF NOT EXISTS price_type VARCHAR(30) DEFAULT 'RETAIL';
            CREATE INDEX IF NOT EXISTS idx_orders_tenant ON orders(tenant_id);
            CREATE INDEX IF NOT EXISTS idx_orders_order_id ON orders(order_id);
            CREATE INDEX IF NOT EXISTS idx_orders_tenant_kitchen ON orders(tenant_id, kitchen_status, date_full);
            CREATE INDEX IF NOT EXISTS idx_orders_open_tables ON orders(tenant_id, table_name) WHERE table_closed_at IS NULL;
        `);

        // 6.1 جدول طابور طباعة المطبخ المباشر (Direct Print Queue via Local Print Agent)
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS kitchen_print_jobs (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                order_id INTEGER REFERENCES orders(id) ON DELETE SET NULL,
                payload JSONB NOT NULL,
                status VARCHAR(20) NOT NULL DEFAULT 'pending',
                attempts INTEGER NOT NULL DEFAULT 0,
                last_error TEXT DEFAULT '',
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                printed_at TIMESTAMP WITH TIME ZONE
            );
            CREATE INDEX IF NOT EXISTS idx_kitchen_print_jobs_queue ON kitchen_print_jobs(tenant_id, status, id);
        `);

        // 7. جدول مخزون المواد الخام والمكونات (Raw Materials & Ingredients - بالكيلو واللتر والقطع)
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS raw_materials (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                name VARCHAR(150) NOT NULL,
                category VARCHAR(50) DEFAULT 'ingredients',
                quantity NUMERIC(12, 3) NOT NULL DEFAULT 0,
                unit VARCHAR(50) NOT NULL DEFAULT 'كجم',
                min_alert NUMERIC(12, 3) DEFAULT 5.0,
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
            ALTER TABLE raw_materials ALTER COLUMN quantity TYPE NUMERIC(12, 3);
            ALTER TABLE raw_materials ALTER COLUMN min_alert TYPE NUMERIC(12, 3);
            ALTER TABLE raw_materials ADD COLUMN IF NOT EXISTS price_per_kg NUMERIC(10, 2) DEFAULT 0;
            CREATE INDEX IF NOT EXISTS idx_raw_materials_tenant ON raw_materials(tenant_id);
        `);

        // 7.1 جدول قواعد الخصم التلقائي من المخزن حسب قسم المنتج
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS category_material_rules (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                category VARCHAR(50) NOT NULL,
                material_id INTEGER NOT NULL REFERENCES raw_materials(id) ON DELETE CASCADE,
                quantity_per_unit NUMERIC(12, 3) NOT NULL CHECK (quantity_per_unit > 0),
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                CONSTRAINT unique_tenant_cat_material UNIQUE (tenant_id, category, material_id)
            );
            CREATE INDEX IF NOT EXISTS idx_cat_mat_rules_tenant_cat ON category_material_rules(tenant_id, category);
        `);

        // 8. جدول الأجهزة المتفعلة وتتبع GPS (Registered Devices & GPS Tracking)
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS registered_devices (
                id SERIAL PRIMARY KEY,
                device_code VARCHAR(100) UNIQUE NOT NULL,
                device_name VARCHAR(150) DEFAULT 'جهاز كاشير',
                client_name VARCHAR(150) DEFAULT 'عميل ASCS Cafe',
                license_key VARCHAR(150),
                license_type VARCHAR(50) DEFAULT 'monthly',
                license_type_label VARCHAR(100) DEFAULT 'اشتراك شهري (1 شهر)',
                expiration_date VARCHAR(50),
                status VARCHAR(50) DEFAULT 'active',
                ip_address VARCHAR(100),
                latitude NUMERIC(10, 6) DEFAULT 27.1874,
                longitude NUMERIC(10, 6) DEFAULT 31.1954,
                city VARCHAR(100) DEFAULT 'أسيوط',
                country VARCHAR(100) DEFAULT 'مصر',
                motherboard_serial VARCHAR(150),
                motherboard_model VARCHAR(150),
                last_seen TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
            CREATE INDEX IF NOT EXISTS idx_devices_code ON registered_devices(device_code);
        `);

        // 9. جدول طاقم العمل والموظفين (Staff & Employees)
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS staff (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                name VARCHAR(150) NOT NULL,
                role VARCHAR(100) NOT NULL DEFAULT 'باريستا',
                phone VARCHAR(50),
                national_id VARCHAR(50),
                salary NUMERIC(10, 2) NOT NULL DEFAULT 0.0,
                salary_type VARCHAR(50) DEFAULT 'monthly', -- 'monthly' شهري، 'daily' يومي، 'hourly' بالساعة
                shift_preference VARCHAR(50) DEFAULT 'morning', -- 'morning' صباحي، 'evening' مسائي، 'all' كلاهما
                hire_date DATE DEFAULT CURRENT_DATE,
                status VARCHAR(50) DEFAULT 'active', -- 'active' نشط، 'on_leave' إجازة، 'inactive' متوقف
                notes TEXT,
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
            CREATE INDEX IF NOT EXISTS idx_staff_tenant ON staff(tenant_id);
        `);
        await dbPool.query(`ALTER TABLE staff ADD COLUMN IF NOT EXISTS fingerprint_id VARCHAR(64);`);
        await dbPool.query(`CREATE INDEX IF NOT EXISTS idx_staff_fingerprint ON staff(tenant_id, fingerprint_id);`);

        // 9.1 جدول بصمة وحضور وانصراف الموظفين (Staff Attendance & Fingerprint Logs)
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS staff_attendance (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                staff_id INTEGER REFERENCES staff(id) ON DELETE SET NULL,
                fingerprint_id VARCHAR(64),
                staff_name VARCHAR(150),
                work_date DATE NOT NULL,
                check_in TIMESTAMP WITH TIME ZONE,
                check_out TIMESTAMP WITH TIME ZONE,
                work_minutes INTEGER DEFAULT 0,
                raw_punches JSONB DEFAULT '[]'::jsonb,
                source VARCHAR(50) DEFAULT 'manual',
                device_sn VARCHAR(100),
                notes TEXT,
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
        `);
        await dbPool.query(`ALTER TABLE staff_attendance ADD COLUMN IF NOT EXISTS fingerprint_id VARCHAR(64);`);
        await dbPool.query(`
            CREATE INDEX IF NOT EXISTS idx_attendance_tenant_date ON staff_attendance(tenant_id, work_date DESC);
            CREATE INDEX IF NOT EXISTS idx_attendance_staff ON staff_attendance(staff_id, work_date DESC);
            CREATE UNIQUE INDEX IF NOT EXISTS idx_attendance_unique_day
                ON staff_attendance(tenant_id, COALESCE(staff_id, 0), COALESCE(fingerprint_id, ''), work_date);
        `);

        // 9.2 جدول إعدادات أجهزة البصمة المرتبطة بالفرع (Fingerprint Devices Config)
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS fingerprint_devices (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL UNIQUE REFERENCES tenants(id) ON DELETE CASCADE,
                device_name VARCHAR(150) DEFAULT 'جهاز البصمة الرئيسي',
                brand VARCHAR(80) DEFAULT 'ZKTeco',
                ip_address VARCHAR(80) DEFAULT '',
                port INTEGER DEFAULT 4370,
                serial_number VARCHAR(120) DEFAULT '',
                api_key VARCHAR(120) DEFAULT '',
                is_active BOOLEAN DEFAULT TRUE,
                last_sync_at TIMESTAMP WITH TIME ZONE,
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
        `);

        // 10. جدول مسيرات رواتب وسلفيات وخصومات الموظفين (Staff Transactions & Payroll)
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS staff_transactions (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                staff_id INTEGER NOT NULL REFERENCES staff(id) ON DELETE CASCADE,
                type VARCHAR(50) NOT NULL, -- 'salary' صرف راتب، 'advance' سلفة، 'bonus' مكافأة، 'deduction' خصم
                amount NUMERIC(10, 2) NOT NULL,
                date DATE DEFAULT CURRENT_DATE,
                notes TEXT,
                cycle_year INTEGER,
                cycle_month INTEGER,
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
            ALTER TABLE staff_transactions ADD COLUMN IF NOT EXISTS cycle_year INTEGER;
            ALTER TABLE staff_transactions ADD COLUMN IF NOT EXISTS cycle_month INTEGER;
            CREATE INDEX IF NOT EXISTS idx_staff_trans_tenant ON staff_transactions(tenant_id);
            CREATE INDEX IF NOT EXISTS idx_staff_trans_staff ON staff_transactions(staff_id);
        `);

        // 11. جدول آراء وتقييمات العملاء عبر كيو آر المنيو (Customer Feedback & Reviews)
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS customer_reviews (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                product_code INTEGER,
                product_name VARCHAR(150),
                customer_name VARCHAR(150) NOT NULL,
                rating INTEGER NOT NULL CHECK (rating >= 1 AND rating <= 5),
                comment TEXT,
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
            CREATE INDEX IF NOT EXISTS idx_reviews_tenant ON customer_reviews(tenant_id);
            CREATE INDEX IF NOT EXISTS idx_reviews_product ON customer_reviews(product_code);
            CREATE INDEX IF NOT EXISTS idx_orders_tenant_date ON orders(tenant_id, date_full DESC);
            CREATE INDEX IF NOT EXISTS idx_products_tenant_cat_code ON products(tenant_id, category, product_code);
            CREATE INDEX IF NOT EXISTS idx_reviews_tenant_created ON customer_reviews(tenant_id, created_at DESC);
            CREATE INDEX IF NOT EXISTS idx_staff_trans_tenant_staff_date ON staff_transactions(tenant_id, staff_id, date DESC, id DESC);
        `);

        // 12. جدول طاولات الكافيه حسب الصالة (VIP / داخلية / خارجية)
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS cafe_tables (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                table_number VARCHAR(50) NOT NULL,
                hall_type VARCHAR(30) NOT NULL CHECK (hall_type IN ('vip', 'indoor', 'outdoor')),
                capacity INTEGER NOT NULL DEFAULT 4 CHECK (capacity >= 1),
                is_active BOOLEAN DEFAULT TRUE,
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                CONSTRAINT unique_tenant_table_number UNIQUE (tenant_id, table_number)
            );
            CREATE INDEX IF NOT EXISTS idx_cafe_tables_tenant_hall ON cafe_tables(tenant_id, hall_type, is_active);
        `);

        // 13. جدول حجوزات الطاولات (Table Reservations) مع منع الحجز المزدوج
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS table_reservations (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                table_id INTEGER NOT NULL REFERENCES cafe_tables(id) ON DELETE CASCADE,
                hall_type VARCHAR(30) NOT NULL CHECK (hall_type IN ('vip', 'indoor', 'outdoor')),
                reservation_date DATE NOT NULL,
                reservation_time VARCHAR(20) NOT NULL,
                guests_count INTEGER NOT NULL CHECK (guests_count >= 1),
                customer_name VARCHAR(150) NOT NULL,
                customer_phone VARCHAR(50) NOT NULL,
                status VARCHAR(30) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'confirmed', 'rejected', 'cancelled')),
                status_token VARCHAR(64),
                manager_notes TEXT,
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
            ALTER TABLE table_reservations ADD COLUMN IF NOT EXISTS status_token VARCHAR(64);
            CREATE UNIQUE INDEX IF NOT EXISTS idx_table_reservations_status_token ON table_reservations(status_token) WHERE status_token IS NOT NULL;
            CREATE INDEX IF NOT EXISTS idx_reservations_tenant_status ON table_reservations(tenant_id, status, reservation_date, reservation_time);
            CREATE UNIQUE INDEX IF NOT EXISTS idx_unique_active_table_reservation
                ON table_reservations (tenant_id, table_id, reservation_date, reservation_time)
                WHERE status IN ('pending', 'confirmed');
        `);

        // 14. جدول جلسات المستخدمين المستمرة
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS user_sessions (
                token VARCHAR(128) PRIMARY KEY,
                user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
                username VARCHAR(100) NOT NULL,
                role VARCHAR(50) NOT NULL,
                tenant_id INTEGER DEFAULT 1,
                active_tenant_id INTEGER DEFAULT 1,
                expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
            CREATE INDEX IF NOT EXISTS idx_user_sessions_expires ON user_sessions(expires_at);
        `);

        // 15. جدول الميزانية وحركات الخزينة
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS budget_entries (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                type VARCHAR(40) NOT NULL,
                amount NUMERIC(12, 2) NOT NULL,
                category VARCHAR(100),
                description TEXT,
                entry_date TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                created_by VARCHAR(100),
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
            CREATE INDEX IF NOT EXISTS idx_budget_entries_tenant ON budget_entries(tenant_id, entry_date DESC);
        `);

        // 16. جداول الموردين وفواتير الشراء والدفعات
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS suppliers (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                name VARCHAR(150) NOT NULL,
                phone VARCHAR(50),
                address VARCHAR(255),
                notes TEXT,
                last_transaction_date TIMESTAMP WITH TIME ZONE,
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
            CREATE INDEX IF NOT EXISTS idx_suppliers_tenant ON suppliers(tenant_id);

            CREATE TABLE IF NOT EXISTS purchase_invoices (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                supplier_id INTEGER NOT NULL REFERENCES suppliers(id) ON DELETE CASCADE,
                invoice_number VARCHAR(100),
                total_amount NUMERIC(12, 2) NOT NULL DEFAULT 0,
                amount_paid NUMERIC(12, 2) NOT NULL DEFAULT 0,
                remaining_amount NUMERIC(12, 2) NOT NULL DEFAULT 0,
                is_paid BOOLEAN NOT NULL DEFAULT FALSE,
                due_date DATE,
                notes TEXT,
                created_by VARCHAR(100),
                transaction_date TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
            CREATE INDEX IF NOT EXISTS idx_purchase_invoices_tenant ON purchase_invoices(tenant_id, supplier_id);

            CREATE TABLE IF NOT EXISTS purchase_invoice_items (
                id SERIAL PRIMARY KEY,
                purchase_invoice_id INTEGER NOT NULL REFERENCES purchase_invoices(id) ON DELETE CASCADE,
                material_id INTEGER NOT NULL REFERENCES raw_materials(id) ON DELETE CASCADE,
                material_name VARCHAR(150) NOT NULL,
                unit VARCHAR(50),
                quantity NUMERIC(12, 3) NOT NULL,
                unit_cost NUMERIC(12, 4) NOT NULL DEFAULT 0,
                total_cost NUMERIC(12, 2) NOT NULL DEFAULT 0
            );

            CREATE TABLE IF NOT EXISTS supplier_payments (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                purchase_invoice_id INTEGER NOT NULL REFERENCES purchase_invoices(id) ON DELETE CASCADE,
                amount_paid NUMERIC(12, 2) NOT NULL,
                notes TEXT,
                created_by VARCHAR(100),
                payment_date TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
        `);

        // 17. جداول الفواتير المعلّقة والطاولات المشغولة والمرتجعات
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS drafts (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                user_id INTEGER REFERENCES users(id) ON DELETE SET NULL,
                username VARCHAR(100),
                title VARCHAR(200),
                table_name VARCHAR(100) NOT NULL,
                payment_type VARCHAR(50) DEFAULT 'كاش',
                discount_value NUMERIC(10, 2) DEFAULT 0,
                discount_is_percent BOOLEAN DEFAULT TRUE,
                items JSONB NOT NULL DEFAULT '[]',
                notes TEXT,
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
            CREATE INDEX IF NOT EXISTS idx_drafts_tenant ON drafts(tenant_id);

            CREATE TABLE IF NOT EXISTS busy_tables (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                table_name VARCHAR(100) NOT NULL,
                marked_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                CONSTRAINT unique_tenant_busy_table UNIQUE (tenant_id, table_name)
            );

            CREATE TABLE IF NOT EXISTS order_returns (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                order_id VARCHAR(50) NOT NULL,
                product_code INTEGER,
                product_name VARCHAR(150) NOT NULL,
                quantity INTEGER NOT NULL CHECK (quantity >= 1),
                unit_price NUMERIC(10, 2) NOT NULL,
                unit_cost NUMERIC(10, 2) DEFAULT 0,
                total_return_amount NUMERIC(10, 2) NOT NULL,
                profit_impact NUMERIC(10, 2) NOT NULL DEFAULT 0,
                refund_amount NUMERIC(10, 2) NOT NULL DEFAULT 0,
                restore_stock BOOLEAN DEFAULT TRUE,
                reason VARCHAR(200),
                notes TEXT,
                processed_by VARCHAR(100),
                return_date TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
            CREATE INDEX IF NOT EXISTS idx_order_returns_tenant ON order_returns(tenant_id, order_id);
        `);

        // 18. جداول الدفع الآجل والمخازن المتعددة والتجار ومرتجعات الموردين والمرتجعات قيد المعالجة (Ziyad Full Parity)
        await dbPool.query(`
            CREATE TABLE IF NOT EXISTS order_payments (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                order_id VARCHAR(50) NOT NULL,
                amount_paid NUMERIC(12, 2) NOT NULL,
                payment_method_notes TEXT,
                created_by VARCHAR(100),
                payment_date TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
            CREATE INDEX IF NOT EXISTS idx_order_payments_tenant ON order_payments(tenant_id, order_id);

            CREATE TABLE IF NOT EXISTS warehouses (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                name VARCHAR(150) NOT NULL,
                location VARCHAR(255),
                is_default BOOLEAN DEFAULT FALSE,
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                CONSTRAINT unique_tenant_warehouse_name UNIQUE (tenant_id, name)
            );
            CREATE INDEX IF NOT EXISTS idx_warehouses_tenant ON warehouses(tenant_id);

            CREATE TABLE IF NOT EXISTS warehouse_products (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                warehouse_id INTEGER NOT NULL REFERENCES warehouses(id) ON DELETE CASCADE,
                product_code INTEGER NOT NULL,
                quantity INTEGER NOT NULL DEFAULT 0,
                pending_returns INTEGER NOT NULL DEFAULT 0,
                waiting_supplier_returns INTEGER NOT NULL DEFAULT 0,
                rejected_supplier_returns INTEGER NOT NULL DEFAULT 0,
                CONSTRAINT unique_tenant_warehouse_product UNIQUE (tenant_id, warehouse_id, product_code)
            );
            CREATE INDEX IF NOT EXISTS idx_warehouse_products_tenant ON warehouse_products(tenant_id, warehouse_id);

            CREATE TABLE IF NOT EXISTS traders (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                name VARCHAR(150) NOT NULL,
                phone VARCHAR(50),
                address VARCHAR(255),
                notes TEXT,
                last_transaction_date TIMESTAMP WITH TIME ZONE,
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
            CREATE INDEX IF NOT EXISTS idx_traders_tenant ON traders(tenant_id);

            CREATE TABLE IF NOT EXISTS trader_transactions (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                trader_id INTEGER NOT NULL REFERENCES traders(id) ON DELETE CASCADE,
                transaction_date TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                due_date DATE,
                amount_due NUMERIC(12, 2) NOT NULL DEFAULT 0,
                amount_paid NUMERIC(12, 2) NOT NULL DEFAULT 0,
                remaining_amount NUMERIC(12, 2) NOT NULL DEFAULT 0,
                discount NUMERIC(12, 2) NOT NULL DEFAULT 0,
                is_paid BOOLEAN NOT NULL DEFAULT FALSE,
                salesperson_name VARCHAR(100),
                notes TEXT
            );
            CREATE INDEX IF NOT EXISTS idx_trader_tx_tenant ON trader_transactions(tenant_id, trader_id);

            CREATE TABLE IF NOT EXISTS trader_transaction_items (
                id SERIAL PRIMARY KEY,
                trader_transaction_id INTEGER NOT NULL REFERENCES trader_transactions(id) ON DELETE CASCADE,
                product_code INTEGER NOT NULL,
                product_name VARCHAR(150) NOT NULL,
                quantity INTEGER NOT NULL,
                quantity_returned INTEGER NOT NULL DEFAULT 0,
                price_per_unit NUMERIC(12, 2) NOT NULL,
                custom_price NUMERIC(12, 2),
                price_type VARCHAR(30) DEFAULT 'WHOLESALE',
                item_discount NUMERIC(12, 2) NOT NULL DEFAULT 0
            );

            CREATE TABLE IF NOT EXISTS trader_payments (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                trader_transaction_id INTEGER NOT NULL REFERENCES trader_transactions(id) ON DELETE CASCADE,
                amount_paid NUMERIC(12, 2) NOT NULL,
                notes TEXT,
                created_by VARCHAR(100),
                payment_date TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );

            CREATE TABLE IF NOT EXISTS trader_returns (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                trader_id INTEGER NOT NULL REFERENCES traders(id) ON DELETE CASCADE,
                original_trader_transaction_id INTEGER REFERENCES trader_transactions(id) ON DELETE SET NULL,
                product_code INTEGER,
                product_name VARCHAR(150) NOT NULL,
                quantity_returned INTEGER NOT NULL,
                price_per_unit_at_return NUMERIC(12, 2) NOT NULL,
                total_return_value NUMERIC(12, 2) NOT NULL,
                profit_impact NUMERIC(12, 2) NOT NULL DEFAULT 0,
                reason VARCHAR(200),
                return_date TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );

            CREATE TABLE IF NOT EXISTS supplier_returns (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                supplier_id INTEGER NOT NULL REFERENCES suppliers(id) ON DELETE CASCADE,
                original_purchase_invoice_id INTEGER REFERENCES purchase_invoices(id) ON DELETE SET NULL,
                product_code INTEGER,
                material_id INTEGER REFERENCES raw_materials(id) ON DELETE SET NULL,
                item_name VARCHAR(150) NOT NULL,
                quantity_returned NUMERIC(12, 3) NOT NULL,
                price_per_unit_at_return NUMERIC(12, 2) NOT NULL,
                total_return_value NUMERIC(12, 2) NOT NULL,
                profit_impact NUMERIC(12, 2) NOT NULL DEFAULT 0,
                status VARCHAR(30) NOT NULL DEFAULT 'PENDING',
                resolution_type VARCHAR(30),
                returned_item_id INTEGER,
                reason VARCHAR(200),
                return_date TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );

            CREATE TABLE IF NOT EXISTS returned_items (
                id SERIAL PRIMARY KEY,
                tenant_id INTEGER NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
                source_type VARCHAR(30) NOT NULL DEFAULT 'customer',
                order_return_id INTEGER REFERENCES order_returns(id) ON DELETE CASCADE,
                trader_return_id INTEGER REFERENCES trader_returns(id) ON DELETE CASCADE,
                product_code INTEGER,
                product_name VARCHAR(150) NOT NULL,
                quantity INTEGER NOT NULL,
                original_quantity INTEGER NOT NULL,
                destination VARCHAR(40),
                processed BOOLEAN NOT NULL DEFAULT FALSE,
                created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
                updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
            );
            CREATE INDEX IF NOT EXISTS idx_returned_items_tenant ON returned_items(tenant_id, processed);

            ALTER TABLE purchase_invoice_items ALTER COLUMN material_id DROP NOT NULL;
            ALTER TABLE purchase_invoice_items ADD COLUMN IF NOT EXISTS product_code INTEGER;
            ALTER TABLE purchase_invoice_items ADD COLUMN IF NOT EXISTS item_type VARCHAR(30) DEFAULT 'material';
        `);

        // تهيئة الفرع الرئيسي الافتراضي (Default Tenant)
        const tenantCheck = await dbPool.query(`SELECT * FROM tenants WHERE code = 'main' OR id = 1`);
        let defaultTenantId = 1;
        if (tenantCheck.rows.length === 0) {
            const insertTenant = await dbPool.query(`
                INSERT INTO tenants (name, code, phone, address, tax_rate)
                VALUES ('ASCS Cafe - الفرع الرئيسي', 'main', '01012345678', 'الفرع الرئيسي', 0.10)
                RETURNING id;
            `);
            defaultTenantId = insertTenant.rows[0].id;
            console.log('✅ Default main branch created (Tenant ID:', defaultTenantId, ')');
        } else {
            defaultTenantId = tenantCheck.rows[0].id;
        }

        const existingSuperAdmin = await dbPool.query("SELECT id FROM users WHERE role = 'super_admin' LIMIT 1");
        if (existingSuperAdmin.rows.length === 0) {
            const superAdminUsername = String(process.env.SEED_SUPERADMIN_USERNAME || '').trim();
            const superAdminPassword = String(process.env.SEED_SUPERADMIN_PASSWORD || '');
            if (superAdminUsername.length < 3) {
                throw new Error('SEED_SUPERADMIN_USERNAME is required to provision the first super-admin account.');
            }
            if (superAdminPassword.length < 12 || /^(replace|change)[_-]/i.test(superAdminPassword)) {
                throw new Error('SEED_SUPERADMIN_PASSWORD (at least 12 characters) is required to provision the first super-admin account.');
            }
            const superAdminHash = await bcrypt.hash(superAdminPassword, 10);
            await dbPool.query(
                `INSERT INTO users (username, password, role, tenant_id, phone, is_active)
                 VALUES ($1, $2, 'super_admin', $3, $4, TRUE)`,
                [superAdminUsername, superAdminHash, defaultTenantId, '01000000001']
            );
        }

        const usersToSeed = [
            {
                username: 'islam',
                passwordPlain: '12345678',
                role: 'admin',
                tenant_id: defaultTenantId,
                phone: '01000000002'
            },
            {
                username: 'mohamed',
                passwordPlain: '12345678',
                role: 'cashier',
                tenant_id: defaultTenantId,
                phone: '01000000003'
            }
        ];

        for (const u of usersToSeed) {
            const existing = await dbPool.query('SELECT id FROM users WHERE username = $1', [u.username]);
            if (!u.passwordPlain) continue;
            const hashedPassword = await bcrypt.hash(u.passwordPlain, 10);

            if (existing.rows.length === 0) {
                await dbPool.query(
                    `INSERT INTO users (username, password, role, tenant_id, phone, is_active)
                     VALUES ($1, $2, $3, $4, $5, TRUE)`,
                    [u.username, hashedPassword, u.role, u.tenant_id, u.phone]
                );
                console.log(`✅ Created account: ${u.username} (${u.role}) successfully.`);
            }
        }

        // إدراج المنتجات الافتراضية للفرع إذا لم تكن موجودة
        const prodCount = await dbPool.query('SELECT COUNT(*) FROM products WHERE tenant_id = $1', [defaultTenantId]);
        if (parseInt(prodCount.rows[0].count, 10) === 0) {
            console.log('📦 Seeding default menu products for main branch...');
            for (const p of initialProducts) {
                await dbPool.query(
                    `INSERT INTO products (product_code, tenant_id, name, price, cost_price, category, stock, image_url)
                     VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
                     ON CONFLICT (tenant_id, product_code) DO NOTHING`,
                    [p.id, defaultTenantId, p.name, p.price, p.cost_price || 0, p.category, p.stock, p.image_url]
                );
            }
            console.log(`✅ Seeded ${initialProducts.length} drink products with images and prices.`);
        } else {
            // تنظيف أي أصناف أكل أو حلويات قديمة لتحويل النظام إلى مشروبات فقط
            await dbPool.query(`DELETE FROM products WHERE category NOT IN ('hot_drinks', 'cold_drinks', 'juices')`);
            await dbPool.query(`DELETE FROM category_material_rules WHERE category NOT IN ('hot_drinks', 'cold_drinks', 'juices')`);
            await dbPool.query(`DELETE FROM raw_materials WHERE category = 'food'`);
            await dbPool.query(`UPDATE raw_materials SET category = 'syrups' WHERE category = 'sweets'`);
            await dbPool.query(`UPDATE staff SET role = 'باريستا عصائر ومشروبات', notes = 'مسؤول بار العصائر الفريش والمشروبات الباردة' WHERE role = 'شيف وجبات وساندوتشات'`);
            await dbPool.query(`DELETE FROM customer_reviews WHERE product_code BETWEEN 32 AND 53`);

            // تحديث سعر التكلفة/المخزن وروابط الصور لجميع المشروبات
            for (const p of initialProducts) {
                await dbPool.query(
                    `UPDATE products 
                     SET cost_price = COALESCE(NULLIF(cost_price, 0), $1),
                         image_url = COALESCE(NULLIF(image_url, ''), $2)
                     WHERE product_code = $3`,
                    [p.cost_price, p.image_url, p.id]
                );
            }
            await dbPool.query(`
                UPDATE products 
                SET cost_price = ROUND(price * 0.45, 2) 
                WHERE cost_price IS NULL OR cost_price = 0
            `);
        }

        // إدراج المواد الخام الافتراضية للفرع إذا لم تكن موجودة
        const matCount = await dbPool.query('SELECT COUNT(*) FROM raw_materials WHERE tenant_id = $1', [defaultTenantId]);
        if (parseInt(matCount.rows[0].count, 10) === 0) {
            console.log('🌾 Seeding default raw materials inventory...');
            for (const m of initialRawMaterials) {
                await dbPool.query(
                    `INSERT INTO raw_materials (tenant_id, name, quantity, unit, min_alert, category)
                     VALUES ($1, $2, $3, $4, $5, $6)`,
                    [defaultTenantId, m.name, m.quantity, m.unit, m.min_alert, m.category]
                );
            }
            console.log(`✅ Seeded ${initialRawMaterials.length} raw materials successfully.`);
        }

        // تجهيز قواعد الخصم الافتراضية للأكواب حسب القسم إذا لم تكن موجودة
        const ruleCount = await dbPool.query('SELECT COUNT(*) FROM category_material_rules WHERE tenant_id = $1', [defaultTenantId]);
        if (parseInt(ruleCount.rows[0].count, 10) === 0) {
            const matsRes = await dbPool.query(
                'SELECT id, name FROM raw_materials WHERE tenant_id = $1',
                [defaultTenantId]
            );
            const paperCup = matsRes.rows.find((m) => m.name.includes('أكواب ورقية'));
            const plasticCup = matsRes.rows.find((m) => m.name.includes('أكواب بلاستيك'));
            const defaultRules = [
                paperCup ? { category: 'hot_drinks', materialId: paperCup.id, qty: 1 } : null,
                plasticCup ? { category: 'cold_drinks', materialId: plasticCup.id, qty: 1 } : null,
                plasticCup ? { category: 'juices', materialId: plasticCup.id, qty: 1 } : null,
            ].filter(Boolean);

            for (const rule of defaultRules) {
                await dbPool.query(
                    `INSERT INTO category_material_rules (tenant_id, category, material_id, quantity_per_unit)
                     VALUES ($1, $2, $3, $4)
                     ON CONFLICT (tenant_id, category, material_id) DO NOTHING`,
                    [defaultTenantId, rule.category, rule.materialId, rule.qty]
                );
            }
        }

        // إدراج طاقم العمل الافتراضي للفرع إذا لم يكن موجوداً
        const staffCount = await dbPool.query('SELECT COUNT(*) FROM staff WHERE tenant_id = $1', [defaultTenantId]);
        if (parseInt(staffCount.rows[0].count, 10) === 0) {
            console.log('👥 Seeding default staff members...');
            for (const s of initialStaff) {
                await dbPool.query(
                    `INSERT INTO staff (tenant_id, name, role, phone, national_id, salary, salary_type, shift_preference, status, notes)
                     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)`,
                    [defaultTenantId, s.name, s.role, s.phone, s.national_id, s.salary, s.salary_type, s.shift_preference, s.status, s.notes]
                );
            }
            console.log(`✅ Seeded ${initialStaff.length} staff members successfully.`);
        }

        // إدراج التقييمات الافتراضية للعملاء إذا لم تكن موجودة (Customer Reviews)
        const revCount = await dbPool.query('SELECT COUNT(*) FROM customer_reviews WHERE tenant_id = $1', [defaultTenantId]);
        if (parseInt(revCount.rows[0].count, 10) === 0) {
            console.log('💬 Seeding default customer reviews...');
            for (const r of initialCustomerReviews) {
                await dbPool.query(
                    `INSERT INTO customer_reviews (tenant_id, product_code, product_name, customer_name, rating, comment)
                     VALUES ($1, $2, $3, $4, $5, $6)`,
                    [defaultTenantId, r.product_code, r.product_name, r.customer_name, r.rating, r.comment]
                );
            }
            console.log(`✅ Seeded ${initialCustomerReviews.length} customer reviews successfully.`);
        }

        // إدراج الطاولات الافتراضية للفرع إذا لم تكن موجودة (VIP / داخلية / خارجية)
        const tablesCount = await dbPool.query('SELECT COUNT(*) FROM cafe_tables WHERE tenant_id = $1', [defaultTenantId]);
        if (parseInt(tablesCount.rows[0].count, 10) === 0) {
            console.log('🪑 Seeding default cafe tables (VIP / Indoor / Outdoor)...');
            for (const t of initialCafeTables) {
                await dbPool.query(
                    `INSERT INTO cafe_tables (tenant_id, table_number, hall_type, capacity, is_active)
                     VALUES ($1, $2, $3, $4, TRUE)
                     ON CONFLICT (tenant_id, table_number) DO NOTHING`,
                    [defaultTenantId, t.table_number, t.hall_type, t.capacity]
                );
            }
            console.log(`✅ Seeded ${initialCafeTables.length} cafe tables successfully.`);
        }

        // ضمان وجود مخزن رئيسي افتراضي لكل فرع وربط المنتجات غير المرتبطة به
        const allTenants = await dbPool.query(`SELECT id FROM tenants`);
        for (const tRow of allTenants.rows) {
            const tid = tRow.id;
            const whCheck = await dbPool.query(`SELECT id FROM warehouses WHERE tenant_id = $1 ORDER BY is_default DESC, id ASC LIMIT 1`, [tid]);
            let mainWhId = whCheck.rows[0]?.id;
            if (!mainWhId) {
                const insWh = await dbPool.query(
                    `INSERT INTO warehouses (tenant_id, name, location, is_default)
                     VALUES ($1, 'المخزن الرئيسي', 'الفرع الرئيسي', TRUE)
                     ON CONFLICT (tenant_id, name) DO UPDATE SET is_default = TRUE
                     RETURNING id`,
                    [tid]
                );
                mainWhId = insWh.rows[0].id;
            }
            await dbPool.query(
                `UPDATE products
                 SET main_warehouse_id = COALESCE(main_warehouse_id, $1),
                     wholesale_price = CASE WHEN COALESCE(wholesale_price, 0) <= 0 THEN ROUND(price * 0.85, 2) ELSE wholesale_price END,
                     wholesale_of_wholesale_price = CASE WHEN COALESCE(wholesale_of_wholesale_price, 0) <= 0 THEN ROUND(price * 0.75, 2) ELSE wholesale_of_wholesale_price END
                 WHERE tenant_id = $2`,
                [mainWhId, tid]
            );
            await dbPool.query(
                `INSERT INTO warehouse_products (tenant_id, warehouse_id, product_code, quantity)
                 SELECT tenant_id, main_warehouse_id, product_code, GREATEST(0, COALESCE(stock, 0))
                 FROM products
                 WHERE tenant_id = $1 AND main_warehouse_id IS NOT NULL
                 ON CONFLICT (tenant_id, warehouse_id, product_code) DO NOTHING`,
                [tid]
            );
        }

        console.log('🚀 PostgreSQL database initialization complete!');
    } catch (err) {
        console.error('❌ Database initialization error:', err);
        throw err;
    }
}

export default pool;