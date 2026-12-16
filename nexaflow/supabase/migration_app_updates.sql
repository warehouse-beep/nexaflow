-- ============================================================================
-- نظام التحديث التلقائي للتطبيق (GitHub Actions -> Supabase -> كل المستخدمين)
-- نفّذ هذا الملف مرة واحدة في Supabase SQL Editor
-- ============================================================================

-- 1. جدول إصدارات التطبيق
CREATE TABLE IF NOT EXISTS public.app_releases (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  version_name text NOT NULL,
  build_number integer NOT NULL CHECK (build_number > 0),
  apk_url text NOT NULL DEFAULT '',
  windows_url text NOT NULL DEFAULT '',
  web_url text NOT NULL DEFAULT '',
  release_notes text NOT NULL DEFAULT '',
  is_mandatory boolean NOT NULL DEFAULT false,
  published_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.app_releases
  ADD COLUMN IF NOT EXISTS windows_url text NOT NULL DEFAULT '';

CREATE INDEX IF NOT EXISTS idx_app_releases_build_number
  ON public.app_releases (build_number DESC, published_at DESC);

ALTER TABLE public.app_releases ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "app_releases_select_active" ON public.app_releases;
CREATE POLICY "app_releases_select_active"
  ON public.app_releases
  FOR SELECT
  TO authenticated
  USING (public.is_active_user());

DROP POLICY IF EXISTS "app_releases_admin_manage" ON public.app_releases;
CREATE POLICY "app_releases_admin_manage"
  ON public.app_releases
  FOR ALL
  TO authenticated
  USING (public.has_role(ARRAY['admin']))
  WITH CHECK (public.has_role(ARRAY['admin']));

GRANT SELECT, INSERT, UPDATE, DELETE ON public.app_releases TO authenticated;
GRANT ALL ON public.app_releases TO service_role;
GRANT ALL ON public.app_releases TO postgres;

-- تفعيل الإشعار اللحظي عند صدور تحديث جديد
DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.app_releases;
EXCEPTION
  WHEN duplicate_object THEN NULL;
END $$;

-- 2. حاوية التخزين العامة لملف التحديث (Android APK)
INSERT INTO storage.buckets (id, name, public)
VALUES ('app_releases', 'app_releases', true)
ON CONFLICT (id) DO UPDATE SET public = true;

DROP POLICY IF EXISTS "app_releases_bucket_public_read" ON storage.objects;
CREATE POLICY "app_releases_bucket_public_read"
  ON storage.objects
  FOR SELECT
  TO public
  USING (bucket_id = 'app_releases');

DROP POLICY IF EXISTS "app_releases_bucket_admin_write" ON storage.objects;
CREATE POLICY "app_releases_bucket_admin_write"
  ON storage.objects
  FOR INSERT
  TO authenticated
  WITH CHECK (
    bucket_id = 'app_releases'
    AND public.has_role(ARRAY['admin'])
  );

DROP POLICY IF EXISTS "app_releases_bucket_admin_update" ON storage.objects;
CREATE POLICY "app_releases_bucket_admin_update"
  ON storage.objects
  FOR UPDATE
  TO authenticated
  USING (
    bucket_id = 'app_releases'
    AND public.has_role(ARRAY['admin'])
  );

NOTIFY pgrst, 'reload schema';
