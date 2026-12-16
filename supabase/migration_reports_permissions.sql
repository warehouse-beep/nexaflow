-- ============================================================================
-- ترقية قاعدة البيانات لإضافة صلاحيات الأرصدة والتقارير (Firebase Excel Reports)
-- نفّذ هذا السكريبت في Supabase SQL Editor
-- ============================================================================

-- 1. إضافة أعمدة صلاحيات الأرصدة والتقارير في جدول الموظفين (profiles)
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS can_view_reports boolean NOT NULL DEFAULT false;

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS allowed_report_scopes jsonb NOT NULL DEFAULT '[]'::jsonb;

-- منح مدير النظام (admin) صلاحية كاملة تلقائياً
UPDATE public.profiles
SET
  can_view_reports = true,
  allowed_report_scopes = '["*"]'::jsonb
WHERE role = 'admin';

-- 2. تحديث دوال استديو الإدارة لقراءة وتحديث صلاحيات الأرصدة والتقارير
DROP FUNCTION IF EXISTS public.admin_list_users();
CREATE OR REPLACE FUNCTION public.admin_list_users()
RETURNS TABLE (
  id uuid,
  full_name text,
  employee_code text,
  email text,
  role text,
  is_active boolean,
  can_view_reports boolean,
  allowed_report_scopes jsonb,
  created_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
#variable_conflict use_column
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
    p.can_view_reports,
    p.allowed_report_scopes,
    p.created_at
  FROM public.profiles p
  INNER JOIN auth.users u ON u.id = p.id
  ORDER BY p.created_at DESC;
END;
$$;

DROP FUNCTION IF EXISTS public.admin_create_user(text, text, text, text, text);
DROP FUNCTION IF EXISTS public.admin_create_user(text, text, text, text, text, boolean, jsonb);
CREATE OR REPLACE FUNCTION public.admin_create_user(
  p_email text,
  p_password text,
  p_full_name text,
  p_employee_code text,
  p_role text,
  p_can_view_reports boolean DEFAULT false,
  p_allowed_report_scopes jsonb DEFAULT '[]'::jsonb
)
RETURNS TABLE (
  id uuid,
  full_name text,
  employee_code text,
  email text,
  role text,
  is_active boolean,
  can_view_reports boolean,
  allowed_report_scopes jsonb,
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
  v_can_reports boolean := (v_role = 'admin') OR COALESCE(p_can_view_reports, false);
  v_scopes jsonb := CASE
    WHEN v_role = 'admin' THEN '["*"]'::jsonb
    ELSE COALESCE(p_allowed_report_scopes, '[]'::jsonb)
  END;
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

  UPDATE public.profiles AS pr
  SET
    full_name = v_full_name,
    employee_code = v_code,
    role = v_role,
    is_active = true,
    can_view_reports = v_can_reports,
    allowed_report_scopes = v_scopes
  WHERE pr.id = v_user_id;

  IF NOT FOUND THEN
    INSERT INTO public.profiles (
      id,
      full_name,
      employee_code,
      role,
      is_active,
      can_view_reports,
      allowed_report_scopes
    )
    VALUES (
      v_user_id,
      v_full_name,
      v_code,
      v_role,
      true,
      v_can_reports,
      v_scopes
    );
  END IF;

  RETURN QUERY
  SELECT
    p.id,
    p.full_name,
    p.employee_code,
    v_email,
    p.role,
    p.is_active,
    p.can_view_reports,
    p.allowed_report_scopes,
    p.created_at
  FROM public.profiles p
  WHERE p.id = v_user_id;
END;
$$;

DROP FUNCTION IF EXISTS public.admin_update_user(uuid, text, text, text, boolean);
DROP FUNCTION IF EXISTS public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb);
CREATE OR REPLACE FUNCTION public.admin_update_user(
  p_user_id uuid,
  p_full_name text,
  p_employee_code text,
  p_role text,
  p_is_active boolean,
  p_can_view_reports boolean DEFAULT false,
  p_allowed_report_scopes jsonb DEFAULT '[]'::jsonb
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_can_reports boolean := (trim(p_role) = 'admin') OR COALESCE(p_can_view_reports, false);
  v_scopes jsonb := CASE
    WHEN trim(p_role) = 'admin' THEN '["*"]'::jsonb
    ELSE COALESCE(p_allowed_report_scopes, '[]'::jsonb)
  END;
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

  UPDATE public.profiles AS pr
  SET
    full_name = trim(p_full_name),
    employee_code = trim(p_employee_code),
    role = trim(p_role),
    is_active = p_is_active,
    can_view_reports = v_can_reports,
    allowed_report_scopes = v_scopes
  WHERE pr.id = p_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'الموظف غير موجود';
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_users() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_create_user(text, text, text, text, text, boolean, jsonb) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.admin_list_users() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_create_user(text, text, text, text, text, boolean, jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb) TO authenticated;

NOTIFY pgrst, 'reload schema';
