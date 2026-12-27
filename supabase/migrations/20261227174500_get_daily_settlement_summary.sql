-- Migration: 20261227174500_get_daily_settlement_summary.sql
-- Description:
--   100% READ-ONLY SQL functions to compute Daily and Monthly Settlement totals
--   directly in PostgreSQL using SUM(...), permanently eliminating Supabase's
--   1,000-row download limit. Never inserts, updates, or deletes any data.

-- 1. Daily Settlement Summary (Opening + Sales - Expenses = Closing)
CREATE OR REPLACE FUNCTION public.get_daily_settlement_summary(
    p_settlement_date DATE,
    p_start_of_day_utc TIMESTAMPTZ,
    p_end_of_day_utc TIMESTAMPTZ
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_prior RECORD;
    v_today_override RECORD;
    v_has_today_override BOOLEAN := false;
    v_accum_start TIMESTAMPTZ := NULL;

    v_opening_cash NUMERIC(14, 2) := 0.00;
    v_opening_upi NUMERIC(14, 2) := 0.00;
    v_opening_other NUMERIC(14, 2) := 0.00;

    v_prior_pay_cash NUMERIC(14, 2) := 0.00;
    v_prior_pay_upi NUMERIC(14, 2) := 0.00;
    v_prior_pay_other NUMERIC(14, 2) := 0.00;

    v_prior_exp_cash NUMERIC(14, 2) := 0.00;
    v_prior_exp_upi NUMERIC(14, 2) := 0.00;
    v_prior_exp_other NUMERIC(14, 2) := 0.00;

    v_sales_cash NUMERIC(14, 2) := 0.00;
    v_sales_upi NUMERIC(14, 2) := 0.00;
    v_sales_other NUMERIC(14, 2) := 0.00;

    v_exp_cash NUMERIC(14, 2) := 0.00;
    v_exp_upi NUMERIC(14, 2) := 0.00;
    v_exp_other NUMERIC(14, 2) := 0.00;
BEGIN
    -- Strict staff authentication guard
    IF auth.uid() IS NULL OR NOT public.is_staff() THEN
        RAISE EXCEPTION 'Unauthorized: staff access required.';
    END IF;

    -- 1. Lookup today's manual override (if any)
    SELECT * INTO v_today_override
    FROM public.daily_settlement_overrides
    WHERE settlement_date = p_settlement_date
    LIMIT 1;
    v_has_today_override := FOUND;

    -- 2. Lookup latest prior override baseline strictly before p_settlement_date
    SELECT * INTO v_prior
    FROM public.daily_settlement_overrides
    WHERE settlement_date < p_settlement_date
      AND (
          COALESCE(opening_cash, 0) > 0
          OR COALESCE(opening_upi, 0) > 0
          OR closing_cash IS NOT NULL
          OR closing_upi IS NOT NULL
      )
    ORDER BY settlement_date DESC
    LIMIT 1;

    IF FOUND THEN
        IF v_prior.closing_cash IS NOT NULL OR v_prior.closing_upi IS NOT NULL THEN
            v_opening_cash := COALESCE(v_prior.closing_cash, 0.00);
            v_opening_upi := COALESCE(v_prior.closing_upi, 0.00);
            v_accum_start := ((v_prior.settlement_date + 1)::timestamp AT TIME ZONE 'Asia/Kolkata');
        ELSE
            v_opening_cash := COALESCE(v_prior.opening_cash, 0.00);
            v_opening_upi := COALESCE(v_prior.opening_upi, 0.00);
            v_accum_start := (v_prior.settlement_date::timestamp AT TIME ZONE 'Asia/Kolkata');
        END IF;
    END IF;

    -- 3. Sum ALL prior completed payments (no 1,000-row limit)
    SELECT
        COALESCE(SUM(CASE WHEN lower(payment_method) = 'cash' THEN amount ELSE 0 END), 0),
        COALESCE(SUM(CASE WHEN lower(payment_method) = 'upi' THEN amount ELSE 0 END), 0),
        COALESCE(SUM(CASE WHEN lower(payment_method) NOT IN ('cash', 'upi') THEN amount ELSE 0 END), 0)
    INTO v_prior_pay_cash, v_prior_pay_upi, v_prior_pay_other
    FROM public.payments
    WHERE status = 'completed'
      AND created_at < p_start_of_day_utc
      AND (v_accum_start IS NULL OR created_at >= v_accum_start);

    -- 4. Sum ALL prior non-voided expenses (no 1,000-row limit)
    SELECT
        COALESCE(SUM(CASE WHEN lower(payment_method) = 'cash' THEN amount ELSE 0 END), 0),
        COALESCE(SUM(CASE WHEN lower(payment_method) = 'upi' THEN amount ELSE 0 END), 0),
        COALESCE(SUM(CASE WHEN lower(payment_method) NOT IN ('cash', 'upi') THEN amount ELSE 0 END), 0)
    INTO v_prior_exp_cash, v_prior_exp_upi, v_prior_exp_other
    FROM public.expense_transactions
    WHERE status <> 'voided'
      AND created_at < p_start_of_day_utc
      AND (v_accum_start IS NULL OR created_at >= v_accum_start);

    v_opening_cash := v_opening_cash + v_prior_pay_cash - v_prior_exp_cash;
    v_opening_upi := v_opening_upi + v_prior_pay_upi - v_prior_exp_upi;
    v_opening_other := v_opening_other + v_prior_pay_other - v_prior_exp_other;

    -- 5. Sum ALL completed payments for the target day
    SELECT
        COALESCE(SUM(CASE WHEN lower(payment_method) = 'cash' THEN amount ELSE 0 END), 0),
        COALESCE(SUM(CASE WHEN lower(payment_method) = 'upi' THEN amount ELSE 0 END), 0),
        COALESCE(SUM(CASE WHEN lower(payment_method) NOT IN ('cash', 'upi') THEN amount ELSE 0 END), 0)
    INTO v_sales_cash, v_sales_upi, v_sales_other
    FROM public.payments
    WHERE status = 'completed'
      AND created_at >= p_start_of_day_utc
      AND created_at < p_end_of_day_utc;

    -- 6. Sum ALL non-voided expenses for the target day
    SELECT
        COALESCE(SUM(CASE WHEN lower(payment_method) = 'cash' THEN amount ELSE 0 END), 0),
        COALESCE(SUM(CASE WHEN lower(payment_method) = 'upi' THEN amount ELSE 0 END), 0),
        COALESCE(SUM(CASE WHEN lower(payment_method) NOT IN ('cash', 'upi') THEN amount ELSE 0 END), 0)
    INTO v_exp_cash, v_exp_upi, v_exp_other
    FROM public.expense_transactions
    WHERE status <> 'voided'
      AND created_at >= p_start_of_day_utc
      AND created_at < p_end_of_day_utc;

    RETURN jsonb_build_object(
        'opening_cash', v_opening_cash,
        'opening_upi', v_opening_upi,
        'opening_other', v_opening_other,
        'sales_cash', v_sales_cash,
        'sales_upi', v_sales_upi,
        'sales_other', v_sales_other,
        'expenses_cash', v_exp_cash,
        'expenses_upi', v_exp_upi,
        'expenses_other', v_exp_other,
        'manual_opening_cash', CASE WHEN v_has_today_override THEN v_today_override.opening_cash ELSE NULL END,
        'manual_opening_upi', CASE WHEN v_has_today_override THEN v_today_override.opening_upi ELSE NULL END,
        'manual_closing_cash', CASE WHEN v_has_today_override THEN v_today_override.closing_cash ELSE NULL END,
        'manual_closing_upi', CASE WHEN v_has_today_override THEN v_today_override.closing_upi ELSE NULL END,
        'opening_reason', CASE WHEN v_has_today_override THEN v_today_override.opening_reason ELSE NULL END,
        'closing_reason', CASE WHEN v_has_today_override THEN v_today_override.closing_reason ELSE NULL END,
        'override_updated_by', CASE WHEN v_has_today_override THEN v_today_override.updated_by ELSE NULL END,
        'override_updated_at', CASE WHEN v_has_today_override THEN v_today_override.updated_at ELSE NULL END
    );
END;
$$;

REVOKE ALL ON FUNCTION public.get_daily_settlement_summary(DATE, TIMESTAMPTZ, TIMESTAMPTZ) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_daily_settlement_summary(DATE, TIMESTAMPTZ, TIMESTAMPTZ) TO authenticated;

-- 2. Monthly Settlement Summary (no 1,000-row limit)
CREATE OR REPLACE FUNCTION public.get_monthly_settlement_summary(
    p_month_start_utc TIMESTAMPTZ,
    p_month_end_utc TIMESTAMPTZ
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_result JSONB;
BEGIN
    IF auth.uid() IS NULL OR NOT public.is_staff() THEN
        RAISE EXCEPTION 'Unauthorized: staff access required.';
    END IF;

    WITH sales_by_day AS (
        SELECT
            (created_at AT TIME ZONE 'Asia/Kolkata')::date AS day_date,
            COALESCE(SUM(CASE WHEN lower(payment_method) = 'cash' THEN amount ELSE 0 END), 0) AS sales_cash,
            COALESCE(SUM(CASE WHEN lower(payment_method) = 'upi' THEN amount ELSE 0 END), 0) AS sales_upi,
            COALESCE(SUM(CASE WHEN lower(payment_method) NOT IN ('cash', 'upi') THEN amount ELSE 0 END), 0) AS sales_other
        FROM public.payments
        WHERE status = 'completed'
          AND created_at >= p_month_start_utc
          AND created_at < p_month_end_utc
        GROUP BY 1
    ),
    exp_by_day AS (
        SELECT
            (created_at AT TIME ZONE 'Asia/Kolkata')::date AS day_date,
            COALESCE(SUM(CASE WHEN lower(payment_method) = 'cash' THEN amount ELSE 0 END), 0) AS expenses_cash,
            COALESCE(SUM(CASE WHEN lower(payment_method) = 'upi' THEN amount ELSE 0 END), 0) AS expenses_upi,
            COALESCE(SUM(CASE WHEN lower(payment_method) NOT IN ('cash', 'upi') THEN amount ELSE 0 END), 0) AS expenses_other
        FROM public.expense_transactions
        WHERE status <> 'voided'
          AND created_at >= p_month_start_utc
          AND created_at < p_month_end_utc
        GROUP BY 1
    ),
    combined AS (
        SELECT
            COALESCE(s.day_date, e.day_date) AS day_date,
            COALESCE(s.sales_cash, 0) AS sales_cash,
            COALESCE(s.sales_upi, 0) AS sales_upi,
            COALESCE(s.sales_other, 0) AS sales_other,
            COALESCE(e.expenses_cash, 0) AS expenses_cash,
            COALESCE(e.expenses_upi, 0) AS expenses_upi,
            COALESCE(e.expenses_other, 0) AS expenses_other
        FROM sales_by_day s
        FULL OUTER JOIN exp_by_day e ON e.day_date = s.day_date
    )
    SELECT COALESCE(
        jsonb_agg(
            jsonb_build_object(
                'date', to_char(day_date, 'YYYY-MM-DD'),
                'sales_cash', sales_cash,
                'sales_upi', sales_upi,
                'sales_other', sales_other,
                'expenses_cash', expenses_cash,
                'expenses_upi', expenses_upi,
                'expenses_other', expenses_other
            ) ORDER BY day_date ASC
        ),
        '[]'::jsonb
    )
    INTO v_result
    FROM combined;

    RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.get_monthly_settlement_summary(TIMESTAMPTZ, TIMESTAMPTZ) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_monthly_settlement_summary(TIMESTAMPTZ, TIMESTAMPTZ) TO authenticated;
