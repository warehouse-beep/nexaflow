-- ============================================================================
-- تقارير المحفظة المجمعة + رصيد الإجازات + اعتماد البنود + روابط المشاركة المؤقتة
-- + دور «فرد مخزن (محفظة فقط)» (wallet_only)
-- آمن لإعادة التشغيل ولا يحذف أي بيانات موجودة
-- نفّذ هذا الملف مرة واحدة في Supabase SQL Editor (بعد migration_delight_wallet_and_notifications.sql)
-- ============================================================================

-- 1. أعمدة الصلاحية ورصيد الإجازات السنوي على profiles
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS can_view_wallet_reports boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS annual_leave_balance numeric(6,2) NOT NULL DEFAULT 21;

-- منح الصلاحية تلقائياً لحسابات الأدمن الحالية
UPDATE public.profiles
SET can_view_wallet_reports = true
WHERE role = 'admin';

-- تحديث قيد الدور الوظيفي لإضافة دور 'wallet_only' (فرد مخزن - محفظة فقط)
DO $$
DECLARE
  v_con record;
BEGIN
  FOR v_con IN
    SELECT c.conname
    FROM pg_constraint c
    JOIN pg_class t ON t.oid = c.conrelid
    JOIN pg_namespace n ON n.oid = t.relnamespace
    WHERE n.nspname = 'public'
      AND t.relname = 'profiles'
      AND c.contype = 'c'
      AND pg_get_constraintdef(c.oid) ILIKE '%role%'
  LOOP
    EXECUTE format('ALTER TABLE public.profiles DROP CONSTRAINT IF EXISTS %I', v_con.conname);
  END LOOP;

  ALTER TABLE public.profiles
    ADD CONSTRAINT profiles_role_check
    CHECK (role IN ('admin', 'supervisor', 'shipping', 'worker', 'wallet_only'));
END $$;

-- 2. دالة مساعدة للتحقق من صلاحية إدارة تقارير المحفظة وأرصدة الإجازات
CREATE OR REPLACE FUNCTION public.can_manage_wallet_reports()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.profiles p
    WHERE p.id = auth.uid()
      AND p.is_active = true
      AND (p.role = 'admin' OR p.can_view_wallet_reports = true)
  );
$$;

REVOKE ALL ON FUNCTION public.can_manage_wallet_reports() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.can_manage_wallet_reports() TO authenticated;

-- 3. إضافة حالة الاعتماد على بنود المحفظة (تُحسب وتُخصم مباشرة ما لم تُرفض)
ALTER TABLE public.employee_wallet_entries
  ADD COLUMN IF NOT EXISTS approval_status text NOT NULL DEFAULT 'pending',
  ADD COLUMN IF NOT EXISTS reviewed_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS reviewed_at timestamptz,
  ADD COLUMN IF NOT EXISTS review_note text;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'employee_wallet_entries_approval_status_check'
      AND conrelid = 'public.employee_wallet_entries'::regclass
  ) THEN
    ALTER TABLE public.employee_wallet_entries
      ADD CONSTRAINT employee_wallet_entries_approval_status_check
      CHECK (approval_status IN ('pending', 'approved', 'rejected'));
  END IF;
END $$;

-- منع الموظف من تعديل حالة الاعتماد بنفسه أو تعديل بند معتمد/مرفوض عبر تحديث مباشر
CREATE OR REPLACE FUNCTION public.protect_wallet_approval_fields()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  -- السماح بتعديلات الدوال الإدارية أو service_role
  IF current_setting('app.wallet_admin_action', true) = 'true' THEN
    RETURN NEW;
  END IF;

  -- عند تحديث الموظف المباشر لبند يملكه: حافظ على حقول المراجعة دون تغيير
  IF NEW.approval_status IS DISTINCT FROM OLD.approval_status
     OR NEW.reviewed_by IS DISTINCT FROM OLD.reviewed_by
     OR NEW.reviewed_at IS DISTINCT FROM OLD.reviewed_at
     OR NEW.review_note IS DISTINCT FROM OLD.review_note THEN
    NEW.approval_status := OLD.approval_status;
    NEW.reviewed_by := OLD.reviewed_by;
    NEW.reviewed_at := OLD.reviewed_at;
    NEW.review_note := OLD.review_note;
  END IF;

  -- إذا غيّر الموظف قيمة البند أو نوعه أو تاريخه بعد الاعتماد، يعود إلى قيد المراجعة
  IF OLD.approval_status IN ('approved', 'rejected') AND (
       NEW.entry_type IS DISTINCT FROM OLD.entry_type
       OR NEW.value IS DISTINCT FROM OLD.value
       OR NEW.entry_date IS DISTINCT FROM OLD.entry_date
       OR NEW.title IS DISTINCT FROM OLD.title
     ) THEN
    NEW.approval_status := 'pending';
    NEW.reviewed_by := NULL;
    NEW.reviewed_at := NULL;
    NEW.review_note := NULL;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_wallet_protect_approval ON public.employee_wallet_entries;
CREATE TRIGGER trg_wallet_protect_approval
  BEFORE UPDATE ON public.employee_wallet_entries
  FOR EACH ROW
  EXECUTE FUNCTION public.protect_wallet_approval_fields();

-- 4. عزل دور 'wallet_only' عن جداول المخازن والأصناف وأوامر الشغل على مستوى قاعدة البيانات
DROP POLICY IF EXISTS "items_select_active_users" ON public.items;
CREATE POLICY "items_select_active_users"
  ON public.items
  FOR SELECT
  TO authenticated
  USING (
    public.is_active_user()
    AND NOT public.has_role(ARRAY['wallet_only'])
  );

DROP POLICY IF EXISTS "work_orders_select_active_users" ON public.work_orders;
CREATE POLICY "work_orders_select_active_users"
  ON public.work_orders
  FOR SELECT
  TO authenticated
  USING (
    public.is_active_user()
    AND NOT public.has_role(ARRAY['wallet_only'])
  );

DROP POLICY IF EXISTS "warehouse_logs_select_active_users" ON public.warehouse_logs;
CREATE POLICY "warehouse_logs_select_active_users"
  ON public.warehouse_logs
  FOR SELECT
  TO authenticated
  USING (
    public.is_active_user()
    AND NOT public.has_role(ARRAY['wallet_only'])
  );

DROP POLICY IF EXISTS "warehouse_logs_insert_active_users" ON public.warehouse_logs;
CREATE POLICY "warehouse_logs_insert_active_users"
  ON public.warehouse_logs
  FOR INSERT
  TO authenticated
  WITH CHECK (
    public.is_active_user()
    AND NOT public.has_role(ARRAY['wallet_only'])
    AND created_by = auth.uid()
  );

-- 5. دالة عرض رصيد إجازات الموظف الحالي لسنة محددة
DROP FUNCTION IF EXISTS public.get_my_leave_balance(int);
CREATE OR REPLACE FUNCTION public.get_my_leave_balance(p_year int DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_year int := COALESCE(p_year, EXTRACT(YEAR FROM (now() AT TIME ZONE 'Africa/Cairo'))::int);
  v_allocated numeric(6,2) := 21;
  v_used_approved numeric(12,2) := 0;
  v_used_pending numeric(12,2) := 0;
  v_used_rejected numeric(12,2) := 0;
BEGIN
  IF v_uid IS NULL OR NOT public.is_active_user() THEN
    RAISE EXCEPTION 'يجب تسجيل الدخول بحساب نشط' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(p.annual_leave_balance, 21)
  INTO v_allocated
  FROM public.profiles p
  WHERE p.id = v_uid;

  SELECT
    COALESCE(SUM(e.value) FILTER (WHERE e.approval_status = 'approved'), 0),
    COALESCE(SUM(e.value) FILTER (WHERE e.approval_status = 'pending'), 0),
    COALESCE(SUM(e.value) FILTER (WHERE e.approval_status = 'rejected'), 0)
  INTO v_used_approved, v_used_pending, v_used_rejected
  FROM public.employee_wallet_entries e
  WHERE e.user_id = v_uid
    AND e.entry_type = 'leave'
    AND EXTRACT(YEAR FROM e.entry_date)::int = v_year;

  RETURN jsonb_build_object(
    'year', v_year,
    'allocated', v_allocated,
    'used_approved', v_used_approved,
    'used_pending', v_used_pending,
    'used_rejected', v_used_rejected,
    'used_total', (v_used_approved + v_used_pending),
    'remaining', (v_allocated - (v_used_approved + v_used_pending))
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_my_leave_balance(int) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_my_leave_balance(int) TO authenticated;

-- 6. دالة داخلية لبناء بيانات تقرير المحفظة المجمع (للمصرح لهم ولروابط المشاركة)
CREATE OR REPLACE FUNCTION public._build_wallet_report_payload(
  p_year int,
  p_month int,
  p_status_filter text DEFAULT 'all_active',
  p_report_type text DEFAULT 'both'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_month_start date := make_date(p_year, p_month, 1);
  v_month_end date := (make_date(p_year, p_month, 1) + interval '1 month' - interval '1 day')::date;
  v_filter text := CASE
    WHEN p_status_filter IN ('all_active', 'approved', 'pending', 'all') THEN p_status_filter
    ELSE 'all_active'
  END;
  v_type text := CASE
    WHEN p_report_type IN ('overtime_allowances', 'leaves', 'both') THEN p_report_type
    ELSE 'both'
  END;
  v_employees jsonb := '[]'::jsonb;
BEGIN
  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'user_id', p.id,
        'full_name', p.full_name,
        'employee_code', p.employee_code,
        'role', p.role,
        'annual_leave_balance', COALESCE(p.annual_leave_balance, 21),
        'year_leaves_used', COALESCE(yr.year_leaves_used, 0),
        'year_leaves_remaining', COALESCE(p.annual_leave_balance, 21) - COALESCE(yr.year_leaves_used, 0),
        'month_overtime', CASE WHEN v_type IN ('overtime_allowances', 'both') THEN COALESCE(mo.month_overtime, 0) ELSE 0 END,
        'month_allowances', CASE WHEN v_type IN ('overtime_allowances', 'both') THEN COALESCE(mo.month_allowances, 0) ELSE 0 END,
        'month_bonuses', CASE WHEN v_type IN ('overtime_allowances', 'both') THEN COALESCE(mo.month_bonuses, 0) ELSE 0 END,
        'month_deductions', CASE WHEN v_type IN ('overtime_allowances', 'both') THEN COALESCE(mo.month_deductions, 0) ELSE 0 END,
        'month_leaves', CASE WHEN v_type IN ('leaves', 'both') THEN COALESCE(mo.month_leaves, 0) ELSE 0 END,
        'pending_count', COALESCE(mo.pending_count, 0),
        'month_entries_count', COALESCE(mo.month_entries_count, 0),
        'entries', COALESCE(mo.entries, '[]'::jsonb),
        'year_leave_entries', CASE WHEN v_type IN ('leaves', 'both') THEN COALESCE(yr.year_leave_entries, '[]'::jsonb) ELSE '[]'::jsonb END
      )
      ORDER BY p.full_name ASC
    ),
    '[]'::jsonb
  )
  INTO v_employees
  FROM public.profiles p
  LEFT JOIN LATERAL (
    SELECT
      COALESCE(SUM(e.value) FILTER (
        WHERE e.entry_type = 'leave'
          AND (
            (v_filter = 'all_active' AND e.approval_status IN ('pending', 'approved'))
            OR (v_filter = 'approved' AND e.approval_status = 'approved')
            OR (v_filter = 'pending' AND e.approval_status = 'pending')
            OR (v_filter = 'all')
          )
      ), 0) AS year_leaves_used,
      COALESCE(
        jsonb_agg(
          jsonb_build_object(
            'id', e.id,
            'entry_type', e.entry_type,
            'title', e.title,
            'value', e.value,
            'unit_label', e.unit_label,
            'entry_date', e.entry_date,
            'created_at', e.created_at,
            'notes', e.notes,
            'approval_status', e.approval_status,
            'review_note', e.review_note,
            'reviewed_at', e.reviewed_at
          )
          ORDER BY e.entry_date DESC, e.created_at DESC
        ) FILTER (WHERE e.entry_type = 'leave'),
        '[]'::jsonb
      ) AS year_leave_entries
    FROM public.employee_wallet_entries e
    WHERE e.user_id = p.id
      AND EXTRACT(YEAR FROM e.entry_date)::int = p_year
  ) yr ON true
  LEFT JOIN LATERAL (
    SELECT
      COALESCE(SUM(e.value) FILTER (
        WHERE e.entry_type = 'overtime'
          AND (
            (v_filter = 'all_active' AND e.approval_status IN ('pending', 'approved'))
            OR (v_filter = 'approved' AND e.approval_status = 'approved')
            OR (v_filter = 'pending' AND e.approval_status = 'pending')
            OR (v_filter = 'all')
          )
      ), 0) AS month_overtime,
      COALESCE(SUM(e.value) FILTER (
        WHERE e.entry_type = 'allowance'
          AND (
            (v_filter = 'all_active' AND e.approval_status IN ('pending', 'approved'))
            OR (v_filter = 'approved' AND e.approval_status = 'approved')
            OR (v_filter = 'pending' AND e.approval_status = 'pending')
            OR (v_filter = 'all')
          )
      ), 0) AS month_allowances,
      COALESCE(SUM(e.value) FILTER (
        WHERE e.entry_type = 'bonus'
          AND (
            (v_filter = 'all_active' AND e.approval_status IN ('pending', 'approved'))
            OR (v_filter = 'approved' AND e.approval_status = 'approved')
            OR (v_filter = 'pending' AND e.approval_status = 'pending')
            OR (v_filter = 'all')
          )
      ), 0) AS month_bonuses,
      COALESCE(SUM(e.value) FILTER (
        WHERE e.entry_type = 'deduction'
          AND (
            (v_filter = 'all_active' AND e.approval_status IN ('pending', 'approved'))
            OR (v_filter = 'approved' AND e.approval_status = 'approved')
            OR (v_filter = 'pending' AND e.approval_status = 'pending')
            OR (v_filter = 'all')
          )
      ), 0) AS month_deductions,
      COALESCE(SUM(e.value) FILTER (
        WHERE e.entry_type = 'leave'
          AND (
            (v_filter = 'all_active' AND e.approval_status IN ('pending', 'approved'))
            OR (v_filter = 'approved' AND e.approval_status = 'approved')
            OR (v_filter = 'pending' AND e.approval_status = 'pending')
            OR (v_filter = 'all')
          )
      ), 0) AS month_leaves,
      COUNT(*) FILTER (WHERE e.approval_status = 'pending')::int AS pending_count,
      COUNT(*)::int AS month_entries_count,
      COALESCE(
        jsonb_agg(
          jsonb_build_object(
            'id', e.id,
            'entry_type', e.entry_type,
            'title', e.title,
            'value', e.value,
            'unit_label', e.unit_label,
            'entry_date', e.entry_date,
            'created_at', e.created_at,
            'notes', e.notes,
            'approval_status', e.approval_status,
            'review_note', e.review_note,
            'reviewed_at', e.reviewed_at
          )
          ORDER BY e.entry_date DESC, e.created_at DESC
        ),
        '[]'::jsonb
      ) AS entries
    FROM public.employee_wallet_entries e
    WHERE e.user_id = p.id
      AND e.entry_date BETWEEN v_month_start AND v_month_end
      AND (
        v_type = 'both'
        OR (v_type = 'overtime_allowances' AND e.entry_type IN ('overtime', 'allowance', 'bonus', 'deduction'))
        OR (v_type = 'leaves' AND e.entry_type = 'leave')
      )
  ) mo ON true
  WHERE p.is_active = true;

  RETURN jsonb_build_object(
    'year', p_year,
    'month', p_month,
    'status_filter', v_filter,
    'report_type', v_type,
    'employees', v_employees
  );
END;
$$;

REVOKE ALL ON FUNCTION public._build_wallet_report_payload(int, int, text, text) FROM PUBLIC;

-- 7. دالة جلب التقرير المجمع للمحفظة (للأدمن ومن يملك صلاحية can_view_wallet_reports)
DROP FUNCTION IF EXISTS public.get_wallet_team_report(int, int, text);
CREATE OR REPLACE FUNCTION public.get_wallet_team_report(
  p_year int,
  p_month int,
  p_status_filter text DEFAULT 'all_active'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.can_manage_wallet_reports() THEN
    RAISE EXCEPTION 'ليس لديك صلاحية الاطلاع على تقارير المحفظة المجمعة' USING ERRCODE = '42501';
  END IF;

  IF p_month < 1 OR p_month > 12 OR p_year < 2020 OR p_year > 2100 THEN
    RAISE EXCEPTION 'الشهر أو السنة غير صالحة';
  END IF;

  RETURN public._build_wallet_report_payload(p_year, p_month, p_status_filter, 'both');
END;
$$;

REVOKE ALL ON FUNCTION public.get_wallet_team_report(int, int, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_wallet_team_report(int, int, text) TO authenticated;

-- 8. دالة تعديل رصيد إجازات موظف (تحديد رقم جديد أو إضافة/خصم أيام)
DROP FUNCTION IF EXISTS public.update_employee_leave_balance(uuid, numeric, numeric);
CREATE OR REPLACE FUNCTION public.update_employee_leave_balance(
  p_user_id uuid,
  p_new_balance numeric DEFAULT NULL,
  p_delta numeric DEFAULT NULL
)
RETURNS numeric
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_result numeric(6,2);
BEGIN
  IF NOT public.can_manage_wallet_reports() THEN
    RAISE EXCEPTION 'ليس لديك صلاحية تعديل رصيد الإجازات' USING ERRCODE = '42501';
  END IF;

  IF p_delta IS NOT NULL THEN
    UPDATE public.profiles
    SET annual_leave_balance = GREATEST(0, COALESCE(annual_leave_balance, 21) + p_delta)
    WHERE id = p_user_id
    RETURNING annual_leave_balance INTO v_result;
  ELSIF p_new_balance IS NOT NULL THEN
    IF p_new_balance < 0 OR p_new_balance > 365 THEN
      RAISE EXCEPTION 'رصيد الإجازات يجب أن يكون بين 0 و 365 يوم';
    END IF;
    UPDATE public.profiles
    SET annual_leave_balance = p_new_balance
    WHERE id = p_user_id
    RETURNING annual_leave_balance INTO v_result;
  ELSE
    RAISE EXCEPTION 'يرجى تحديد الرصيد الجديد أو مقدار الإضافة';
  END IF;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'الموظف غير موجود';
  END IF;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.update_employee_leave_balance(uuid, numeric, numeric) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.update_employee_leave_balance(uuid, numeric, numeric) TO authenticated;

-- 9. دالة اعتماد / رفض / إعادة بند محفظة للمراجعة
DROP FUNCTION IF EXISTS public.review_wallet_entry(uuid, text, text);
CREATE OR REPLACE FUNCTION public.review_wallet_entry(
  p_entry_id uuid,
  p_status text,
  p_review_note text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_row public.employee_wallet_entries%ROWTYPE;
BEGIN
  IF NOT public.can_manage_wallet_reports() THEN
    RAISE EXCEPTION 'ليس لديك صلاحية اعتماد أو تعديل حالة البنود' USING ERRCODE = '42501';
  END IF;

  IF p_status NOT IN ('pending', 'approved', 'rejected') THEN
    RAISE EXCEPTION 'حالة الاعتماد غير صالحة';
  END IF;

  PERFORM set_config('app.wallet_admin_action', 'true', true);

  UPDATE public.employee_wallet_entries
  SET
    approval_status = p_status,
    reviewed_by = CASE WHEN p_status = 'pending' THEN NULL ELSE auth.uid() END,
    reviewed_at = CASE WHEN p_status = 'pending' THEN NULL ELSE now() END,
    review_note = NULLIF(trim(COALESCE(p_review_note, '')), '')
  WHERE id = p_entry_id
  RETURNING * INTO v_row;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'البند غير موجود';
  END IF;

  RETURN jsonb_build_object(
    'id', v_row.id,
    'approval_status', v_row.approval_status,
    'reviewed_at', v_row.reviewed_at,
    'review_note', v_row.review_note
  );
END;
$$;

REVOKE ALL ON FUNCTION public.review_wallet_entry(uuid, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.review_wallet_entry(uuid, text, text) TO authenticated;

-- 10. جدول ودوال روابط المشاركة المؤقتة للتقارير (بتوقيت انتهاء تلقائي + إلغاء يدوي)
CREATE TABLE IF NOT EXISTS public.wallet_report_shares (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  token text NOT NULL UNIQUE,
  title text,
  report_type text NOT NULL CHECK (report_type IN ('overtime_allowances', 'leaves', 'both')),
  report_year int NOT NULL,
  report_month int NOT NULL CHECK (report_month BETWEEN 1 AND 12),
  status_filter text NOT NULL DEFAULT 'all_active'
    CHECK (status_filter IN ('all_active', 'approved', 'pending', 'all')),
  created_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  expires_at timestamptz NOT NULL,
  revoked_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_wallet_report_shares_token
  ON public.wallet_report_shares (token);

ALTER TABLE public.wallet_report_shares ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "wallet_shares_manage_authorized" ON public.wallet_report_shares;
CREATE POLICY "wallet_shares_manage_authorized"
  ON public.wallet_report_shares
  FOR ALL
  TO authenticated
  USING (public.can_manage_wallet_reports())
  WITH CHECK (public.can_manage_wallet_reports());

GRANT SELECT, INSERT, UPDATE, DELETE ON public.wallet_report_shares TO authenticated;

-- إنشاء رابط مشاركة مؤقت
DROP FUNCTION IF EXISTS public.create_wallet_report_share(text, int, int, int, text, text);
CREATE OR REPLACE FUNCTION public.create_wallet_report_share(
  p_report_type text,
  p_year int,
  p_month int,
  p_duration_hours int,
  p_status_filter text DEFAULT 'all_active',
  p_title text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_token text;
  v_hours int := LEAST(GREATEST(COALESCE(p_duration_hours, 24), 1), 720); -- من ساعة حتى 30 يوماً
  v_row public.wallet_report_shares%ROWTYPE;
BEGIN
  IF NOT public.can_manage_wallet_reports() THEN
    RAISE EXCEPTION 'ليس لديك صلاحية إنشاء روابط مشاركة للتقارير' USING ERRCODE = '42501';
  END IF;

  IF p_report_type NOT IN ('overtime_allowances', 'leaves', 'both') THEN
    RAISE EXCEPTION 'نوع التقرير غير صالح';
  END IF;

  IF p_month < 1 OR p_month > 12 OR p_year < 2020 OR p_year > 2100 THEN
    RAISE EXCEPTION 'الشهر أو السنة غير صالحة';
  END IF;

  v_token := encode(gen_random_bytes(24), 'hex');

  INSERT INTO public.wallet_report_shares (
    token,
    title,
    report_type,
    report_year,
    report_month,
    status_filter,
    created_by,
    expires_at
  ) VALUES (
    v_token,
    NULLIF(trim(COALESCE(p_title, '')), ''),
    p_report_type,
    p_year,
    p_month,
    CASE WHEN p_status_filter IN ('all_active', 'approved', 'pending', 'all') THEN p_status_filter ELSE 'all_active' END,
    auth.uid(),
    now() + make_interval(hours => v_hours)
  )
  RETURNING * INTO v_row;

  RETURN jsonb_build_object(
    'id', v_row.id,
    'token', v_row.token,
    'title', v_row.title,
    'report_type', v_row.report_type,
    'report_year', v_row.report_year,
    'report_month', v_row.report_month,
    'status_filter', v_row.status_filter,
    'expires_at', v_row.expires_at,
    'revoked_at', v_row.revoked_at,
    'created_at', v_row.created_at
  );
END;
$$;

REVOKE ALL ON FUNCTION public.create_wallet_report_share(text, int, int, int, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_wallet_report_share(text, int, int, int, text, text) TO authenticated;

-- قائمة روابط المشاركة الحالية
DROP FUNCTION IF EXISTS public.list_wallet_report_shares();
CREATE OR REPLACE FUNCTION public.list_wallet_report_shares()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_result jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.can_manage_wallet_reports() THEN
    RAISE EXCEPTION 'ليس لديك صلاحية عرض روابط المشاركة' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'id', s.id,
        'token', s.token,
        'title', s.title,
        'report_type', s.report_type,
        'report_year', s.report_year,
        'report_month', s.report_month,
        'status_filter', s.status_filter,
        'expires_at', s.expires_at,
        'revoked_at', s.revoked_at,
        'created_at', s.created_at,
        'is_active', (s.revoked_at IS NULL AND s.expires_at > now())
      )
      ORDER BY s.created_at DESC
    ),
    '[]'::jsonb
  )
  INTO v_result
  FROM (
    SELECT *
    FROM public.wallet_report_shares
    ORDER BY created_at DESC
    LIMIT 50
  ) s;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.list_wallet_report_shares() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.list_wallet_report_shares() TO authenticated;

-- إلغاء رابط مشاركة فوراً
DROP FUNCTION IF EXISTS public.revoke_wallet_report_share(uuid);
CREATE OR REPLACE FUNCTION public.revoke_wallet_report_share(p_share_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.can_manage_wallet_reports() THEN
    RAISE EXCEPTION 'ليس لديك صلاحية إلغاء روابط المشاركة' USING ERRCODE = '42501';
  END IF;

  UPDATE public.wallet_report_shares
  SET revoked_at = now()
  WHERE id = p_share_id
    AND revoked_at IS NULL;
END;
$$;

REVOKE ALL ON FUNCTION public.revoke_wallet_report_share(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.revoke_wallet_report_share(uuid) TO authenticated;

-- قراءة تقرير عبر رابط مشاركة مؤقت (متاح بدون تسجيل دخول طالما لم ينتهِ ولم يُلغَ)
DROP FUNCTION IF EXISTS public.get_shared_wallet_report(text);
CREATE OR REPLACE FUNCTION public.get_shared_wallet_report(p_token text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_share public.wallet_report_shares%ROWTYPE;
  v_report jsonb;
BEGIN
  IF p_token IS NULL OR char_length(trim(p_token)) < 16 THEN
    RETURN jsonb_build_object('status', 'invalid');
  END IF;

  SELECT *
  INTO v_share
  FROM public.wallet_report_shares s
  WHERE s.token = trim(p_token)
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('status', 'invalid');
  END IF;

  IF v_share.revoked_at IS NOT NULL THEN
    RETURN jsonb_build_object('status', 'revoked');
  END IF;

  IF v_share.expires_at <= now() THEN
    RETURN jsonb_build_object(
      'status', 'expired',
      'expires_at', v_share.expires_at
    );
  END IF;

  v_report := public._build_wallet_report_payload(
    v_share.report_year,
    v_share.report_month,
    v_share.status_filter,
    v_share.report_type
  );

  RETURN jsonb_build_object(
    'status', 'ok',
    'share', jsonb_build_object(
      'title', v_share.title,
      'report_type', v_share.report_type,
      'report_year', v_share.report_year,
      'report_month', v_share.report_month,
      'status_filter', v_share.status_filter,
      'expires_at', v_share.expires_at,
      'created_at', v_share.created_at
    ),
    'report', v_report
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_shared_wallet_report(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_shared_wallet_report(text) TO anon, authenticated;

-- 11. تحديث دوال إدارة المستخدمين لإرجاع وحفظ صلاحية تقارير المحفظة ورصيد الإجازات ودور wallet_only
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
    COALESCE(p.can_view_wallet_reports, false),
    COALESCE(p.annual_leave_balance, 21)::numeric,
    p.created_at
  FROM public.profiles p
  INNER JOIN auth.users u ON u.id = p.id
  ORDER BY p.created_at DESC;
END;
$$;

DROP FUNCTION IF EXISTS public.admin_create_user(text, text, text, text, text, boolean, jsonb, boolean, boolean, text);
DROP FUNCTION IF EXISTS public.admin_create_user(text, text, text, text, text, boolean, jsonb, boolean, boolean, text, boolean, numeric);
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
  p_annual_leave_balance numeric DEFAULT 21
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
    WHEN v_role = 'wallet_only' THEN 'none'
    WHEN COALESCE(trim(p_edit_logs_scope), 'none') IN ('none', 'own', 'all') THEN trim(p_edit_logs_scope)
    ELSE 'none'
  END;
  v_can_wallet_reports boolean := (v_role = 'admin') OR (v_role <> 'wallet_only' AND COALESCE(p_can_view_wallet_reports, false));
  v_leave_balance numeric(6,2) := GREATEST(0, LEAST(365, COALESCE(p_annual_leave_balance, 21)));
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

  IF v_role NOT IN ('admin', 'supervisor', 'shipping', 'worker', 'wallet_only') THEN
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
    can_view_wallet_reports = v_can_wallet_reports,
    annual_leave_balance = v_leave_balance
  WHERE pr.id = v_user_id;

  IF NOT FOUND THEN
    INSERT INTO public.profiles (
      id, full_name, employee_code, role, is_active,
      can_view_reports, allowed_report_scopes,
      can_view_consolidated_report, can_view_team_engagement,
      edit_logs_scope, can_view_wallet_reports, annual_leave_balance
    ) VALUES (
      v_user_id, v_full_name, v_code, v_role, true,
      v_can_reports, v_scopes,
      v_can_consolidated, v_can_engagement,
      v_edit_scope, v_can_wallet_reports, v_leave_balance
    );
  END IF;

  RETURN QUERY
  SELECT
    p.id, p.full_name, p.employee_code, v_email, p.role, p.is_active,
    p.can_view_reports, p.allowed_report_scopes,
    p.can_view_consolidated_report, p.can_view_team_engagement,
    p.edit_logs_scope, p.can_view_wallet_reports, p.annual_leave_balance::numeric,
    p.created_at
  FROM public.profiles p
  WHERE p.id = v_user_id;
END;
$$;

DROP FUNCTION IF EXISTS public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb, boolean, boolean, text);
DROP FUNCTION IF EXISTS public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb, boolean, boolean, text, boolean, numeric);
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
  p_annual_leave_balance numeric DEFAULT 21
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
    WHEN v_role = 'wallet_only' THEN 'none'
    WHEN COALESCE(trim(p_edit_logs_scope), 'none') IN ('none', 'own', 'all') THEN trim(p_edit_logs_scope)
    ELSE 'none'
  END;
  v_can_wallet_reports boolean := (v_role = 'admin') OR (v_role <> 'wallet_only' AND COALESCE(p_can_view_wallet_reports, false));
  v_leave_balance numeric(6,2) := GREATEST(0, LEAST(365, COALESCE(p_annual_leave_balance, 21)));
BEGIN
  IF NOT public.has_role(ARRAY['admin']) THEN
    RAISE EXCEPTION 'هذه العملية متاحة لمدير النظام فقط' USING ERRCODE = '42501';
  END IF;

  IF p_user_id = auth.uid() AND (p_is_active = false OR v_role <> 'admin') THEN
    RAISE EXCEPTION 'لا يمكنك إيقاف حسابك الشخصي أو سحب صلاحية المدير عن نفسك';
  END IF;

  IF v_role NOT IN ('admin', 'supervisor', 'shipping', 'worker', 'wallet_only') THEN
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
    can_view_wallet_reports = v_can_wallet_reports,
    annual_leave_balance = v_leave_balance
  WHERE pr.id = p_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'الموظف غير موجود';
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_users() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_create_user(text, text, text, text, text, boolean, jsonb, boolean, boolean, text, boolean, numeric) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb, boolean, boolean, text, boolean, numeric) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.admin_list_users() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_create_user(text, text, text, text, text, boolean, jsonb, boolean, boolean, text, boolean, numeric) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb, boolean, boolean, text, boolean, numeric) TO authenticated;

NOTIFY pgrst, 'reload schema';
