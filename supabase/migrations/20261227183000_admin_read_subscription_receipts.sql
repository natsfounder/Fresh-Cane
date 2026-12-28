-- Migration: 20261227183000_admin_read_subscription_receipts.sql
-- Description:
--   Allows active Store Admins (public.is_super_admin() = true) to READ
--   monthly software payment receipts entered by Master SuperAdmin.
--   INSERT, UPDATE, and DELETE remain strictly restricted to Master SuperAdmin.
--   Run this on STAGING only until ready for Production.

DROP POLICY IF EXISTS sub_payments_admin_select ON public.software_subscription_payments;
CREATE POLICY sub_payments_admin_select
    ON public.software_subscription_payments
    FOR SELECT
    TO authenticated
    USING (public.is_super_admin());
