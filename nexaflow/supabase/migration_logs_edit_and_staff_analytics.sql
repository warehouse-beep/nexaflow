-- ============================================================================
-- ترقية قاعدة البيانات:
-- 1. تعديل الحركات المسجلة بصلاحيات دقيقة (غير مسموح / إدخالاته فقط / إدخالاته وإدخالات الغير)
-- 2. شاشة موظف مخازن (تحليلات الموظف الشخصية وتقدمه اليومي)
-- نفّذ هذا السكريبت في Supabase SQL Editor
-- ============================================================================

-- 1. إضافة عمود صلاحية تعديل الحركات في جدول الموظفين (profiles)
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS edit_logs_scope text NOT NULL DEFAULT 'none'
  CHECK (edit_logs_scope IN ('none', 'own', 'all'));

UPDATE public.profiles
SET edit_logs_scope = 'all'
WHERE role = 'admin';

-- 2. إضافة أعمدة التتبع عند تعديل الحركات في جدول warehouse_logs
ALTER TABLE public.warehouse_logs
  ADD COLUMN IF NOT EXISTS updated_at timestamptz;

ALTER TABLE public.warehouse_logs
  ADD COLUMN IF NOT EXISTS updated_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL;

CREATE OR REPLACE FUNCTION public.handle_warehouse_log_update()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  NEW.created_by := OLD.created_by;
  NEW.created_at := COALESCE(NEW.created_at, OLD.created_at);
  NEW.updated_at := now();
  IF auth.uid() IS NOT NULL THEN
    NEW.updated_by := auth.uid();
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_warehouse_logs_audit ON public.warehouse_logs;
CREATE TRIGGER trg_warehouse_logs_audit
  BEFORE UPDATE ON public.warehouse_logs
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_warehouse_log_update();

-- سياسة RLS لتعديل الحركات حسب الصلاحية الممنوحة للموظف
DROP POLICY IF EXISTS "warehouse_logs_update_by_permission" ON public.warehouse_logs;
CREATE POLICY "warehouse_logs_update_by_permission"
  ON public.warehouse_logs
  FOR UPDATE
  TO authenticated
  USING (
    public.is_active_user()
    AND (
      public.has_role(ARRAY['admin'])
      OR EXISTS (
        SELECT 1
        FROM public.profiles pr
        WHERE pr.id = auth.uid()
          AND pr.is_active = true
          AND (
            pr.edit_logs_scope = 'all'
            OR (pr.edit_logs_scope = 'own' AND warehouse_logs.created_by = auth.uid())
          )
      )
    )
  )
  WITH CHECK (
    public.is_active_user()
    AND (
      public.has_role(ARRAY['admin'])
      OR EXISTS (
        SELECT 1
        FROM public.profiles pr
        WHERE pr.id = auth.uid()
          AND pr.is_active = true
          AND (
            pr.edit_logs_scope = 'all'
            OR (pr.edit_logs_scope = 'own' AND warehouse_logs.created_by = auth.uid())
          )
      )
    )
  );

GRANT UPDATE ON public.warehouse_logs TO authenticated;

-- 3. دالة تحليلات «موظف مخازن» الشخصية لكل مستخدم (يرى تقدمه وإنجازاته فقط)
DROP FUNCTION IF EXISTS public.get_my_warehouse_analytics(timestamptz, timestamptz);
CREATE OR REPLACE FUNCTION public.get_my_warehouse_analytics(
  p_start timestamptz,
  p_end timestamptz
)
RETURNS TABLE (
  logs_count bigint,
  total_quantity numeric(14,2),
  production_logs bigint,
  shipping_logs bigint,
  other_logs bigint,
  with_image_count bigint,
  work_orders_count bigint,
  active_days bigint,
  total_visits bigint,
  screen_views bigint,
  today_logs bigint,
  yesterday_logs bigint,
  last_log_at timestamptz,
  last_visit_at timestamptz,
  daily_series jsonb,
  top_items jsonb
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
#variable_conflict use_column
DECLARE
  v_uid uuid := auth.uid();
  v_today date := (now() AT TIME ZONE 'Africa/Cairo')::date;
BEGIN
  IF v_uid IS NULL OR NOT public.is_active_user() THEN
    RAISE EXCEPTION 'يجب تسجيل الدخول بحساب نشط' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  WITH period_logs AS (
    SELECT l.*
    FROM public.warehouse_logs l
    WHERE l.created_by = v_uid
      AND l.created_at >= p_start
      AND l.created_at <= p_end
  ),
  log_agg AS (
    SELECT
      COUNT(*) AS logs_cnt,
      COALESCE(SUM(pl.quantity), 0)::numeric(14,2) AS qty_sum,
      COUNT(*) FILTER (WHERE pl.main_category IN ('بستانا', 'الإنتاج')) AS prod_cnt,
      COUNT(*) FILTER (WHERE pl.main_category = 'الشحن') AS ship_cnt,
      COUNT(*) FILTER (WHERE pl.main_category = 'الغير') AS other_cnt,
      COUNT(*) FILTER (WHERE pl.image_url IS NOT NULL AND pl.image_url <> '') AS img_cnt,
      COUNT(DISTINCT pl.work_order_id) FILTER (WHERE pl.work_order_id IS NOT NULL) AS wo_cnt,
      COUNT(DISTINCT (pl.created_at AT TIME ZONE 'Africa/Cairo')::date) AS days_cnt,
      MAX(pl.created_at) AS max_log_at
    FROM period_logs pl
  ),
  today_agg AS (
    SELECT
      COUNT(*) FILTER (WHERE (l.created_at AT TIME ZONE 'Africa/Cairo')::date = v_today) AS t_cnt,
      COUNT(*) FILTER (WHERE (l.created_at AT TIME ZONE 'Africa/Cairo')::date = v_today - 1) AS y_cnt
    FROM public.warehouse_logs l
    WHERE l.created_by = v_uid
      AND l.created_at >= now() - interval '3 days'
  ),
  visit_agg AS (
    SELECT
      COUNT(*) FILTER (WHERE e.event_type IN ('login', 'app_open')) AS visits_cnt,
      COUNT(*) FILTER (WHERE e.event_type = 'screen_view') AS screens_cnt,
      MAX(e.created_at) AS max_visit_at
    FROM public.user_activity_events e
    WHERE e.user_id = v_uid
      AND e.created_at >= p_start
      AND e.created_at <= p_end
  ),
  daily_agg AS (
    SELECT COALESCE(
      jsonb_agg(
        jsonb_build_object(
          'day', to_char(d.day_key, 'YYYY-MM-DD'),
          'logs_count', d.cnt,
          'total_quantity', d.qty
        )
        ORDER BY d.day_key DESC
      ),
      '[]'::jsonb
    ) AS series_json
    FROM (
      SELECT
        (pl.created_at AT TIME ZONE 'Africa/Cairo')::date AS day_key,
        COUNT(*) AS cnt,
        COALESCE(SUM(pl.quantity), 0)::numeric(14,2) AS qty
      FROM period_logs pl
      GROUP BY (pl.created_at AT TIME ZONE 'Africa/Cairo')::date
    ) d
  ),
  items_agg AS (
    SELECT COALESCE(
      jsonb_agg(
        jsonb_build_object(
          'item_name', t.item_name,
          'unit', t.unit,
          'logs_count', t.cnt,
          'total_quantity', t.qty
        )
        ORDER BY t.cnt DESC, t.qty DESC
      ),
      '[]'::jsonb
    ) AS items_json
    FROM (
      SELECT
        i.name AS item_name,
        pl.unit,
        COUNT(*) AS cnt,
        COALESCE(SUM(pl.quantity), 0)::numeric(14,2) AS qty
      FROM period_logs pl
      INNER JOIN public.items i ON i.id = pl.item_id
      GROUP BY i.name, pl.unit
      ORDER BY COUNT(*) DESC, SUM(pl.quantity) DESC
      LIMIT 10
    ) t
  )
  SELECT
    la.logs_cnt,
    la.qty_sum,
    la.prod_cnt,
    la.ship_cnt,
    la.other_cnt,
    la.img_cnt,
    la.wo_cnt,
    la.days_cnt,
    va.visits_cnt,
    va.screens_cnt,
    ta.t_cnt,
    ta.y_cnt,
    la.max_log_at,
    va.max_visit_at,
    da.series_json,
    ia.items_json
  FROM log_agg la
  CROSS JOIN today_agg ta
  CROSS JOIN visit_agg va
  CROSS JOIN daily_agg da
  CROSS JOIN items_agg ia;
END;
$$;

REVOKE ALL ON FUNCTION public.get_my_warehouse_analytics(timestamptz, timestamptz) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_my_warehouse_analytics(timestamptz, timestamptz) TO authenticated;

-- 4. تحديث دوال إدارة المستخدمين لتشمل صلاحية تعديل الحركات (edit_logs_scope)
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
    p.can_view_consolidated_report,
    p.can_view_team_engagement,
    p.edit_logs_scope,
    p.created_at
  FROM public.profiles p
  INNER JOIN auth.users u ON u.id = p.id
  ORDER BY p.created_at DESC;
END;
$$;

DROP FUNCTION IF EXISTS public.admin_create_user(text, text, text, text, text, boolean, jsonb, boolean, boolean);
DROP FUNCTION IF EXISTS public.admin_create_user(text, text, text, text, text, boolean, jsonb, boolean, boolean, text);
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
  p_edit_logs_scope text DEFAULT 'none'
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
  v_can_consolidated boolean := (v_role = 'admin') OR COALESCE(p_can_view_consolidated_report, false);
  v_can_engagement boolean := (v_role = 'admin') OR COALESCE(p_can_view_team_engagement, false);
  v_edit_scope text := CASE
    WHEN v_role = 'admin' THEN 'all'
    WHEN COALESCE(trim(p_edit_logs_scope), 'none') IN ('none', 'own', 'all') THEN trim(p_edit_logs_scope)
    ELSE 'none'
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
    allowed_report_scopes = v_scopes,
    can_view_consolidated_report = v_can_consolidated,
    can_view_team_engagement = v_can_engagement,
    edit_logs_scope = v_edit_scope
  WHERE pr.id = v_user_id;

  IF NOT FOUND THEN
    INSERT INTO public.profiles (
      id,
      full_name,
      employee_code,
      role,
      is_active,
      can_view_reports,
      allowed_report_scopes,
      can_view_consolidated_report,
      can_view_team_engagement,
      edit_logs_scope
    )
    VALUES (
      v_user_id,
      v_full_name,
      v_code,
      v_role,
      true,
      v_can_reports,
      v_scopes,
      v_can_consolidated,
      v_can_engagement,
      v_edit_scope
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
    p.can_view_consolidated_report,
    p.can_view_team_engagement,
    p.edit_logs_scope,
    p.created_at
  FROM public.profiles p
  WHERE p.id = v_user_id;
END;
$$;

DROP FUNCTION IF EXISTS public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb, boolean, boolean);
DROP FUNCTION IF EXISTS public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb, boolean, boolean, text);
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
  p_edit_logs_scope text DEFAULT 'none'
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
#variable_conflict use_column
DECLARE
  v_can_reports boolean := (trim(p_role) = 'admin') OR COALESCE(p_can_view_reports, false);
  v_scopes jsonb := CASE
    WHEN trim(p_role) = 'admin' THEN '["*"]'::jsonb
    ELSE COALESCE(p_allowed_report_scopes, '[]'::jsonb)
  END;
  v_can_consolidated boolean := (trim(p_role) = 'admin') OR COALESCE(p_can_view_consolidated_report, false);
  v_can_engagement boolean := (trim(p_role) = 'admin') OR COALESCE(p_can_view_team_engagement, false);
  v_edit_scope text := CASE
    WHEN trim(p_role) = 'admin' THEN 'all'
    WHEN COALESCE(trim(p_edit_logs_scope), 'none') IN ('none', 'own', 'all') THEN trim(p_edit_logs_scope)
    ELSE 'none'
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
    allowed_report_scopes = v_scopes,
    can_view_consolidated_report = v_can_consolidated,
    can_view_team_engagement = v_can_engagement,
    edit_logs_scope = v_edit_scope
  WHERE pr.id = p_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'الموظف غير موجود';
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_users() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_create_user(text, text, text, text, text, boolean, jsonb, boolean, boolean, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb, boolean, boolean, text) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.admin_list_users() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_create_user(text, text, text, text, text, boolean, jsonb, boolean, boolean, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb, boolean, boolean, text) TO authenticated;

NOTIFY pgrst, 'reload schema';
