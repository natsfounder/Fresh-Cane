-- Migration: 20261225200000_payment_due_reminder.sql
-- Description:
--   Adds non-blocking Monthly Payment Due Date Reminder fields to public.store_settings.
--   Managed exclusively by Master SuperAdmin (is_master_superadmin = true) inside
--   SuperAdmin -> Monthly Payment. Displayed as a polite banner to store staff when enabled.

-- 1. Add reminder columns to store_settings
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'store_settings'
          AND column_name = 'is_due_reminder_enabled'
    ) THEN
        ALTER TABLE public.store_settings
        ADD COLUMN is_due_reminder_enabled BOOLEAN NOT NULL DEFAULT false;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'store_settings'
          AND column_name = 'due_bill_generated_date'
    ) THEN
        ALTER TABLE public.store_settings
        ADD COLUMN due_bill_generated_date DATE NULL;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'store_settings'
          AND column_name = 'due_last_date'
    ) THEN
        ALTER TABLE public.store_settings
        ADD COLUMN due_last_date DATE NULL;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'store_settings'
          AND column_name = 'due_amount'
    ) THEN
        ALTER TABLE public.store_settings
        ADD COLUMN due_amount NUMERIC(12, 2) NULL;
    END IF;
END $$;

-- 2. Public read RPC so Admin, Cashier, and Server can show the due reminder banner
CREATE OR REPLACE FUNCTION public.get_payment_due_reminder()
RETURNS JSONB
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
    SELECT COALESCE(
        (
            SELECT jsonb_build_object(
                'enabled', COALESCE(is_due_reminder_enabled, false),
                'bill_generated_date', due_bill_generated_date,
                'last_date', due_last_date,
                'amount', due_amount
            )
            FROM public.store_settings
            LIMIT 1
        ),
        jsonb_build_object(
            'enabled', false,
            'bill_generated_date', NULL,
            'last_date', NULL,
            'amount', NULL
        )
    );
$$;

REVOKE ALL ON FUNCTION public.get_payment_due_reminder() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_payment_due_reminder() TO anon, authenticated;

-- 3. Master SuperAdmin-only write RPC to update due date reminder settings
CREATE OR REPLACE FUNCTION public.set_payment_due_reminder(
    p_enabled BOOLEAN,
    p_bill_generated_date DATE DEFAULT NULL,
    p_last_date DATE DEFAULT NULL,
    p_amount NUMERIC DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_result JSONB;
BEGIN
    IF NOT public.is_master_superadmin() THEN
        RAISE EXCEPTION 'Unauthorized: only Master SuperAdmin can update due date reminders.';
    END IF;

    IF COALESCE(p_enabled, false) = true THEN
        IF p_bill_generated_date IS NULL OR p_last_date IS NULL THEN
            RAISE EXCEPTION 'Both bill generated date and last date are required when enabling the reminder.';
        END IF;
        IF p_last_date < p_bill_generated_date THEN
            RAISE EXCEPTION 'Last date cannot be earlier than the bill generated date.';
        END IF;
    END IF;

    IF p_amount IS NOT NULL AND p_amount < 0 THEN
        RAISE EXCEPTION 'Due amount cannot be negative.';
    END IF;

    UPDATE public.store_settings
    SET is_due_reminder_enabled = COALESCE(p_enabled, false),
        due_bill_generated_date = p_bill_generated_date,
        due_last_date = p_last_date,
        due_amount = p_amount,
        updated_at = now()
    WHERE id = '00000000-0000-0000-0000-000000000001'::uuid
    RETURNING jsonb_build_object(
        'enabled', is_due_reminder_enabled,
        'bill_generated_date', due_bill_generated_date,
        'last_date', due_last_date,
        'amount', due_amount
    ) INTO v_result;

    IF v_result IS NULL THEN
        UPDATE public.store_settings
        SET is_due_reminder_enabled = COALESCE(p_enabled, false),
            due_bill_generated_date = p_bill_generated_date,
            due_last_date = p_last_date,
            due_amount = p_amount,
            updated_at = now()
        RETURNING jsonb_build_object(
            'enabled', is_due_reminder_enabled,
            'bill_generated_date', due_bill_generated_date,
            'last_date', due_last_date,
            'amount', due_amount
        ) INTO v_result;
    END IF;

    RETURN COALESCE(
        v_result,
        jsonb_build_object(
            'enabled', COALESCE(p_enabled, false),
            'bill_generated_date', p_bill_generated_date,
            'last_date', p_last_date,
            'amount', p_amount
        )
    );
END;
$$;

REVOKE ALL ON FUNCTION public.set_payment_due_reminder(BOOLEAN, DATE, DATE, NUMERIC) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_payment_due_reminder(BOOLEAN, DATE, DATE, NUMERIC) TO authenticated;
