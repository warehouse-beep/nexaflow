-- ============================================================================
-- ترقية قاعدة البيانات:
-- 1. صلاحيات التقرير اليومي المجمع وشاشة تفاعل الفريق
-- 2. تتبع تفاعل المستخدمين والزيارات
-- 3. جدولة تقرير الواتساب المجمع وإعدادات الربط التلقائي
-- نفّذ هذا السكريبت في Supabase SQL Editor
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- 0. إضافة أعمدة الصلاحيات الجديدة في جدول الموظفين (profiles)
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS can_view_reports boolean NOT NULL DEFAULT false;

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS allowed_report_scopes jsonb NOT NULL DEFAULT '[]'::jsonb;

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS can_view_consolidated_report boolean NOT NULL DEFAULT false;

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS can_view_team_engagement boolean NOT NULL DEFAULT false;

-- منح مدير النظام (admin) والمشرف (supervisor) الصلاحيات الافتراضية المناسبة
UPDATE public.profiles
SET
  can_view_reports = true,
  allowed_report_scopes = '["*"]'::jsonb,
  can_view_consolidated_report = true,
  can_view_team_engagement = true
WHERE role = 'admin';

UPDATE public.profiles
SET
  can_view_consolidated_report = true,
  can_view_team_engagement = true
WHERE role = 'supervisor';

-- 1. جدول أحداث التفاعل والزيارات (user_activity_events)
CREATE TABLE IF NOT EXISTS public.user_activity_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  event_type text NOT NULL CHECK (event_type IN ('login', 'app_open', 'screen_view')),
  screen_name text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_user_activity_user_date
  ON public.user_activity_events (user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_user_activity_created_at
  ON public.user_activity_events (created_at DESC);

ALTER TABLE public.user_activity_events ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "user_activity_insert_own" ON public.user_activity_events;
CREATE POLICY "user_activity_insert_own"
  ON public.user_activity_events
  FOR INSERT
  TO authenticated
  WITH CHECK (
    public.is_active_user()
    AND user_id = auth.uid()
  );

DROP POLICY IF EXISTS "user_activity_select_admin_or_own" ON public.user_activity_events;
CREATE POLICY "user_activity_select_admin_or_own"
  ON public.user_activity_events
  FOR SELECT
  TO authenticated
  USING (
    user_id = auth.uid()
    OR public.has_role(ARRAY['admin'])
    OR EXISTS (
      SELECT 1
      FROM public.profiles pr
      WHERE pr.id = auth.uid()
        AND pr.is_active = true
        AND pr.can_view_team_engagement = true
    )
  );

GRANT SELECT, INSERT ON public.user_activity_events TO authenticated;

-- 2. دالة تقرير تفاعل المستخدمين (أكثر تسجيلاً + أكثر زيارةً + توزيع الأقسام + فلترة المستخدمين)
DROP FUNCTION IF EXISTS public.get_user_engagement_report(timestamptz, timestamptz, text, uuid[]);
CREATE OR REPLACE FUNCTION public.get_user_engagement_report(
  p_start timestamptz,
  p_end timestamptz,
  p_role text DEFAULT NULL,
  p_user_ids uuid[] DEFAULT NULL
)
RETURNS TABLE (
  user_id uuid,
  full_name text,
  employee_code text,
  role text,
  is_active boolean,
  total_visits bigint,
  screen_views bigint,
  logs_count bigint,
  total_quantity numeric(14,2),
  production_logs bigint,
  shipping_logs bigint,
  other_logs bigint,
  with_image_count bigint,
  work_orders_count bigint,
  active_days bigint,
  last_visit_at timestamptz,
  last_log_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
#variable_conflict use_column
BEGIN
  IF NOT (
    public.has_role(ARRAY['admin'])
    OR EXISTS (
      SELECT 1
      FROM public.profiles pr
      WHERE pr.id = auth.uid()
        AND pr.is_active = true
        AND pr.can_view_team_engagement = true
    )
  ) THEN
    RAISE EXCEPTION 'ليس لديك صلاحية عرض تقرير تفاعل المستخدمين' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  WITH visit_stats AS (
    SELECT
      e.user_id AS uid,
      COUNT(*) FILTER (WHERE e.event_type IN ('login', 'app_open')) AS visits_cnt,
      COUNT(*) FILTER (WHERE e.event_type = 'screen_view') AS screens_cnt,
      MAX(e.created_at) AS max_visit_at
    FROM public.user_activity_events e
    WHERE e.created_at >= p_start
      AND e.created_at <= p_end
    GROUP BY e.user_id
  ),
  log_stats AS (
    SELECT
      l.created_by AS uid,
      COUNT(*) AS logs_cnt,
      COALESCE(SUM(l.quantity), 0)::numeric(14,2) AS qty_sum,
      COUNT(*) FILTER (WHERE l.main_category IN ('بستانا', 'الإنتاج')) AS prod_cnt,
      COUNT(*) FILTER (WHERE l.main_category = 'الشحن') AS ship_cnt,
      COUNT(*) FILTER (WHERE l.main_category = 'الغير') AS other_cnt,
      COUNT(*) FILTER (WHERE l.image_url IS NOT NULL AND l.image_url <> '') AS img_cnt,
      MAX(l.created_at) AS max_log_at
    FROM public.warehouse_logs l
    WHERE l.created_at >= p_start
      AND l.created_at <= p_end
    GROUP BY l.created_by
  ),
  wo_stats AS (
    SELECT
      w.created_by AS uid,
      COUNT(*) AS wo_cnt
    FROM public.work_orders w
    WHERE w.created_at >= p_start
      AND w.created_at <= p_end
    GROUP BY w.created_by
  ),
  day_stats AS (
    SELECT
      d.uid,
      COUNT(DISTINCT d.day_key) AS active_days_cnt
    FROM (
      SELECT e.user_id AS uid, date_trunc('day', e.created_at AT TIME ZONE 'Africa/Cairo') AS day_key
      FROM public.user_activity_events e
      WHERE e.created_at >= p_start AND e.created_at <= p_end
      UNION
      SELECT l.created_by AS uid, date_trunc('day', l.created_at AT TIME ZONE 'Africa/Cairo') AS day_key
      FROM public.warehouse_logs l
      WHERE l.created_at >= p_start AND l.created_at <= p_end
    ) d
    GROUP BY d.uid
  )
  SELECT
    p.id AS user_id,
    p.full_name,
    p.employee_code,
    p.role,
    p.is_active,
    COALESCE(vs.visits_cnt, 0) AS total_visits,
    COALESCE(vs.screens_cnt, 0) AS screen_views,
    COALESCE(ls.logs_cnt, 0) AS logs_count,
    COALESCE(ls.qty_sum, 0)::numeric(14,2) AS total_quantity,
    COALESCE(ls.prod_cnt, 0) AS production_logs,
    COALESCE(ls.ship_cnt, 0) AS shipping_logs,
    COALESCE(ls.other_cnt, 0) AS other_logs,
    COALESCE(ls.img_cnt, 0) AS with_image_count,
    COALESCE(ws.wo_cnt, 0) AS work_orders_count,
    COALESCE(ds.active_days_cnt, 0) AS active_days,
    vs.max_visit_at AS last_visit_at,
    ls.max_log_at AS last_log_at
  FROM public.profiles p
  LEFT JOIN visit_stats vs ON vs.uid = p.id
  LEFT JOIN log_stats ls ON ls.uid = p.id
  LEFT JOIN wo_stats ws ON ws.uid = p.id
  LEFT JOIN day_stats ds ON ds.uid = p.id
  WHERE (p_role IS NULL OR p.role = p_role)
    AND (p_user_ids IS NULL OR p.id = ANY(p_user_ids))
  ORDER BY
    COALESCE(ls.logs_cnt, 0) DESC,
    COALESCE(vs.visits_cnt, 0) DESC,
    p.full_name ASC;
END;
$$;

REVOKE ALL ON FUNCTION public.get_user_engagement_report(timestamptz, timestamptz, text, uuid[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_user_engagement_report(timestamptz, timestamptz, text, uuid[]) TO authenticated;

-- 3. تحديث دوال إدارة المستخدمين لتشمل الصلاحيات الجديدة (التقرير المجمع + تفاعل الفريق)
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
    p.created_at
  FROM public.profiles p
  INNER JOIN auth.users u ON u.id = p.id
  ORDER BY p.created_at DESC;
END;
$$;

DROP FUNCTION IF EXISTS public.admin_create_user(text, text, text, text, text);
DROP FUNCTION IF EXISTS public.admin_create_user(text, text, text, text, text, boolean, jsonb);
DROP FUNCTION IF EXISTS public.admin_create_user(text, text, text, text, text, boolean, jsonb, boolean, boolean);
CREATE OR REPLACE FUNCTION public.admin_create_user(
  p_email text,
  p_password text,
  p_full_name text,
  p_employee_code text,
  p_role text,
  p_can_view_reports boolean DEFAULT false,
  p_allowed_report_scopes jsonb DEFAULT '[]'::jsonb,
  p_can_view_consolidated_report boolean DEFAULT false,
  p_can_view_team_engagement boolean DEFAULT false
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
    can_view_team_engagement = v_can_engagement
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
      can_view_team_engagement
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
      v_can_engagement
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
    p.created_at
  FROM public.profiles p
  WHERE p.id = v_user_id;
END;
$$;

DROP FUNCTION IF EXISTS public.admin_update_user(uuid, text, text, text, boolean);
DROP FUNCTION IF EXISTS public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb);
DROP FUNCTION IF EXISTS public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb, boolean, boolean);
CREATE OR REPLACE FUNCTION public.admin_update_user(
  p_user_id uuid,
  p_full_name text,
  p_employee_code text,
  p_role text,
  p_is_active boolean,
  p_can_view_reports boolean DEFAULT false,
  p_allowed_report_scopes jsonb DEFAULT '[]'::jsonb,
  p_can_view_consolidated_report boolean DEFAULT false,
  p_can_view_team_engagement boolean DEFAULT false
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
    can_view_team_engagement = v_can_engagement
  WHERE pr.id = p_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'الموظف غير موجود';
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_users() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_create_user(text, text, text, text, text, boolean, jsonb, boolean, boolean) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb, boolean, boolean) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.admin_list_users() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_create_user(text, text, text, text, text, boolean, jsonb, boolean, boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb, boolean, boolean) TO authenticated;

-- 4. جدول إعدادات تقرير الواتساب المجمع والمجدول (خاص بالأدمن فقط لحماية مفاتيح البوابة)
CREATE TABLE IF NOT EXISTS public.whatsapp_report_settings (
  id text PRIMARY KEY DEFAULT 'default',
  enabled boolean NOT NULL DEFAULT false,
  send_time text NOT NULL DEFAULT '17:00',
  timezone text NOT NULL DEFAULT 'Africa/Cairo',
  group_name text NOT NULL DEFAULT 'جروب متابعة المخازن',
  group_jid text NOT NULL DEFAULT '',
  gateway_url text NOT NULL DEFAULT '',
  gateway_token text NOT NULL DEFAULT '',
  include_work_orders boolean NOT NULL DEFAULT true,
  include_engagement_summary boolean NOT NULL DEFAULT true,
  last_sent_at timestamptz,
  last_status text,
  updated_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  updated_at timestamptz NOT NULL DEFAULT now()
);

DROP TRIGGER IF EXISTS trg_whatsapp_report_settings_updated_at ON public.whatsapp_report_settings;
CREATE TRIGGER trg_whatsapp_report_settings_updated_at
  BEFORE UPDATE ON public.whatsapp_report_settings
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

INSERT INTO public.whatsapp_report_settings (id)
VALUES ('default')
ON CONFLICT (id) DO NOTHING;

ALTER TABLE public.whatsapp_report_settings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "whatsapp_settings_admin_only" ON public.whatsapp_report_settings;
CREATE POLICY "whatsapp_settings_admin_only"
  ON public.whatsapp_report_settings
  FOR ALL
  TO authenticated
  USING (public.has_role(ARRAY['admin']))
  WITH CHECK (public.has_role(ARRAY['admin']));

GRANT SELECT, INSERT, UPDATE ON public.whatsapp_report_settings TO authenticated;

NOTIFY pgrst, 'reload schema';
