-- ============================================================================
-- نظام إدارة عمليات المخازن - Supabase PostgreSQL Schema
-- المجاني 100% (PostgreSQL + Auth + Realtime + Storage + RLS)
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ============================================================================
-- 1. جدول الملفات الشخصية للموظفين (profiles)
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name text NOT NULL CHECK (char_length(trim(full_name)) >= 2),
  employee_code text UNIQUE NOT NULL CHECK (char_length(trim(employee_code)) >= 2),
  role text NOT NULL DEFAULT 'worker' CHECK (role IN ('admin', 'supervisor', 'shipping', 'worker')),
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

COMMENT ON TABLE public.profiles IS 'ملفات الموظفين وصلاحياتهم المرتبطة بحسابات Auth';

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_full_name text;
  v_employee_code text;
  v_role text;
BEGIN
  v_full_name := COALESCE(
    NULLIF(trim(new.raw_user_meta_data->>'full_name'), ''),
    split_part(COALESCE(new.email, 'موظف'), '@', 1)
  );

  v_employee_code := COALESCE(
    NULLIF(trim(new.raw_user_meta_data->>'employee_code'), ''),
    'EMP-' || upper(substr(new.id::text, 1, 8))
  );

  v_role := COALESCE(NULLIF(trim(new.raw_user_meta_data->>'role'), ''), 'worker');
  IF v_role NOT IN ('admin', 'supervisor', 'shipping', 'worker') THEN
    v_role := 'worker';
  END IF;

  INSERT INTO public.profiles (id, full_name, employee_code, role, is_active)
  VALUES (new.id, v_full_name, v_employee_code, v_role, true)
  ON CONFLICT (id) DO NOTHING;

  RETURN new;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_new_user();

-- ============================================================================
-- 2. جدول دليل الأصناف (items)
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sku_barcode text UNIQUE NOT NULL CHECK (char_length(trim(sku_barcode)) >= 1),
  name text NOT NULL CHECK (char_length(trim(name)) >= 2),
  default_unit text NOT NULL CHECK (char_length(trim(default_unit)) >= 1),
  created_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_items_sku_barcode ON public.items (sku_barcode);
CREATE INDEX IF NOT EXISTS idx_items_name ON public.items (name);

-- ============================================================================
-- 3. جدول أوامر الشغل (work_orders)
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.work_orders (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_number text UNIQUE NOT NULL CHECK (char_length(trim(order_number)) >= 1),
  client_name text NOT NULL CHECK (char_length(trim(client_name)) >= 2),
  target_item_id uuid NOT NULL REFERENCES public.items(id) ON DELETE RESTRICT,
  target_quantity numeric(12,2) NOT NULL CHECK (target_quantity > 0),
  unit text NOT NULL CHECK (char_length(trim(unit)) >= 1),
  status text NOT NULL DEFAULT 'pending' CHECK (
    status IN ('pending', 'in_progress', 'ready_for_export', 'exported')
  ),
  notes text,
  created_by uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_work_orders_status ON public.work_orders (status);
CREATE INDEX IF NOT EXISTS idx_work_orders_created_at ON public.work_orders (created_at DESC);

CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_work_orders_updated_at ON public.work_orders;
CREATE TRIGGER trg_work_orders_updated_at
  BEFORE UPDATE ON public.work_orders
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- ============================================================================
-- 4. جدول سجل الحركات اليومية (warehouse_logs) - سجل غير قابل للحذف
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.warehouse_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  main_category text NOT NULL CHECK (main_category IN ('الغير', 'الشحن', 'بستانا')),
  sub_category text NOT NULL CHECK (
    sub_category IN ('تحميلات', 'تصنيع', 'التصدير', 'التصنيع', 'التعبئة', 'التجفيد', 'التحويل', 'المشتريات', 'المبيعات')
  ),
  movement_type text NOT NULL CHECK (movement_type IN ('صرف', 'استلام', 'تحويل', 'عام')),
  work_order_id uuid REFERENCES public.work_orders(id) ON DELETE RESTRICT,
  item_id uuid NOT NULL REFERENCES public.items(id) ON DELETE RESTRICT,
  quantity numeric(12,2) NOT NULL CHECK (quantity > 0),
  unit text NOT NULL CHECK (char_length(trim(unit)) >= 1),
  batch_number text,
  reference_no text,
  from_warehouse text,
  to_warehouse text,
  notes text,
  image_url text,
  created_by uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT chk_warehouse_category_hierarchy CHECK (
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

  CONSTRAINT chk_work_order_applicable_categories CHECK (
    work_order_id IS NULL
    OR (main_category = 'بستانا' AND sub_category = 'التعبئة')
    OR (main_category = 'الشحن' AND sub_category = 'التصدير')
  )
);

CREATE INDEX IF NOT EXISTS idx_logs_created_at ON public.warehouse_logs (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_logs_categories ON public.warehouse_logs (main_category, sub_category, movement_type);
CREATE INDEX IF NOT EXISTS idx_logs_work_order_id ON public.warehouse_logs (work_order_id) WHERE work_order_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_logs_item_id ON public.warehouse_logs (item_id);

-- ============================================================================
-- 5. SQL View لمتابعة أوامر الشغل لحظياً (work_orders_summary)
-- ============================================================================
CREATE OR REPLACE VIEW public.work_orders_summary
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
  wo.created_by,
  p.full_name,
  wo.created_at,
  wo.updated_at;

-- ============================================================================
-- 6. دوال مساعدة للصلاحيات وتسجيل الدخول بكود الموظف
-- ============================================================================
CREATE OR REPLACE FUNCTION public.is_active_user()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.profiles
    WHERE id = auth.uid()
      AND is_active = true
  );
$$;

CREATE OR REPLACE FUNCTION public.has_role(allowed_roles text[])
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.profiles
    WHERE id = auth.uid()
      AND is_active = true
      AND role = ANY(allowed_roles)
  );
$$;

CREATE OR REPLACE FUNCTION public.resolve_email_by_employee_code(p_employee_code text)
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, auth
AS $$
  SELECT u.email
  FROM public.profiles p
  INNER JOIN auth.users u ON u.id = p.id
  WHERE lower(trim(p.employee_code)) = lower(trim(p_employee_code))
    AND p.is_active = true
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.resolve_email_by_employee_code(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.resolve_email_by_employee_code(text) TO anon, authenticated;

-- ============================================================================
-- 7. تفعيل وسياسات أمان الصفوف (Row Level Security - RLS)
-- ============================================================================
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.work_orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.warehouse_logs ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "profiles_select_active_or_self" ON public.profiles;
CREATE POLICY "profiles_select_active_or_self"
  ON public.profiles
  FOR SELECT
  TO authenticated
  USING (auth.uid() = id OR public.is_active_user());

DROP POLICY IF EXISTS "profiles_update_admin_only" ON public.profiles;
CREATE POLICY "profiles_update_admin_only"
  ON public.profiles
  FOR UPDATE
  TO authenticated
  USING (public.has_role(ARRAY['admin']))
  WITH CHECK (public.has_role(ARRAY['admin']));

DROP POLICY IF EXISTS "items_select_active_users" ON public.items;
CREATE POLICY "items_select_active_users"
  ON public.items
  FOR SELECT
  TO authenticated
  USING (public.is_active_user());

DROP POLICY IF EXISTS "items_insert_authorized" ON public.items;
CREATE POLICY "items_insert_authorized"
  ON public.items
  FOR INSERT
  TO authenticated
  WITH CHECK (
    public.has_role(ARRAY['admin', 'supervisor', 'shipping'])
    AND (created_by IS NULL OR created_by = auth.uid())
  );

DROP POLICY IF EXISTS "items_update_authorized" ON public.items;
CREATE POLICY "items_update_authorized"
  ON public.items
  FOR UPDATE
  TO authenticated
  USING (public.has_role(ARRAY['admin', 'supervisor', 'shipping']))
  WITH CHECK (public.has_role(ARRAY['admin', 'supervisor', 'shipping']));

DROP POLICY IF EXISTS "work_orders_select_active_users" ON public.work_orders;
CREATE POLICY "work_orders_select_active_users"
  ON public.work_orders
  FOR SELECT
  TO authenticated
  USING (public.is_active_user());

DROP POLICY IF EXISTS "work_orders_insert_authorized" ON public.work_orders;
CREATE POLICY "work_orders_insert_authorized"
  ON public.work_orders
  FOR INSERT
  TO authenticated
  WITH CHECK (
    public.has_role(ARRAY['admin', 'supervisor', 'shipping'])
    AND created_by = auth.uid()
  );

DROP POLICY IF EXISTS "work_orders_update_authorized" ON public.work_orders;
CREATE POLICY "work_orders_update_authorized"
  ON public.work_orders
  FOR UPDATE
  TO authenticated
  USING (public.has_role(ARRAY['admin', 'supervisor', 'shipping']))
  WITH CHECK (public.has_role(ARRAY['admin', 'supervisor', 'shipping']));

DROP POLICY IF EXISTS "warehouse_logs_select_active_users" ON public.warehouse_logs;
CREATE POLICY "warehouse_logs_select_active_users"
  ON public.warehouse_logs
  FOR SELECT
  TO authenticated
  USING (public.is_active_user());

DROP POLICY IF EXISTS "warehouse_logs_insert_active_users" ON public.warehouse_logs;
CREATE POLICY "warehouse_logs_insert_active_users"
  ON public.warehouse_logs
  FOR INSERT
  TO authenticated
  WITH CHECK (
    public.is_active_user()
    AND created_by = auth.uid()
  );

-- منح الصلاحيات الأساسية على مستوى الجداول والـ View والدوال
GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT SELECT ON public.profiles TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.items TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.work_orders TO authenticated;
GRANT SELECT, INSERT ON public.warehouse_logs TO authenticated;
GRANT SELECT ON public.work_orders_summary TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_active_user() TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_role(text[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.resolve_email_by_employee_code(text) TO anon, authenticated;

-- ============================================================================
-- 8. تفعيل البث اللحظي (Supabase Realtime)
-- ============================================================================
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'warehouse_logs'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.warehouse_logs;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'work_orders'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.work_orders;
  END IF;
END $$;

-- ============================================================================
-- 9. إنشاء Storage Bucket للصور المضغوطة (warehouse_images)
-- ============================================================================
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'warehouse_images',
  'warehouse_images',
  true,
  102400,
  ARRAY['image/jpeg', 'image/png', 'image/webp']
)
ON CONFLICT (id) DO UPDATE SET
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

DROP POLICY IF EXISTS "warehouse_images_select_active" ON storage.objects;
CREATE POLICY "warehouse_images_select_active"
  ON storage.objects
  FOR SELECT
  TO authenticated
  USING (bucket_id = 'warehouse_images' AND public.is_active_user());

DROP POLICY IF EXISTS "warehouse_images_insert_active" ON storage.objects;
CREATE POLICY "warehouse_images_insert_active"
  ON storage.objects
  FOR INSERT
  TO authenticated
  WITH CHECK (
    bucket_id = 'warehouse_images'
    AND public.is_active_user()
    AND (storage.foldername(name))[1] = auth.uid()::text
  );
