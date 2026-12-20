-- ============================================================================
-- دور «مشاهد» (viewer - قراءة فقط وخارج منظومة المحفظة)
-- + فلاتر متقدمة لتقارير المحفظة وحفظ الفلتر داخل روابط المشاركة المؤقتة
-- آمن لإعادة التشغيل ولا يحذف أي بيانات موجودة
-- نفّذ هذا الملف مرة واحدة في Supabase SQL Editor (بعد migration_wallet_reports_leave_and_shares.sql)
-- ============================================================================

-- 1. تحديث قيد الدور الوظيفي لإضافة دور 'viewer' (مشاهد خارج منظومة المحفظة)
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
    CHECK (role IN ('admin', 'supervisor', 'shipping', 'worker', 'wallet_only', 'viewer'));
END $$;

-- 2. عزل دور 'viewer' عن الإدخال في سجل المخازن وعن المحفظة الشخصية
DROP POLICY IF EXISTS "warehouse_logs_insert_active_users" ON public.warehouse_logs;
CREATE POLICY "warehouse_logs_insert_active_users"
  ON public.warehouse_logs
  FOR INSERT
  TO authenticated
  WITH CHECK (
    public.is_active_user()
    AND NOT public.has_role(ARRAY['wallet_only', 'viewer'])
    AND created_by = auth.uid()
  );

-- منع 'viewer' من قراءة أو كتابة محفظة شخصية (لأنه خارج المنظومة تماماً)
DROP POLICY IF EXISTS "wallet_select_own" ON public.employee_wallet_entries;
CREATE POLICY "wallet_select_own"
  ON public.employee_wallet_entries
  FOR SELECT
  TO authenticated
  USING (
    auth.uid() = user_id
    AND public.is_active_user()
    AND NOT public.has_role(ARRAY['viewer'])
  );

DROP POLICY IF EXISTS "wallet_insert_own" ON public.employee_wallet_entries;
CREATE POLICY "wallet_insert_own"
  ON public.employee_wallet_entries
  FOR INSERT
  TO authenticated
  WITH CHECK (
    auth.uid() = user_id
    AND public.is_active_user()
    AND NOT public.has_role(ARRAY['viewer'])
  );

DROP POLICY IF EXISTS "wallet_update_own" ON public.employee_wallet_entries;
CREATE POLICY "wallet_update_own"
  ON public.employee_wallet_entries
  FOR UPDATE
  TO authenticated
  USING (
    auth.uid() = user_id
    AND public.is_active_user()
    AND NOT public.has_role(ARRAY['viewer'])
  )
  WITH CHECK (
    auth.uid() = user_id
    AND public.is_active_user()
    AND NOT public.has_role(ARRAY['viewer'])
  );

DROP POLICY IF EXISTS "wallet_delete_own" ON public.employee_wallet_entries;
CREATE POLICY "wallet_delete_own"
  ON public.employee_wallet_entries
  FOR DELETE
  TO authenticated
  USING (
    auth.uid() = user_id
    AND public.is_active_user()
    AND NOT public.has_role(ARRAY['viewer'])
  );

-- استبعاد 'viewer' من أعياد الميلاد ولوحة شرف الأسبوع
DROP FUNCTION IF EXISTS public.get_team_celebrations();
CREATE OR REPLACE FUNCTION public.get_team_celebrations()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_today date := (now() AT TIME ZONE 'Africa/Cairo')::date;
  v_week_start timestamptz := ((v_today - 6)::timestamp AT TIME ZONE 'Africa/Cairo');
  v_birthdays jsonb := '[]'::jsonb;
  v_leaderboard jsonb := '[]'::jsonb;
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_active_user() THEN
    RAISE EXCEPTION 'يجب تسجيل الدخول بحساب نشط' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'user_id', b.id,
        'full_name', b.full_name,
        'birth_month', b.birth_month,
        'birth_day', b.birth_day,
        'days_until', b.days_until,
        'is_today', b.days_until = 0
      )
      ORDER BY b.days_until ASC, b.full_name ASC
    ),
    '[]'::jsonb
  )
  INTO v_birthdays
  FROM (
    SELECT
      p.id,
      p.full_name,
      EXTRACT(MONTH FROM p.birth_date)::int AS birth_month,
      EXTRACT(DAY FROM p.birth_date)::int AS birth_day,
      CASE
        WHEN make_date(
          EXTRACT(YEAR FROM v_today)::int,
          LEAST(EXTRACT(MONTH FROM p.birth_date)::int, 12),
          CASE
            WHEN EXTRACT(MONTH FROM p.birth_date)::int = 2 AND EXTRACT(DAY FROM p.birth_date)::int = 29
                 AND NOT ((EXTRACT(YEAR FROM v_today)::int % 4 = 0 AND EXTRACT(YEAR FROM v_today)::int % 100 <> 0) OR (EXTRACT(YEAR FROM v_today)::int % 400 = 0))
            THEN 28
            ELSE EXTRACT(DAY FROM p.birth_date)::int
          END
        ) >= v_today
        THEN make_date(
          EXTRACT(YEAR FROM v_today)::int,
          LEAST(EXTRACT(MONTH FROM p.birth_date)::int, 12),
          CASE
            WHEN EXTRACT(MONTH FROM p.birth_date)::int = 2 AND EXTRACT(DAY FROM p.birth_date)::int = 29
                 AND NOT ((EXTRACT(YEAR FROM v_today)::int % 4 = 0 AND EXTRACT(YEAR FROM v_today)::int % 100 <> 0) OR (EXTRACT(YEAR FROM v_today)::int % 400 = 0))
            THEN 28
            ELSE EXTRACT(DAY FROM p.birth_date)::int
          END
        ) - v_today
        ELSE make_date(
          EXTRACT(YEAR FROM v_today)::int + 1,
          LEAST(EXTRACT(MONTH FROM p.birth_date)::int, 12),
          CASE
            WHEN EXTRACT(MONTH FROM p.birth_date)::int = 2 AND EXTRACT(DAY FROM p.birth_date)::int = 29
                 AND NOT (((EXTRACT(YEAR FROM v_today)::int + 1) % 4 = 0 AND (EXTRACT(YEAR FROM v_today)::int + 1) % 100 <> 0) OR ((EXTRACT(YEAR FROM v_today)::int + 1) % 400 = 0))
            THEN 28
            ELSE EXTRACT(DAY FROM p.birth_date)::int
          END
        ) - v_today
      END AS days_until
    FROM public.profiles p
    WHERE p.is_active = true
      AND p.role <> 'viewer'
      AND p.birth_date IS NOT NULL
  ) b
  WHERE b.days_until BETWEEN 0 AND 7;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'user_id', t.user_id,
        'full_name', t.full_name,
        'logs_count', t.logs_count,
        'with_image_count', t.with_image_count,
        'active_days', t.active_days,
        'points', t.points
      )
      ORDER BY t.points DESC, t.logs_count DESC, t.full_name ASC
    ),
    '[]'::jsonb
  )
  INTO v_leaderboard
  FROM (
    SELECT
      p.id AS user_id,
      p.full_name,
      COUNT(l.id)::int AS logs_count,
      COUNT(l.id) FILTER (WHERE l.image_url IS NOT NULL AND l.image_url <> '')::int AS with_image_count,
      COUNT(DISTINCT (l.created_at AT TIME ZONE 'Africa/Cairo')::date)::int AS active_days,
      (
        COUNT(l.id) * 10
        + COUNT(l.id) FILTER (WHERE l.image_url IS NOT NULL AND l.image_url <> '') * 5
        + COUNT(DISTINCT (l.created_at AT TIME ZONE 'Africa/Cairo')::date) * 15
      )::int AS points
    FROM public.profiles p
    LEFT JOIN public.warehouse_logs l
      ON l.created_by = p.id
      AND l.created_at >= v_week_start
    WHERE p.is_active = true
      AND p.role NOT IN ('viewer', 'wallet_only')
    GROUP BY p.id, p.full_name
    HAVING COUNT(l.id) > 0
    ORDER BY (
        COUNT(l.id) * 10
        + COUNT(l.id) FILTER (WHERE l.image_url IS NOT NULL AND l.image_url <> '') * 5
        + COUNT(DISTINCT (l.created_at AT TIME ZONE 'Africa/Cairo')::date) * 15
      ) DESC
    LIMIT 10
  ) t;

  RETURN jsonb_build_object(
    'birthdays', v_birthdays,
    'leaderboard', v_leaderboard
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_team_celebrations() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_team_celebrations() TO authenticated;

-- 3. منع 'viewer' من تعديل رصيد إجازاته (فهو خارج منظومة المحفظة)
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

  IF public.has_role(ARRAY['viewer']) THEN
    RAISE EXCEPTION 'حساب المشاهد خارج منظومة المحفظة' USING ERRCODE = '42501';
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

-- 4. إضافة عمود حفظ الفلاتر داخل روابط المشاركة المؤقتة
ALTER TABLE public.wallet_report_shares
  ADD COLUMN IF NOT EXISTS filters jsonb NOT NULL DEFAULT '{}'::jsonb;

-- 5. ترقية دالة بناء التقرير المجمع لدعم الفلاتر المتقدمة واستبعاد حسابات 'viewer'
DROP FUNCTION IF EXISTS public._build_wallet_report_payload(int, int, text, text);
DROP FUNCTION IF EXISTS public._build_wallet_report_payload(int, int, text, text, jsonb);
CREATE OR REPLACE FUNCTION public._build_wallet_report_payload(
  p_year int,
  p_month int,
  p_status_filter text DEFAULT 'all_active',
  p_report_type text DEFAULT 'both',
  p_filters jsonb DEFAULT '{}'::jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_month_start date := make_date(p_year, p_month, 1);
  v_month_end date := (make_date(p_year, p_month, 1) + interval '1 month' - interval '1 day')::date;
  v_last_day int := EXTRACT(DAY FROM v_month_end)::int;
  v_filter text := CASE
    WHEN p_status_filter IN ('all_active', 'approved', 'pending', 'all') THEN p_status_filter
    ELSE 'all_active'
  END;
  v_type text := CASE
    WHEN p_report_type IN ('overtime_allowances', 'leaves', 'both') THEN p_report_type
    ELSE 'both'
  END;
  v_filters jsonb := COALESCE(p_filters, '{}'::jsonb);
  v_search text := NULLIF(trim(COALESCE(v_filters->>'search', '')), '');
  v_only_with_entries boolean := COALESCE((v_filters->>'only_with_entries')::boolean, false);
  v_sort_by text := COALESCE(NULLIF(trim(v_filters->>'sort_by'), ''), 'name_asc');
  v_day_from int := CASE
    WHEN (v_filters->>'day_from') ~ '^\d+$'
    THEN GREATEST(1, LEAST(v_last_day, (v_filters->>'day_from')::int))
    ELSE 1
  END;
  v_day_to int := CASE
    WHEN (v_filters->>'day_to') ~ '^\d+$'
    THEN GREATEST(1, LEAST(v_last_day, (v_filters->>'day_to')::int))
    ELSE v_last_day
  END;
  v_roles text[] := ARRAY(
    SELECT jsonb_array_elements_text(
      CASE WHEN jsonb_typeof(v_filters->'roles') = 'array' THEN v_filters->'roles' ELSE '[]'::jsonb END
    )
  );
  v_entry_types text[] := ARRAY(
    SELECT jsonb_array_elements_text(
      CASE WHEN jsonb_typeof(v_filters->'entry_types') = 'array' THEN v_filters->'entry_types' ELSE '[]'::jsonb END
    )
  );
  v_employee_ids uuid[] := ARRAY(
    SELECT (x)::uuid
    FROM jsonb_array_elements_text(
      CASE WHEN jsonb_typeof(v_filters->'employee_ids') = 'array' THEN v_filters->'employee_ids' ELSE '[]'::jsonb END
    ) AS x
    WHERE x ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  );
  v_range_start date;
  v_range_end date;
  v_employees jsonb := '[]'::jsonb;
BEGIN
  IF v_day_from > v_day_to THEN
    v_range_start := make_date(p_year, p_month, v_day_to);
    v_range_end := make_date(p_year, p_month, v_day_from);
  ELSE
    v_range_start := make_date(p_year, p_month, v_day_from);
    v_range_end := make_date(p_year, p_month, v_day_to);
  END IF;

  SELECT COALESCE(
    jsonb_agg(row_data.obj ORDER BY row_data.sort_num DESC NULLS LAST, row_data.sort_num_asc ASC NULLS LAST, row_data.full_name ASC),
    '[]'::jsonb
  )
  INTO v_employees
  FROM (
    SELECT
      p.full_name,
      CASE v_sort_by
        WHEN 'overtime_desc' THEN COALESCE(mo.month_overtime, 0)
        WHEN 'allowances_desc' THEN COALESCE(mo.month_allowances, 0)
        WHEN 'net_desc' THEN (COALESCE(mo.month_allowances, 0) + COALESCE(mo.month_bonuses, 0) - COALESCE(mo.month_deductions, 0))
        WHEN 'leaves_month_desc' THEN COALESCE(mo.month_leaves, 0)
        ELSE NULL
      END AS sort_num,
      CASE v_sort_by
        WHEN 'leaves_remaining_asc' THEN (COALESCE(p.annual_leave_balance, 21) - COALESCE(yr.year_leaves_used, 0))
        ELSE NULL
      END AS sort_num_asc,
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
      ) AS obj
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
        COUNT(*) FILTER (
          WHERE (
            (v_filter = 'all_active' AND e.approval_status IN ('pending', 'approved'))
            OR (v_filter = 'approved' AND e.approval_status = 'approved')
            OR (v_filter = 'pending' AND e.approval_status = 'pending')
            OR (v_filter = 'all')
          )
        )::int AS month_entries_count,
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
          ) FILTER (
            WHERE (
              (v_filter = 'all_active' AND e.approval_status IN ('pending', 'approved'))
              OR (v_filter = 'approved' AND e.approval_status = 'approved')
              OR (v_filter = 'pending' AND e.approval_status = 'pending')
              OR (v_filter = 'all')
            )
          ),
          '[]'::jsonb
        ) AS entries
      FROM public.employee_wallet_entries e
      WHERE e.user_id = p.id
        AND e.entry_date BETWEEN v_range_start AND v_range_end
        AND (
          v_type = 'both'
          OR (v_type = 'overtime_allowances' AND e.entry_type IN ('overtime', 'allowance', 'bonus', 'deduction'))
          OR (v_type = 'leaves' AND e.entry_type = 'leave')
        )
        AND (
          cardinality(v_entry_types) = 0
          OR e.entry_type = ANY(v_entry_types)
        )
    ) mo ON true
    WHERE p.is_active = true
      AND p.role <> 'viewer'
      AND (cardinality(v_roles) = 0 OR p.role = ANY(v_roles))
      AND (cardinality(v_employee_ids) = 0 OR p.id = ANY(v_employee_ids))
      AND (
        v_search IS NULL
        OR p.full_name ILIKE '%' || v_search || '%'
        OR p.employee_code ILIKE '%' || v_search || '%'
      )
      AND (
        NOT v_only_with_entries
        OR COALESCE(mo.month_entries_count, 0) > 0
      )
  ) row_data;

  RETURN jsonb_build_object(
    'year', p_year,
    'month', p_month,
    'status_filter', v_filter,
    'report_type', v_type,
    'filters', v_filters,
    'employees', v_employees
  );
END;
$$;

REVOKE ALL ON FUNCTION public._build_wallet_report_payload(int, int, text, text, jsonb) FROM PUBLIC;

-- 6. تحديث get_wallet_team_report لاستقبال الفلاتر المتقدمة
DROP FUNCTION IF EXISTS public.get_wallet_team_report(int, int, text);
DROP FUNCTION IF EXISTS public.get_wallet_team_report(int, int, text, jsonb);
CREATE OR REPLACE FUNCTION public.get_wallet_team_report(
  p_year int,
  p_month int,
  p_status_filter text DEFAULT 'all_active',
  p_filters jsonb DEFAULT '{}'::jsonb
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

  RETURN public._build_wallet_report_payload(p_year, p_month, p_status_filter, 'both', COALESCE(p_filters, '{}'::jsonb));
END;
$$;

REVOKE ALL ON FUNCTION public.get_wallet_team_report(int, int, text, jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_wallet_team_report(int, int, text, jsonb) TO authenticated;

-- 7. تحديث create_wallet_report_share و list_wallet_report_shares و get_shared_wallet_report لدعم الفلاتر المحفوظة
DROP FUNCTION IF EXISTS public.create_wallet_report_share(text, int, int, int, text, text);
DROP FUNCTION IF EXISTS public.create_wallet_report_share(text, int, int, int, text, text, jsonb);
CREATE OR REPLACE FUNCTION public.create_wallet_report_share(
  p_report_type text,
  p_year int,
  p_month int,
  p_duration_hours int,
  p_status_filter text DEFAULT 'all_active',
  p_title text DEFAULT NULL,
  p_filters jsonb DEFAULT '{}'::jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_token text;
  v_hours int := LEAST(GREATEST(COALESCE(p_duration_hours, 24), 1), 720);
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
    filters,
    created_by,
    expires_at
  ) VALUES (
    v_token,
    NULLIF(trim(COALESCE(p_title, '')), ''),
    p_report_type,
    p_year,
    p_month,
    CASE WHEN p_status_filter IN ('all_active', 'approved', 'pending', 'all') THEN p_status_filter ELSE 'all_active' END,
    COALESCE(p_filters, '{}'::jsonb),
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
    'filters', COALESCE(v_row.filters, '{}'::jsonb),
    'expires_at', v_row.expires_at,
    'revoked_at', v_row.revoked_at,
    'created_at', v_row.created_at
  );
END;
$$;

REVOKE ALL ON FUNCTION public.create_wallet_report_share(text, int, int, int, text, text, jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_wallet_report_share(text, int, int, int, text, text, jsonb) TO authenticated;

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
        'filters', COALESCE(s.filters, '{}'::jsonb),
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
    v_share.report_type,
    COALESCE(v_share.filters, '{}'::jsonb)
  );

  RETURN jsonb_build_object(
    'status', 'ok',
    'share', jsonb_build_object(
      'title', v_share.title,
      'report_type', v_share.report_type,
      'report_year', v_share.report_year,
      'report_month', v_share.report_month,
      'status_filter', v_share.status_filter,
      'filters', COALESCE(v_share.filters, '{}'::jsonb),
      'expires_at', v_share.expires_at,
      'created_at', v_share.created_at
    ),
    'report', v_report
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_shared_wallet_report(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_shared_wallet_report(text) TO anon, authenticated;

-- 8. دالة مساعدة لجلب قائمة الموظفين المشمولين في المحفظة لقائمة الفلتر المتعدد
DROP FUNCTION IF EXISTS public.list_wallet_employees_for_filter();
CREATE OR REPLACE FUNCTION public.list_wallet_employees_for_filter()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_result jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.can_manage_wallet_reports() THEN
    RAISE EXCEPTION 'ليس لديك صلاحية الاطلاع على قائمة الموظفين' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'user_id', p.id,
        'full_name', p.full_name,
        'employee_code', p.employee_code,
        'role', p.role
      )
      ORDER BY p.full_name ASC
    ),
    '[]'::jsonb
  )
  INTO v_result
  FROM public.profiles p
  WHERE p.is_active = true
    AND p.role <> 'viewer';

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.list_wallet_employees_for_filter() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.list_wallet_employees_for_filter() TO authenticated;

-- 9. تحديث admin_create_user و admin_update_user لدعم دور 'viewer'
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
    WHEN v_role IN ('wallet_only', 'viewer') THEN 'none'
    WHEN COALESCE(trim(p_edit_logs_scope), 'none') IN ('none', 'own', 'all') THEN trim(p_edit_logs_scope)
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
    WHEN v_role IN ('wallet_only', 'viewer') THEN 'none'
    WHEN COALESCE(trim(p_edit_logs_scope), 'none') IN ('none', 'own', 'all') THEN trim(p_edit_logs_scope)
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
    can_view_wallet_reports = v_can_wallet_reports,
    annual_leave_balance = v_leave_balance
  WHERE pr.id = p_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'الموظف غير موجود';
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_create_user(text, text, text, text, text, boolean, jsonb, boolean, boolean, text, boolean, numeric) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb, boolean, boolean, text, boolean, numeric) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.admin_create_user(text, text, text, text, text, boolean, jsonb, boolean, boolean, text, boolean, numeric) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_update_user(uuid, text, text, text, boolean, boolean, jsonb, boolean, boolean, text, boolean, numeric) TO authenticated;

NOTIFY pgrst, 'reload schema';
