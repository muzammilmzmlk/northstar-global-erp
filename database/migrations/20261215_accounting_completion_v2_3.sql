-- Accounting completion v2.3: configurable cash-flow mapping and branch-safe journals.
-- Safe to re-run. The application uses Supabase RLS plus the existing finance/branch helpers.

ALTER TABLE public.chart_of_accounts
  ADD COLUMN IF NOT EXISTS cash_flow_category text;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chart_of_accounts_cash_flow_category_check'
  ) THEN
    ALTER TABLE public.chart_of_accounts
      ADD CONSTRAINT chart_of_accounts_cash_flow_category_check
      CHECK (cash_flow_category IS NULL OR cash_flow_category IN
        ('operating','investing','financing','non_cash','cash_equivalent'));
  END IF;
END $$;

UPDATE public.chart_of_accounts
SET cash_flow_category = CASE
  WHEN account_code IN ('1000','1010','1020') THEN 'cash_equivalent'
  WHEN account_code = '1500' THEN 'investing'
  WHEN account_code IN ('2400','3000','3100') THEN 'financing'
  WHEN account_type IN ('income','expense') OR account_code IN ('1100','1200','1300','2000','2100','2200','2300') THEN 'operating'
  ELSE 'non_cash'
END
WHERE cash_flow_category IS NULL;

CREATE OR REPLACE FUNCTION public.save_accounting_voucher(
  p_voucher jsonb,
  p_lines jsonb,
  p_voucher_id uuid DEFAULT NULL::uuid
)
RETURNS uuid
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
DECLARE
  v_id uuid;
  v_company_id uuid;
  v_payload_company_id uuid;
  v_status text;
  v_line jsonb;
  v_user uuid := (SELECT auth.uid());
  v_branch_id uuid;
BEGIN
  IF v_user IS NULL THEN RAISE EXCEPTION 'Authentication required.'; END IF;
  v_payload_company_id := (p_voucher->>'company_id')::uuid;
  v_branch_id := NULLIF(p_voucher->>'branch_id','')::uuid;

  IF v_payload_company_id IS NULL OR NOT private.can_manage_finance(v_payload_company_id) THEN
    RAISE EXCEPTION 'You do not have permission to manage this company accounting.';
  END IF;
  IF v_branch_id IS NOT NULL AND (
    NOT EXISTS (
      SELECT 1 FROM public.branches b
      WHERE b.id = v_branch_id AND b.company_id = v_payload_company_id AND b.is_active
    ) OR NOT private.can_access_branch(v_branch_id)
  ) THEN
    RAISE EXCEPTION 'You do not have access to the selected branch.';
  END IF;
  IF jsonb_typeof(p_lines) <> 'array' OR jsonb_array_length(p_lines) < 2 THEN
    RAISE EXCEPTION 'At least two accounting lines are required.';
  END IF;

  IF p_voucher_id IS NULL THEN
    v_company_id := v_payload_company_id;
    INSERT INTO public.accounting_vouchers(
      company_id,branch_id,voucher_type,voucher_number,voucher_date,reference_no,
      narration,status,currency_code,exchange_rate,base_currency_code,created_by
    ) VALUES (
      v_company_id,v_branch_id,p_voucher->>'voucher_type',p_voucher->>'voucher_number',
      COALESCE(NULLIF(p_voucher->>'voucher_date','')::date,current_date),
      p_voucher->>'reference_no',p_voucher->>'narration','draft',
      p_voucher->>'currency_code',COALESCE(NULLIF(p_voucher->>'exchange_rate','')::numeric,1),
      p_voucher->>'base_currency_code',v_user
    ) RETURNING id INTO v_id;
  ELSE
    PERFORM set_config('app.accounting_edit','on',true);
    SELECT id,company_id,status INTO v_id,v_company_id,v_status
    FROM public.accounting_vouchers WHERE id=p_voucher_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Voucher not found or access denied.'; END IF;
    IF v_company_id <> v_payload_company_id THEN RAISE EXCEPTION 'Voucher company cannot be changed.'; END IF;
    IF NOT private.can_manage_finance(v_company_id) THEN RAISE EXCEPTION 'Permission denied.'; END IF;

    UPDATE public.accounting_vouchers SET
      branch_id=v_branch_id,
      voucher_type=p_voucher->>'voucher_type',
      voucher_number=p_voucher->>'voucher_number',
      voucher_date=COALESCE(NULLIF(p_voucher->>'voucher_date','')::date,current_date),
      reference_no=p_voucher->>'reference_no',
      narration=p_voucher->>'narration',
      currency_code=p_voucher->>'currency_code',
      exchange_rate=COALESCE(NULLIF(p_voucher->>'exchange_rate','')::numeric,1),
      base_currency_code=p_voucher->>'base_currency_code'
    WHERE id=v_id;
    DELETE FROM public.accounting_voucher_lines WHERE voucher_id=v_id;
  END IF;

  FOR v_line IN SELECT value FROM jsonb_array_elements(p_lines) LOOP
    INSERT INTO public.accounting_voucher_lines(
      company_id,voucher_id,line_no,account_id,description,debit,credit,
      currency_debit,currency_credit,party_id,tax_code
    ) VALUES (
      v_company_id,v_id,COALESCE(NULLIF(v_line->>'line_no','')::integer,1),
      (v_line->>'account_id')::uuid,v_line->>'description',
      COALESCE(NULLIF(v_line->>'debit','')::numeric,0),
      COALESCE(NULLIF(v_line->>'credit','')::numeric,0),
      COALESCE(NULLIF(v_line->>'currency_debit','')::numeric,0),
      COALESCE(NULLIF(v_line->>'currency_credit','')::numeric,0),
      NULLIF(v_line->>'party_id','')::uuid,v_line->>'tax_code'
    );
  END LOOP;
  UPDATE public.accounting_vouchers
  SET status='posted',posted_at=now(),posted_by=v_user
  WHERE id=v_id;
  RETURN v_id;
END;
$function$;
