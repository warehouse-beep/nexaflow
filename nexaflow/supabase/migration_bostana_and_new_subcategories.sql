-- ============================================================================
-- تحديث الأقسام:
-- 1. تغيير القسم الرئيسي «الإنتاج» إلى «بستانا» مع ترحيل كافة السجلات السابقة تلقائياً
-- 2. إضافة الأقسام الفرعية الجديدة: «التحويل» (تحت بستانا والغير)، و«المشتريات» و«المبيعات» (تحت بستانا)
-- نفّذ هذا الملف مرة واحدة في Supabase SQL Editor (آمن ولا يحذف أي بيانات)
-- ============================================================================

-- 1. إزالة قيود CHECK القديمة عن جدول warehouse_logs حتى نتمكن من ترحيل البيانات وإضافة الأقسام ونوع الحركة الجديد
DO $$
DECLARE
  r RECORD;
BEGIN
  FOR r IN
    SELECT conname
    FROM pg_constraint
    WHERE conrelid = 'public.warehouse_logs'::regclass
      AND contype = 'c'
      AND (
        pg_get_constraintdef(oid) ILIKE '%main_category%'
        OR pg_get_constraintdef(oid) ILIKE '%sub_category%'
        OR pg_get_constraintdef(oid) ILIKE '%movement_type%'
        OR conname IN (
          'chk_warehouse_category_hierarchy',
          'chk_work_order_applicable_categories',
          'warehouse_logs_main_category_check',
          'warehouse_logs_sub_category_check',
          'warehouse_logs_movement_type_check'
        )
      )
  LOOP
    EXECUTE format('ALTER TABLE public.warehouse_logs DROP CONSTRAINT IF EXISTS %I', r.conname);
  END LOOP;
END $$;

-- 2. ترحيل كل السجلات السابقة من «الإنتاج» إلى «بستانا» وتوحيد نوع حركة «التحويل» إلى «تحويل»
UPDATE public.warehouse_logs
SET main_category = 'بستانا'
WHERE main_category = 'الإنتاج';

UPDATE public.warehouse_logs
SET movement_type = 'تحويل'
WHERE sub_category = 'التحويل'
  AND movement_type <> 'تحويل';

-- 3. إعادة إضافة قيود التحقق المحدثة على warehouse_logs
ALTER TABLE public.warehouse_logs
  ADD CONSTRAINT warehouse_logs_main_category_check
    CHECK (main_category IN ('الغير', 'الشحن', 'بستانا')),
  ADD CONSTRAINT warehouse_logs_sub_category_check
    CHECK (
      sub_category IN (
        'تحميلات',
        'تصنيع',
        'التصدير',
        'التصنيع',
        'التعبئة',
        'التجفيد',
        'التحويل',
        'المشتريات',
        'المبيعات'
      )
    ),
  ADD CONSTRAINT warehouse_logs_movement_type_check
    CHECK (movement_type IN ('صرف', 'استلام', 'تحويل', 'عام')),
  ADD CONSTRAINT chk_warehouse_category_hierarchy
    CHECK (
      (main_category = 'الغير' AND sub_category IN ('تحميلات', 'تصنيع') AND movement_type = 'عام')
      OR
      (main_category = 'الغير' AND sub_category = 'التحويل' AND movement_type = 'تحويل')
      OR
      (main_category = 'الشحن' AND sub_category = 'التصدير' AND movement_type = 'عام')
      OR
      (main_category = 'بستانا' AND sub_category IN ('التصنيع', 'التعبئة', 'التجفيد', 'المشتريات', 'المبيعات') AND movement_type IN ('صرف', 'استلام'))
      OR
      (main_category = 'بستانا' AND sub_category = 'التحويل' AND movement_type = 'تحويل')
    ),
  ADD CONSTRAINT chk_work_order_applicable_categories
    CHECK (
      work_order_id IS NULL
      OR (main_category = 'بستانا' AND sub_category = 'التعبئة')
      OR (main_category = 'الشحن' AND sub_category = 'التصدير')
    );

ALTER TABLE public.warehouse_logs
  ADD COLUMN IF NOT EXISTS from_warehouse text,
  ADD COLUMN IF NOT EXISTS to_warehouse text;

DO $$
BEGIN
  IF to_regclass('public.studio_settings') IS NOT NULL THEN
    INSERT INTO public.studio_settings (key, value)
    VALUES (
      'warehouses_list',
      '["المخزن الرئيسي", "مخزن الخامات", "مخزن التام", "الثلاجة 1", "الثلاجة 2", "مخزن التعبئة", "مخزن التصدير"]'::jsonb
    )
    ON CONFLICT (key) DO NOTHING;
  END IF;
END $$;

-- 4. تحديث جدول الحقول المخصصة (custom_fields) إن وُجد وترحيل حقول «الإنتاج» إلى «بستانا»
DO $$
DECLARE
  r RECORD;
BEGIN
  IF to_regclass('public.custom_fields') IS NOT NULL THEN
    FOR r IN
      SELECT conname
      FROM pg_constraint
      WHERE conrelid = 'public.custom_fields'::regclass
        AND contype = 'c'
        AND (
          pg_get_constraintdef(oid) ILIKE '%applies_to_main_category%'
          OR pg_get_constraintdef(oid) ILIKE '%applies_to_sub_category%'
          OR pg_get_constraintdef(oid) ILIKE '%applies_to_movement_type%'
        )
    LOOP
      EXECUTE format('ALTER TABLE public.custom_fields DROP CONSTRAINT IF EXISTS %I', r.conname);
    END LOOP;

    UPDATE public.custom_fields
    SET applies_to_main_category = 'بستانا'
    WHERE applies_to_main_category = 'الإنتاج';

    ALTER TABLE public.custom_fields
      ADD CONSTRAINT custom_fields_applies_to_main_category_check
        CHECK (
          applies_to_main_category IS NULL
          OR applies_to_main_category IN ('الغير', 'الشحن', 'بستانا')
        ),
      ADD CONSTRAINT custom_fields_applies_to_sub_category_check
        CHECK (
          applies_to_sub_category IS NULL
          OR applies_to_sub_category IN (
            'تحميلات',
            'تصنيع',
            'التصدير',
            'التصنيع',
            'التعبئة',
            'التجفيد',
            'التحويل',
            'المشتريات',
            'المبيعات'
          )
        ),
      ADD CONSTRAINT custom_fields_applies_to_movement_type_check
        CHECK (
          applies_to_movement_type IS NULL
          OR applies_to_movement_type IN ('صرف', 'استلام', 'تحويل', 'عام')
        );
  END IF;
END $$;

-- 5. تحديث View متابعة أوامر الشغل (work_orders_summary) ليعتمد على «بستانا»
ALTER TABLE public.work_orders
  ADD COLUMN IF NOT EXISTS custom_data jsonb NOT NULL DEFAULT '{}'::jsonb;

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

GRANT SELECT ON public.work_orders_summary TO authenticated;

-- 6. تحديث دالة تقرير تفاعل الفريق لتحتسب قسم «بستانا»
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

-- 7. تحديث دالة تحليلات «موظف مخازن» لتحتسب قسم «بستانا»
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

NOTIFY pgrst, 'reload schema';
