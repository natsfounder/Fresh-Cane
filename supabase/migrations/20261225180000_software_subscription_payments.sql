-- Migration: 20261225180000_software_subscription_payments.sql
-- Description:
--   Stores formal monthly software payment receipts managed exclusively by the
--   Master SuperAdmin (is_master_superadmin = true).
--   Completely isolated from Store Admin, Cashier, Server, and POS billing tables.

-- 1. Helper function to verify caller is an active Master SuperAdmin
CREATE OR REPLACE FUNCTION public.is_master_superadmin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.user_profiles
        WHERE id = auth.uid()
          AND is_active = true
          AND COALESCE(is_master_superadmin, false) = true
    );
$$;

REVOKE ALL ON FUNCTION public.is_master_superadmin() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_master_superadmin() TO authenticated;

-- 2. Monthly subscription payment receipts table
CREATE TABLE IF NOT EXISTS public.software_subscription_payments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    receipt_number VARCHAR(40) NOT NULL UNIQUE,
    payment_date DATE NOT NULL,
    payment_day VARCHAR(15) NOT NULL,
    payment_time VARCHAR(20) NOT NULL,
    paid_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    billing_month SMALLINT NOT NULL CHECK (billing_month BETWEEN 1 AND 12),
    billing_year SMALLINT NOT NULL CHECK (billing_year BETWEEN 2020 AND 2100),
    sender_name VARCHAR(120) NOT NULL,
    receiver_name VARCHAR(120) NOT NULL,
    amount NUMERIC(12, 2) NOT NULL CHECK (amount > 0),
    payment_method VARCHAR(30) NOT NULL CHECK (payment_method IN ('upi', 'bank_transfer', 'cash', 'card', 'cheque')),
    reference_number VARCHAR(100) NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'paid' CHECK (status IN ('paid', 'partial', 'pending')),
    notes TEXT NULL,
    created_by UUID NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_sub_payments_year_month
    ON public.software_subscription_payments (billing_year DESC, billing_month DESC, paid_at DESC);

CREATE INDEX IF NOT EXISTS idx_sub_payments_paid_at
    ON public.software_subscription_payments (paid_at DESC);

-- 3. Auto-generate receipt_number (e.g., SUB-202612-001) on insert if omitted
CREATE OR REPLACE FUNCTION public.generate_subscription_receipt_number()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_prefix TEXT;
    v_next_seq INTEGER;
BEGIN
    IF NEW.receipt_number IS NULL OR btrim(NEW.receipt_number) = '' THEN
        v_prefix := 'SUB-' || NEW.billing_year::TEXT || lpad(NEW.billing_month::TEXT, 2, '0') || '-';
        -- Serialize concurrent inserts for the same billing month prefix
        PERFORM pg_advisory_xact_lock(hashtext(v_prefix));

        SELECT COALESCE(
            MAX(
                CASE
                    WHEN receipt_number ~ ('^' || v_prefix || '[0-9]+$')
                    THEN substring(receipt_number FROM char_length(v_prefix) + 1)::INTEGER
                    ELSE 0
                END
            ),
            0
        ) + 1
        INTO v_next_seq
        FROM public.software_subscription_payments
        WHERE receipt_number LIKE v_prefix || '%';

        NEW.receipt_number := v_prefix || lpad(v_next_seq::TEXT, 3, '0');
    END IF;

    NEW.updated_at := now();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sub_payments_receipt_number ON public.software_subscription_payments;
CREATE TRIGGER trg_sub_payments_receipt_number
    BEFORE INSERT ON public.software_subscription_payments
    FOR EACH ROW
    EXECUTE FUNCTION public.generate_subscription_receipt_number();

-- 4. Keep updated_at current on updates
CREATE OR REPLACE FUNCTION public.touch_subscription_payment_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at := now();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sub_payments_updated_at ON public.software_subscription_payments;
CREATE TRIGGER trg_sub_payments_updated_at
    BEFORE UPDATE ON public.software_subscription_payments
    FOR EACH ROW
    EXECUTE FUNCTION public.touch_subscription_payment_updated_at();

-- 5. Strict Row Level Security: Master SuperAdmin ONLY
ALTER TABLE public.software_subscription_payments ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.software_subscription_payments FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.software_subscription_payments TO authenticated;

DROP POLICY IF EXISTS sub_payments_master_select ON public.software_subscription_payments;
CREATE POLICY sub_payments_master_select
    ON public.software_subscription_payments
    FOR SELECT
    TO authenticated
    USING (public.is_master_superadmin());

DROP POLICY IF EXISTS sub_payments_master_insert ON public.software_subscription_payments;
CREATE POLICY sub_payments_master_insert
    ON public.software_subscription_payments
    FOR INSERT
    TO authenticated
    WITH CHECK (public.is_master_superadmin());

DROP POLICY IF EXISTS sub_payments_master_update ON public.software_subscription_payments;
CREATE POLICY sub_payments_master_update
    ON public.software_subscription_payments
    FOR UPDATE
    TO authenticated
    USING (public.is_master_superadmin())
    WITH CHECK (public.is_master_superadmin());

DROP POLICY IF EXISTS sub_payments_master_delete ON public.software_subscription_payments;
CREATE POLICY sub_payments_master_delete
    ON public.software_subscription_payments
    FOR DELETE
    TO authenticated
    USING (public.is_master_superadmin());
