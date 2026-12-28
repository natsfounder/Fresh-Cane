-- Migration: 20261225190000_customized_festival_themes.sql
-- Description:
--   Adds festival theme selection to public.store_settings so Master SuperAdmin
--   can switch the app-wide theme (in-app colors, splash, login, and launcher icon).
--   Completely safe & non-destructive: defaults to 'default' (original Fresh Cane theme).

-- 1. Add active_theme column to store_settings
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'store_settings'
          AND column_name = 'active_theme'
    ) THEN
        ALTER TABLE public.store_settings
        ADD COLUMN active_theme VARCHAR(40) NOT NULL DEFAULT 'default';
    END IF;
END $$;

-- 2. Enforce valid festival theme keys via check constraint
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'chk_store_settings_active_theme'
    ) THEN
        ALTER TABLE public.store_settings
        ADD CONSTRAINT chk_store_settings_active_theme CHECK (
            active_theme IN (
                'default',
                'diwali',
                'pongal',
                'christmas',
                'new_year',
                'eid',
                'independence_day'
            )
        );
    END IF;
END $$;

-- 3. Public read RPC so Splash & Login screens show the active festival theme immediately
CREATE OR REPLACE FUNCTION public.get_active_app_theme()
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
    SELECT COALESCE(active_theme, 'default')
    FROM public.store_settings
    LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.get_active_app_theme() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_active_app_theme() TO anon, authenticated;

-- 4. Master SuperAdmin-only write RPC to switch the active festival theme
CREATE OR REPLACE FUNCTION public.set_active_app_theme(p_theme TEXT)
RETURNS TEXT
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_clean TEXT := lower(btrim(COALESCE(p_theme, 'default')));
    v_updated TEXT;
BEGIN
    IF NOT public.is_master_superadmin() THEN
        RAISE EXCEPTION 'Unauthorized: only Master SuperAdmin can change app themes.';
    END IF;

    IF v_clean NOT IN (
        'default',
        'diwali',
        'pongal',
        'christmas',
        'new_year',
        'eid',
        'independence_day'
    ) THEN
        RAISE EXCEPTION 'Invalid theme key: %', v_clean;
    END IF;

    UPDATE public.store_settings
    SET active_theme = v_clean,
        updated_at = now()
    WHERE id = '00000000-0000-0000-0000-000000000001'::uuid
    RETURNING active_theme INTO v_updated;

    IF v_updated IS NULL THEN
        UPDATE public.store_settings
        SET active_theme = v_clean,
            updated_at = now()
        RETURNING active_theme INTO v_updated;
    END IF;

    RETURN COALESCE(v_updated, v_clean);
END;
$$;

REVOKE ALL ON FUNCTION public.set_active_app_theme(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_active_app_theme(TEXT) TO authenticated;
