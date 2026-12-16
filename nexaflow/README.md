# إدارة عمليات المخازن (NexaFlow)

تطبيق متكامل لإدارة العمليات اليومية لفريق قسم المخازن باللغة العربية بالكامل (`RTL`) باستخدام **Flutter + Supabase Free Tier**.

## خطوات التشغيل السريع

1. **إعداد قاعدة البيانات (Supabase):**
   - افتح **SQL Editor** في مشروعك على Supabase.
   - انسخ محتوى الملف `supabase/schema.sql` وقم بتشغيله كاملاً.
   - ثم قم بتشغيل الملف `supabase/migration_admin_studio.sql` لتفعيل **استديو الإدارة** والحقول الديناميكية وإنشاء الحسابات من داخل التطبيق.
   - من **Authentication > Users** أنشئ حسابات الموظفين، مع إضافة البيانات التالية في `User Metadata` عند إنشاء كل مستخدم:
     ```json
     {
       "full_name": "أحمد محمد",
       "employee_code": "WH-101",
       "role": "supervisor"
     }
     ```
     الأدوار المتاحة: `admin`, `supervisor`, `shipping`, `worker`.

2. **إعداد مفاتيح الاتصال:**
   - انسخ `env.json.example` إلى `env.json` وضع `SUPABASE_URL` و `SUPABASE_ANON_KEY`.

3. **تثبيت المكتبات والتشغيل:**
   ```bash
   flutter pub get
   flutter run -d chrome --dart-define-from-file=env.json
   ```

4. **بناء ملف Android APK للتثبيت المباشر:**
   ```bash
   flutter build apk --release --dart-define-from-file=env.json
   ```

5. **بناء Web PWA للنشر المجاني (Cloudflare Pages / GitHub Pages):**
   ```bash
   flutter build web --release --dart-define-from-file=env.json
   ```
