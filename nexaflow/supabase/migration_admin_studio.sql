-- ============================================================================
-- ترقية قاعدة البيانات لإضافة: استديو الأدمن + الحقول الديناميكية + إنشاء الحسابات من التطبيق
-- نفّذ هذا السكريبت بالكامل في Supabase SQL Editor (آمن ولا يحذف أي بيانات حالية)
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- 1. إضافة عمود custom_data لتخزين قيم الحقول المخصصة في الجداول الأساسية
ALTER TABLE public.warehouse_logs
  ADD COLUMN IF NOT EXISTS custom_data jsonb NOT NULL DEFAULT '{}'::jsonb;

ALTER TABLE public.work_orders
  ADD COLUMN IF NOT EXISTS custom_data jsonb NOT NULL DEFAULT '{}'::jsonb;

ALTER TABLE public.items
  ADD COLUMN IF NOT EXISTS custom_data jsonb NOT NULL DEFAULT '{}'::jsonb;

-- 2. تحديث View متابعة أوامر الشغل لتضمين custom_data
DROP VIEW IF EXISTS public.work_orders_summary;
CREATE VIEW public.work_orders_summary
WITH (security_invoker = true) AS
SELECT
  wo.id,
  wo.order_number,
  wo.client_name,
  wo.target_item_id,
  i.name AS item_name,
  i.sku_barcode AS item_sku,
  wo.target_quantity,
  wo.unit,
  wo.status,
  wo.notes,
  wo.custom_data,
  wo.created_by,
  p.full_name AS created_by_name,
  wo.created_at,
  wo.updated_at,

  COALESCE(
    SUM(wl.quantity) FILTER (
      WHERE wl.main_category = 'بستانا'
        AND wl.sub_category = 'التعبئة'
        AND wl.movement_type = 'صرف'
    ),
    0
  )::numeric(12,2) AS total_issued,

  COALESCE(
    SUM(wl.quantity) FILTER (
      WHERE wl.main_category = 'بستانا'
        AND wl.sub_category = 'التعبئة'
        AND wl.movement_type = 'استلام'
    ),
    0
  )::numeric(12,2) AS total_received,

  COALESCE(
    SUM(wl.quantity) FILTER (
      WHERE wl.main_category = 'الشحن'
        AND wl.sub_category = 'التصدير'
    ),
    0
  )::numeric(12,2) AS total_exported,

  GREATEST(
    wo.target_quantity - COALESCE(
      SUM(wl.quantity) FILTER (
        WHERE wl.main_category = 'بستانا'
          AND wl.sub_category = 'التعبئة'
          AND wl.movement_type = 'استلام'
      ),
      0
    ),
    0
  )::numeric(12,2) AS remaining_qty,

  ROUND(
    LEAST(
      (
        COALESCE(
          SUM(wl.quantity) FILTER (
            WHERE wl.main_category = 'بستانا'
              AND wl.sub_category = 'التعبئة'
              AND wl.movement_type = 'استلام'
          ),
          0
        ) / NULLIF(wo.target_quantity, 0)
      ) * 100,
      100
    ),
    2
  )::numeric(5,2) AS progress_percentage

FROM public.work_orders wo
INNER JOIN public.items i ON i.id = wo.target_item_id
INNER JOIN public.profiles p ON p.id = wo.created_by
LEFT JOIN public.warehouse_logs wl ON wl.work_order_id = wo.id
GROUP BY
  wo.id,
  wo.order_number,
  wo.client_name,
  wo.target_item_id,
  i.name,
  i.sku_barcode,
  wo.target_quantity,
  wo.unit,
  wo.status,
  wo.notes,
  wo.custom_data,
  wo.created_by,
  p.full_name,
  wo.created_at,
  wo.updated_at;

-- 3. جدول الحقول الديناميكية المخصصة (custom_fields)
CREATE TABLE IF NOT EXISTS public.custom_fields (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  target_entity text NOT NULL CHECK (target_entity IN ('warehouse_log', 'work_order', 'item')),
  field_key text NOT NULL CHECK (char_length(trim(field_key)) >= 1),
  label text NOT NULL CHECK (char_length(trim(label)) >= 1),
  field_type text NOT NULL CHECK (field_type IN ('text', 'number', 'dropdown', 'boolean', 'date')),
  options jsonb NOT NULL DEFAULT '[]'::jsonb,
  is_required boolean NOT NULL DEFAULT false,
  is_active boolean NOT NULL DEFAULT true,
  applies_to_main_category text CHECK (
    applies_to_main_category IS NULL OR applies_to_main_category IN ('الغير', 'الشحن', 'بستانا')
  ),
  applies_to_sub_category text CHECK (
    applies_to_sub_category IS NULL OR applies_to_sub_category IN ('تحميلات', 'تصنيع', 'التصدير', 'التصنيع', 'التعبئة', 'التجفيد', 'التحويل', 'المشتريات', 'المبيعات')
  ),
  applies_to_movement_type text CHECK (
    applies_to_movement_type IS NULL OR applies_to_movement_type IN ('صرف', 'استلام', 'تحويل', 'عام')
  ),
  placeholder text,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (target_entity, field_key)
);

ALTER TABLE public.custom_fields
  ADD COLUMN IF NOT EXISTS applies_to_movement_type text CHECK (
    applies_to_movement_type IS NULL OR applies_to_movement_type IN ('صرف', 'استلام', 'تحويل', 'عام')
  );

DROP TRIGGER IF EXISTS trg_custom_fields_updated_at ON public.custom_fields;
CREATE TRIGGER trg_custom_fields_updated_at
  BEFORE UPDATE ON public.custom_fields
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- 4. جدول إعدادات الاستديو (studio_settings) لتعديل الحقول الأساسية ووحدات القياس
CREATE TABLE IF NOT EXISTS public.studio_settings (
  key text PRIMARY KEY,
  value jsonb NOT NULL,
  updated_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  updated_at timestamptz NOT NULL DEFAULT now()
);

DROP TRIGGER IF EXISTS trg_studio_settings_updated_at ON public.studio_settings;
CREATE TRIGGER trg_studio_settings_updated_at
  BEFORE UPDATE ON public.studio_settings
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

INSERT INTO public.studio_settings (key, value)
VALUES
  (
    'built_in_fields_config',
    '{
      "batch_number": {"label": "رقم التشغيلة / الباتش", "visible": true, "required": false},
      "reference_no": {"label": "رقم المرجع / البوليصة / الإذن", "visible": true, "required": false},
      "notes": {"label": "ملاحظات إضافية", "visible": true, "required": false},
      "image_attachment": {"label": "إرفاق صورة", "visible": true, "required": false}
    }'::jsonb
  ),
  (
    'measurement_units',
    '["كرتونة", "كجم", "باليت", "قطعة", "طن", "شكارة"]'::jsonb
  ),
  (
    'warehouses_list',
    '["المخزن الرئيسي", "مخزن الخامات", "مخزن التام", "الثلاجة 1", "الثلاجة 2", "مخزن التعبئة", "مخزن التصدير"]'::jsonb
  )
ON CONFLICT (key) DO NOTHING;

-- 5. سياسات RLS والصلاحيات للجداول الجديدة
ALTER TABLE public.custom_fields ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.studio_settings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "custom_fields_select_active" ON public.custom_fields;
CREATE POLICY "custom_fields_select_active"
  ON public.custom_fields
  FOR SELECT
  TO authenticated
  USING (public.is_active_user());

DROP POLICY IF EXISTS "custom_fields_manage_admin" ON public.custom_fields;
CREATE POLICY "custom_fields_manage_admin"
  ON public.custom_fields
  FOR ALL
  TO authenticated
  USING (public.has_role(ARRAY['admin']))
  WITH CHECK (public.has_role(ARRAY['admin']));

DROP POLICY IF EXISTS "studio_settings_select_active" ON public.studio_settings;
CREATE POLICY "studio_settings_select_active"
  ON public.studio_settings
  FOR SELECT
  TO authenticated
  USING (public.is_active_user());

DROP POLICY IF EXISTS "studio_settings_manage_admin" ON public.studio_settings;
CREATE POLICY "studio_settings_manage_admin"
  ON public.studio_settings
  FOR ALL
  TO authenticated
  USING (public.has_role(ARRAY['admin']))
  WITH CHECK (public.has_role(ARRAY['admin']));

-- السماح للأدمن بحذف الأصناف غير المرتبطة بحركات
DROP POLICY IF EXISTS "items_delete_admin" ON public.items;
CREATE POLICY "items_delete_admin"
  ON public.items
  FOR DELETE
  TO authenticated
  USING (public.has_role(ARRAY['admin']));

GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT SELECT ON public.work_orders_summary TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.custom_fields TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.studio_settings TO authenticated;
GRANT DELETE ON public.items TO authenticated;

-- تفعيل البث اللحظي لجداول الاستديو
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'custom_fields'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.custom_fields;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'studio_settings'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.studio_settings;
  END IF;
END $$;

-- ============================================================================
-- 6. دوال إدارة المستخدمين من داخل التطبيق (للأدمن فقط - Admin RPCs)
-- ============================================================================

-- عرض جميع حسابات الموظفين مع البريد الإلكتروني
CREATE OR REPLACE FUNCTION public.admin_list_users()
RETURNS TABLE (
  id uuid,
  full_name text,
  employee_code text,
  email text,
  role text,
  is_active boolean,
  created_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
BEGIN
  IF NOT public.has_role(ARRAY['admin']) THEN
    RAISE EXCEPTION 'هذه العملية متاحة لمدير النظام فقط' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    p.id,
    p.full_name,
    p.employee_code,
    u.email::text,
    p.role,
    p.is_active,
    p.created_at
  FROM public.profiles p
  INNER JOIN auth.users u ON u.id = p.id
  ORDER BY p.created_at DESC;
END;
$$;

-- إنشاء حساب موظف جديد بالكامل (Auth + Identity + Profile) بدون تسجيل خروج الأدمن
CREATE OR REPLACE FUNCTION public.admin_create_user(
  p_email text,
  p_password text,
  p_full_name text,
  p_employee_code text,
  p_role text
)
RETURNS TABLE (
  id uuid,
  full_name text,
  employee_code text,
  email text,
  role text,
  is_active boolean,
  created_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
#variable_conflict use_column
DECLARE
  v_user_id uuid := gen_random_uuid();
  v_email text := lower(trim(p_email));
  v_full_name text := trim(p_full_name);
  v_code text := trim(p_employee_code);
  v_role text := trim(p_role);
BEGIN
  IF NOT public.has_role(ARRAY['admin']) THEN
    RAISE EXCEPTION 'هذه العملية متاحة لمدير النظام فقط' USING ERRCODE = '42501';
  END IF;

  IF v_email = '' OR position('@' in v_email) = 0 THEN
    RAISE EXCEPTION 'يرجى إدخال بريد إلكتروني صحيح';
  END IF;

  IF char_length(p_password) < 6 THEN
    RAISE EXCEPTION 'يجب أن تكون كلمة المرور 6 أحرف على الأقل';
  END IF;

  IF char_length(v_full_name) < 2 THEN
    RAISE EXCEPTION 'يرجى إدخال اسم الموظف الكامل';
  END IF;

  IF char_length(v_code) < 2 THEN
    RAISE EXCEPTION 'يرجى إدخال كود موظف صحيح';
  END IF;

  IF v_role NOT IN ('admin', 'supervisor', 'shipping', 'worker') THEN
    RAISE EXCEPTION 'الدور الوظيفي غير صالح';
  END IF;

  IF EXISTS (SELECT 1 FROM auth.users u WHERE lower(u.email) = v_email) THEN
    RAISE EXCEPTION 'البريد الإلكتروني مسجل مسبقاً';
  END IF;

  IF EXISTS (SELECT 1 FROM public.profiles pr WHERE lower(pr.employee_code) = lower(v_code)) THEN
    RAISE EXCEPTION 'كود الموظف مستخدم مسبقاً';
  END IF;

  INSERT INTO auth.users (
    instance_id,
    id,
    aud,
    role,
    email,
    encrypted_password,
    email_confirmed_at,
    raw_app_meta_data,
    raw_user_meta_data,
    created_at,
    updated_at,
    confirmation_token,
    email_change,
    email_change_token_new,
    recovery_token
  ) VALUES (
    '00000000-0000-0000-0000-000000000000',
    v_user_id,
    'authenticated',
    'authenticated',
    v_email,
    crypt(p_password, gen_salt('bf')),
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    jsonb_build_object(
      'sub', v_user_id::text,
      'email', v_email,
      'email_verified', true,
      'full_name', v_full_name,
      'employee_code', v_code,
      'role', v_role
    ),
    now(),
    now(),
    '',
    '',
    '',
    ''
  );

  INSERT INTO auth.identities (
    id,
    user_id,
    identity_data,
    provider,
    provider_id,
    last_sign_in_at,
    created_at,
    updated_at
  ) VALUES (
    gen_random_uuid(),
    v_user_id,
    jsonb_build_object(
      'sub', v_user_id::text,
      'email', v_email,
      'email_verified', true,
      'phone_verified', false
    ),
    'email',
    v_user_id::text,
    now(),
    now(),
    now()
  );

  INSERT INTO public.profiles (id, full_name, employee_code, role, is_active)
  VALUES (v_user_id, v_full_name, v_code, v_role, true)
  ON CONFLICT ON CONSTRAINT profiles_pkey DO UPDATE SET
    full_name = EXCLUDED.full_name,
    employee_code = EXCLUDED.employee_code,
    role = EXCLUDED.role,
    is_active = true;

  RETURN QUERY
  SELECT
    p.id,
    p.full_name,
    p.employee_code,
    v_email,
    p.role,
    p.is_active,
    p.created_at
  FROM public.profiles p
  WHERE p.id = v_user_id;
END;
$$;

-- تعديل بيانات وصلاحية وحالة حساب موظف
CREATE OR REPLACE FUNCTION public.admin_update_user(
  p_user_id uuid,
  p_full_name text,
  p_employee_code text,
  p_role text,
  p_is_active boolean
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
BEGIN
  IF NOT public.has_role(ARRAY['admin']) THEN
    RAISE EXCEPTION 'هذه العملية متاحة لمدير النظام فقط' USING ERRCODE = '42501';
  END IF;

  IF p_user_id = auth.uid() AND (p_is_active = false OR p_role <> 'admin') THEN
    RAISE EXCEPTION 'لا يمكنك إيقاف حسابك الشخصي أو سحب صلاحية المدير عن نفسك';
  END IF;

  IF p_role NOT IN ('admin', 'supervisor', 'shipping', 'worker') THEN
    RAISE EXCEPTION 'الدور الوظيفي غير صالح';
  END IF;

  UPDATE public.profiles
  SET
    full_name = trim(p_full_name),
    employee_code = trim(p_employee_code),
    role = trim(p_role),
    is_active = p_is_active
  WHERE id = p_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'الموظف غير موجود';
  END IF;
END;
$$;

-- إعادة تعيين كلمة مرور موظف من داخل الاستديو
CREATE OR REPLACE FUNCTION public.admin_reset_user_password(
  p_user_id uuid,
  p_new_password text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
BEGIN
  IF NOT public.has_role(ARRAY['admin']) THEN
    RAISE EXCEPTION 'هذه العملية متاحة لمدير النظام فقط' USING ERRCODE = '42501';
  END IF;

  IF char_length(p_new_password) < 6 THEN
    RAISE EXCEPTION 'يجب أن تكون كلمة المرور الجديدة 6 أحرف على الأقل';
  END IF;

  UPDATE auth.users
  SET
    encrypted_password = crypt(p_new_password, gen_salt('bf')),
    updated_at = now()
  WHERE id = p_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'الحساب غير موجود';
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_users() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_create_user(text, text, text, text, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_update_user(uuid, text, text, text, boolean) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_reset_user_password(uuid, text) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.admin_list_users() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_create_user(text, text, text, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_update_user(uuid, text, text, text, boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_reset_user_password(uuid, text) TO authenticated;

NOTIFY pgrst, 'reload schema';
