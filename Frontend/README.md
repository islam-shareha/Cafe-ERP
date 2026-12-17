# كافيه الباشمهندس — تطبيق Flutter (ASCS Company)

نفس النظام القديم (Express + MongoDB) بس بواجهة Flutter تشتغل موبايل / ويب / ديسكتوب.

## 1) السيرفر
- استبدل `server.js` القديم بالنسخة المعدّلة المرفقة (بتضيف `/api/login` و `/api/admin-login` و `/api/logout` و `POST /api/users`).
- شغّله: `npm start`  (بيفضل على بورت 3000)

## 2) المشروع
```bash
cd cafe_app
flutter create --platforms=android,ios,web .   # بيولّد فولدرات المنصات (مش هيمسح lib ولا pubspec)
flutter pub get
```
**أندرويد:** ضيف في `android/app/src/main/AndroidManifest.xml` قبل `<application`:
```xml
<uses-permission android:name="android.permission.INTERNET"/>
```
ولو السيرفر HTTP عادي (مش HTTPS) ضيف على وسم `<application` : `android:usesCleartextTraffic="true"`

## 3) التشغيل
```bash
# محاكي أندرويد (الافتراضي 10.0.2.2:3000 = جهازك)
flutter run

# موبايل حقيقي: حط IP جهازك على نفس الشبكة
flutter run --dart-define=API_URL=http://192.168.1.10:3000
```

## 4) الويب (من نفس سيرفر Express)
```bash
flutter build web --base-href /app/
# انسخ محتوى build/web إلى فولدر Frontend/flutter_web
```
- الدخول: `http://localhost:3000/app/login`
- **دخول الأدمن (URL لوحده):** `http://localhost:3000/app/admin-login`

## المسارات (Routes)
| المسار | الشاشة |
|---|---|
| `/login` | دخول الموظفين (فيه زرار "تسجيل الدخول كأدمن") |
| `/admin-login` | دخول الأدمن — مسار API لوحده وبيرفض أي حساب مش أدمن |
| `/forgot-password` | استعادة كلمة المرور بالموبايل |
| `/cafe` | الكاشير / المخزن / الفواتير / الطاولات / المطبخ / التقارير |
| `/users` | إدارة المستخدمين (أدمن) |

## ملاحظات
- طباعة الفاتورة بتستخدم `printing` + خط Cairo من Google Fonts (محتاج إنترنت أول مرة).
- شاشة المطبخ وحالة الطاولات محلية على الجهاز زي النسخة القديمة (localStorage → shared_preferences).
