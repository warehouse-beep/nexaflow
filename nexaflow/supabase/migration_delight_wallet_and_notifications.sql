-- ============================================================================
-- ميزات التفاعل والاحتفال ومحفظة الموظف الشخصية (خطة Supabase المجانية)
-- آمن لإعادة التشغيل ولا يحذف أي بيانات موجودة
-- نفّذ هذا الملف مرة واحدة في Supabase SQL Editor
-- ============================================================================

-- 1. إضافة عمود تاريخ الميلاد في جدول الملفات الشخصية (profiles)
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS birth_date date;

-- 2. دالة آمنة تسمح للموظف النشط بتحديث تاريخ ميلاده فقط (دون تعديل أي صلاحيات أخرى)
CREATE OR REPLACE FUNCTION public.set_my_birth_date(p_birth_date date)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL OR NOT public.is_active_user() THEN
    RAISE EXCEPTION 'يجب تسجيل الدخول بحساب نشط' USING ERRCODE = '42501';
  END IF;

  IF p_birth_date IS NOT NULL AND (
    p_birth_date > current_date OR p_birth_date < date '1940-01-01'
  ) THEN
    RAISE EXCEPTION 'تاريخ الميلاد غير صالح' USING ERRCODE = '22007';
  END IF;

  UPDATE public.profiles
  SET birth_date = p_birth_date
  WHERE id = v_uid;
END;
$$;

REVOKE ALL ON FUNCTION public.set_my_birth_date(date) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.set_my_birth_date(date) TO authenticated;

-- 3. دالة عامة لجميع الموظفين النشطين لجلب أعياد الميلاد (اليوم والشهر فقط بدون السنة!) + لوحة شرف الأسبوع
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

  -- أعياد الميلاد اليوم وخلال الـ 7 أيام القادمة (بدون كشف سنة الميلاد)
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
      AND p.birth_date IS NOT NULL
  ) b
  WHERE b.days_until BETWEEN 0 AND 7;

  -- لوحة شرف الأسبوع (أعلى 10 موظفين نشاطاً في آخر 7 أيام)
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

-- 4. إعداد شريط الرسائل / التهاني من الإدارة داخل studio_settings
DO $$
BEGIN
  IF to_regclass('public.studio_settings') IS NOT NULL THEN
    INSERT INTO public.studio_settings (key, value)
    VALUES (
      'announcement_banner',
      '{"enabled": false, "message": "", "emoji": "📢"}'::jsonb
    )
    ON CONFLICT (key) DO NOTHING;
  END IF;
END $$;

-- 5. جدول محفظة الموظف الشخصية (سرّية بالكامل لكل موظف وحده فقط)
CREATE TABLE IF NOT EXISTS public.employee_wallet_entries (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  entry_type text NOT NULL CHECK (
    entry_type IN ('overtime', 'allowance', 'leave', 'bonus', 'deduction')
  ),
  title text NOT NULL,
  value numeric(12,2) NOT NULL CHECK (value > 0),
  unit_label text NOT NULL,
  entry_date date NOT NULL DEFAULT ((now() AT TIME ZONE 'Africa/Cairo')::date),
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_wallet_user_date
  ON public.employee_wallet_entries (user_id, entry_date DESC);

DROP TRIGGER IF EXISTS trg_wallet_updated_at ON public.employee_wallet_entries;
CREATE TRIGGER trg_wallet_updated_at
  BEFORE UPDATE ON public.employee_wallet_entries
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.employee_wallet_entries ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "wallet_select_own" ON public.employee_wallet_entries;
CREATE POLICY "wallet_select_own"
  ON public.employee_wallet_entries
  FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id AND public.is_active_user());

DROP POLICY IF EXISTS "wallet_insert_own" ON public.employee_wallet_entries;
CREATE POLICY "wallet_insert_own"
  ON public.employee_wallet_entries
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id AND public.is_active_user());

DROP POLICY IF EXISTS "wallet_update_own" ON public.employee_wallet_entries;
CREATE POLICY "wallet_update_own"
  ON public.employee_wallet_entries
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id AND public.is_active_user())
  WITH CHECK (auth.uid() = user_id AND public.is_active_user());

DROP POLICY IF EXISTS "wallet_delete_own" ON public.employee_wallet_entries;
CREATE POLICY "wallet_delete_own"
  ON public.employee_wallet_entries
  FOR DELETE
  TO authenticated
  USING (auth.uid() = user_id AND public.is_active_user());

GRANT SELECT, INSERT, UPDATE, DELETE ON public.employee_wallet_entries TO authenticated;

NOTIFY pgrst, 'reload schema';
