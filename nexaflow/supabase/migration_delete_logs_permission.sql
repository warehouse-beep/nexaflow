-- ============================================================================
-- صلاحية حذف الحركات (warehouse_logs) مرتبطة بصلاحية المستخدم (none / own / all)
-- نفّذ هذا الملف في Supabase SQL Editor
-- ============================================================================

-- 1. إضافة عمود delete_logs_scope في جدول profiles (مغلق افتراضياً لغير المديرين)
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS delete_logs_scope text NOT NULL DEFAULT 'none';

ALTER TABLE public.profiles
  DROP CONSTRAINT IF EXISTS profiles_delete_logs_scope_check;

ALTER TABLE public.profiles
  ADD CONSTRAINT profiles_delete_logs_scope_check
  CHECK (delete_logs_scope IN ('none', 'own', 'all'));

-- منح مديري النظام الحاليين صلاحية حذف جميع الحركات تلقائياً
UPDATE public.profiles
SET delete_logs_scope = 'all'
WHERE role = 'admin';

-- 2. تفعيل صلاحية DELETE على جدول warehouse_logs وربطها بسياسة أمان RLS
GRANT DELETE ON public.warehouse_logs TO authenticated;

ALTER TABLE public.warehouse_logs ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS warehouse_logs_delete_by_permission ON public.warehouse_logs;
CREATE POLICY warehouse_logs_delete_by_permission
  ON public.warehouse_logs
  FOR DELETE
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.profiles pr
      WHERE pr.id = auth.uid()
        AND pr.is_active = true
        AND (
          pr.role = 'admin'
          OR (
            pr.role NOT IN ('wallet_only', 'viewer')
            AND (
              pr.delete_logs_scope = 'all'
              OR (
                pr.delete_logs_scope = 'own'
                AND warehouse_logs.created_by = auth.uid()
              )
            )
          )
        )
    )
  );

-- 3. تحديث دالة admin_list_users لإرجاع delete_logs_scope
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
  can_view_consolidated_report boolean,
  can_view_team_engagement boolean,
  edit_logs_scope text,
  delete_logs_scope text,
  can_view_wallet_reports boolean,
  annual_leave_balance numeric,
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
    COALESCE(p.allowed_report_scopes, '[]'::jsonb),
    COALESCE(p.can_view_consolidated_report, false),
    COALESCE(p.can_view_team_engagement, false),
    COALESCE(p.edit_logs_scope, 'none'),
    CASE WHEN p.role = 'admin' THEN 'all' ELSE COALESCE(p.delete_logs_scope, 'none') END,
    COALESCE(p.can_view_wallet_reports, false),
    COALESCE(p.annual_leave_balance, 21)::numeric,
    p.created_at
  FROM public.profiles p
  INNER JOIN auth.users u ON u.id = p.id
  ORDER BY p.created_at DESC;
END;
$$;

-- 4. تحديث دالة admin_create_user لإضافة p_delete_logs_scope
DROP FUNCTION IF EXISTS public.admin_create_user(text, text, text, text, text, boolean, jsonb, boolean, boolean, text);
DROP FUNCTION IF EXISTS public.admin_create_user(text, text, text, text, text, boolean, jsonb, boolean, boolean, text, boolean, numeric);
DROP FUNCTION IF EXISTS public.admin_create_user(text, text, text, text, text, boolean, jsonb, boolean, boolean, text, boolean, numeric, text);

CREATE OR REPLACE FUNCTION public.admin_create_user(
  p_email text,
  p_password text,
  p_full_name text,
  p_employee_code text,
  p_role text,
  p_can_view_reports boolean DEFAULT false,
  p_allowed_report_scopes jsonb DEFAULT '[]'::jsonb,
  p_can_view_consolidated_report boolean DEFAULT false,
  p_can_view_team_engagement boolean DEFAULT false,
  p_edit_logs_scope text DEFAULT 'none',
  p_can_view_wallet_reports boolean DEFAULT false,
  p_annual_leave_balance numeric DEFAULT 21,
  p_delete_logs_scope text DEFAULT 'none'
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
  can_view_consolidated_report boolean,
  can_view_team_engagement boolean,
  edit_logs_scope text,
  delete_logs_scope text,
  can_view_wallet_reports boolean,
  annual_leave_balance numeric,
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
  v_can_reports boolean := (v_role = 'admin') OR (v_role <> 'wallet_only' AND COALESCE(p_can_view_reports, false));
  v_scopes jsonb := CASE
    WHEN v_role = 'admin' THEN '["*"]'::jsonb
    WHEN v_role = 'wallet_only' THEN '[]'::jsonb
    ELSE COALESCE(p_allowed_report_scopes, '[]'::jsonb)
  END;
  v_can_consolidated boolean := (v_role = 'admin') OR (v_role <> 'wallet_only' AND COALESCE(p_can_view_consolidated_report, false));
  v_can_engagement boolean := (v_role = 'admin') OR (v_role <> 'wallet_only' AND COALESCE(p_can_view_team_engagement, false));
  v_edit_scope text := CASE
    WHEN v_role = 'admin' THEN 'all'
    WHEN v_role IN ('wallet_only', 'viewer') THEN 'none'
    WHEN COALESCE(trim(p_edit_logs_scope), 'none') IN ('none', 'own', 'all') THEN trim(p_edit_logs_scope)
    ELSE 'none'
  END;
  v_delete_scope text := CASE
    WHEN v_role = 'admin' THEN 'all'
    WHEN v_role IN ('wallet_only', 'viewer') THEN 'none'
    WHEN COALESCE(trim(p_delete_logs_scope), 'none') IN ('none', 'own', 'all') THEN trim(p_delete_logs_scope)
    ELSE 'none'
  END;
  v_can_wallet_reports boolean := (v_role = 'admin') OR (v_role <> 'wallet_only' AND COALESCE(p_can_view_wallet_reports, false));
  v_leave_balance numeric(6,2) := CASE
    WHEN v_role = 'viewer' THEN 0
    ELSE GREATEST(0, LEAST(365, COALESCE(p_annual_leave_balance, 21)))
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

  IF v_role NOT IN ('admin', 'supervisor', 'shipping', 'worker', 'wallet_only', 'viewer') THEN
    RAISE EXCEPTION 'الدور الوظيفي غير صالح';
  END IF;

  IF EXISTS (SELECT 1 FROM auth.users u WHERE lower(u.email) = v_email) THEN
    RAISE EXCEPTION 'البريد الإلكتروني مسجل مسبقاً';
  END IF;

  IF EXISTS (SELECT 1 FROM public.profiles pr WHERE lower(pr.employee_code) = lower(v_code)) THEN
    RAISE EXCEPTION 'كود الموظف مستخدم مسبقاً';
  END IF;

  INSERT INTO auth.users (
    instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
    confirmation_token, email_change, email_change_token_new, recovery_token
  ) VALUES (
    '00000000-0000-0000-0000-000000000000',
    v_user_id, 'authenticated', 'authenticated', v_email,
    crypt(p_password, gen_salt('bf')), now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    jsonb_build_object(
      'sub', v_user_id::text, 'email', v_email, 'email_verified', true,
      'full_name', v_full_name, 'employee_code', v_code, 'role', v_role
    ),
    now(), now(), '', '', '', ''
  );

  INSERT INTO auth.identities (
    id, user_id, identity_data, provider, provider_id,
    last_sign_in_at, created_at, updated_at
  ) VALUES (
    gen_random_uuid(), v_user_id,
    jsonb_build_object(
      'sub', v_user_id::text, 'email', v_email,
      'email_verified', true, 'phone_verified', false
    ),
    'email', v_user_id::text, now(), now(), now()
  );

  UPDATE public.profiles AS pr
  SET
    full_name = v_full_name,
    employee_code = v_code,
    role = v_role,
    is_active = true,
    can_view_reports = v_can_reports,
    allowed_report_scopes = v_scopes,
    can_view_consolidated_report = v_can_consolidated,
    can_view_team_engagement = v_can_engagement,
    edit_logs_scope = v_edit_scope,
    delete_logs_scope = v_delete_scope,
    can_view_wallet_reports = v_can_wallet_reports,
    annual_leave_balance = v_leave_balance
  WHERE pr.id = v_user_id;

  IF NOT FOUND THEN
    INSERT INTO public.profiles (
      id, full_name, employee_code, role, is_active,
      can_view_reports, allowed_report_scopes,
      can_view_consolidated_report, can_view_team_engagement,
      edit_logs_scope, delete_logs_scope, can_view_wallet_reports, annual_leave_balance
    ) VALUES (
      v_user_id, v_full_name, v_code, v_role, true,
      v_can_reports, v_scopes,
      v_can_consolidated, v_can_engagement,
      v_edit_scope, v_delete_scope, v_can_wallet_reports, v_leave_balance
    );
  END IF;

  RETURN QUERY
  SELECT
    p.id, p.full_name, p.employee_code, v_email, p.role, p.is_active,
    p.can_view_reports, p.allowed_report_scopes,
    p.can_view_consolidated_report, p.can_view_team_engagement,
    p.edit_logs_scope, p.delete_logs_scope, p.can_view_wallet_reports,
    p.annual_leave_balance::numeric,
    p.created_at
  FROM public.profiles p
  WHERE p.id = v_user_id;
END;
$$;

-- 5. تحديث دالة admin_update_user لإضافة p_delete_logs_scope
DROP FUNCTION IF EXISTS public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb, boolean, boolean, text);
DROP FUNCTION IF EXISTS public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb, boolean, boolean, text, boolean, numeric);
DROP FUNCTION IF EXISTS public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb, boolean, boolean, text, boolean, numeric, text);

CREATE OR REPLACE FUNCTION public.admin_update_user(
  p_user_id uuid,
  p_full_name text,
  p_employee_code text,
  p_role text,
  p_is_active boolean,
  p_can_view_reports boolean DEFAULT false,
  p_allowed_report_scopes jsonb DEFAULT '[]'::jsonb,
  p_can_view_consolidated_report boolean DEFAULT false,
  p_can_view_team_engagement boolean DEFAULT false,
  p_edit_logs_scope text DEFAULT 'none',
  p_can_view_wallet_reports boolean DEFAULT false,
  p_annual_leave_balance numeric DEFAULT 21,
  p_delete_logs_scope text DEFAULT 'none'
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
#variable_conflict use_column
DECLARE
  v_role text := trim(p_role);
  v_can_reports boolean := (v_role = 'admin') OR (v_role <> 'wallet_only' AND COALESCE(p_can_view_reports, false));
  v_scopes jsonb := CASE
    WHEN v_role = 'admin' THEN '["*"]'::jsonb
    WHEN v_role = 'wallet_only' THEN '[]'::jsonb
    ELSE COALESCE(p_allowed_report_scopes, '[]'::jsonb)
  END;
  v_can_consolidated boolean := (v_role = 'admin') OR (v_role <> 'wallet_only' AND COALESCE(p_can_view_consolidated_report, false));
  v_can_engagement boolean := (v_role = 'admin') OR (v_role <> 'wallet_only' AND COALESCE(p_can_view_team_engagement, false));
  v_edit_scope text := CASE
    WHEN v_role = 'admin' THEN 'all'
    WHEN v_role IN ('wallet_only', 'viewer') THEN 'none'
    WHEN COALESCE(trim(p_edit_logs_scope), 'none') IN ('none', 'own', 'all') THEN trim(p_edit_logs_scope)
    ELSE 'none'
  END;
  v_delete_scope text := CASE
    WHEN v_role = 'admin' THEN 'all'
    WHEN v_role IN ('wallet_only', 'viewer') THEN 'none'
    WHEN COALESCE(trim(p_delete_logs_scope), 'none') IN ('none', 'own', 'all') THEN trim(p_delete_logs_scope)
    ELSE 'none'
  END;
  v_can_wallet_reports boolean := (v_role = 'admin') OR (v_role <> 'wallet_only' AND COALESCE(p_can_view_wallet_reports, false));
  v_leave_balance numeric(6,2) := CASE
    WHEN v_role = 'viewer' THEN 0
    ELSE GREATEST(0, LEAST(365, COALESCE(p_annual_leave_balance, 21)))
  END;
BEGIN
  IF NOT public.has_role(ARRAY['admin']) THEN
    RAISE EXCEPTION 'هذه العملية متاحة لمدير النظام فقط' USING ERRCODE = '42501';
  END IF;

  IF p_user_id = auth.uid() AND (p_is_active = false OR v_role <> 'admin') THEN
    RAISE EXCEPTION 'لا يمكنك إيقاف حسابك الشخصي أو سحب صلاحية المدير عن نفسك';
  END IF;

  IF v_role NOT IN ('admin', 'supervisor', 'shipping', 'worker', 'wallet_only', 'viewer') THEN
    RAISE EXCEPTION 'الدور الوظيفي غير صالح';
  END IF;

  UPDATE public.profiles AS pr
  SET
    full_name = trim(p_full_name),
    employee_code = trim(p_employee_code),
    role = v_role,
    is_active = p_is_active,
    can_view_reports = v_can_reports,
    allowed_report_scopes = v_scopes,
    can_view_consolidated_report = v_can_consolidated,
    can_view_team_engagement = v_can_engagement,
    edit_logs_scope = v_edit_scope,
    delete_logs_scope = v_delete_scope,
    can_view_wallet_reports = v_can_wallet_reports,
    annual_leave_balance = v_leave_balance
  WHERE pr.id = p_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'الموظف غير موجود';
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_users() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_create_user(text, text, text, text, text, boolean, jsonb, boolean, boolean, text, boolean, numeric, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb, boolean, boolean, text, boolean, numeric, text) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.admin_list_users() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_create_user(text, text, text, text, text, boolean, jsonb, boolean, boolean, text, boolean, numeric, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb, boolean, boolean, text, boolean, numeric, text) TO authenticated;

NOTIFY pgrst, 'reload schema';
