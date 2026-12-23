-- Northstar ERP Accounting v2.5
-- VAT201 preparation support, branch Emirate mapping, and IAS 7-oriented cash-flow classification.
-- Additive only: no existing purchase, sale, voucher, inventory or audit transaction is modified/deleted.

ALTER TABLE public.branches
  ADD COLUMN IF NOT EXISTS vat_emirate text;

ALTER TABLE public.branches
  DROP CONSTRAINT IF EXISTS branches_vat_emirate_check;
ALTER TABLE public.branches
  ADD CONSTRAINT branches_vat_emirate_check
  CHECK (vat_emirate IS NULL OR vat_emirate IN
    ('Abu Dhabi','Dubai','Sharjah','Ajman','Umm Al Quwain','Ras Al Khaimah','Fujairah'));

-- Map only unambiguous location values. Unknown locations remain unmapped for admin review.
UPDATE public.branches
SET vat_emirate = CASE
  WHEN upper(trim(coalesce(location,''))) IN ('ABU DHABI','ABU DHABI CITY') THEN 'Abu Dhabi'
  WHEN upper(trim(coalesce(location,'')))='DUBAI' THEN 'Dubai'
  WHEN upper(trim(coalesce(location,'')))='SHARJAH' THEN 'Sharjah'
  WHEN upper(trim(coalesce(location,'')))='AJMAN' THEN 'Ajman'
  WHEN upper(trim(coalesce(location,'')))='UMM AL QUWAIN' THEN 'Umm Al Quwain'
  WHEN upper(trim(coalesce(location,''))) IN ('RAS AL KHAIMAH','RAK') THEN 'Ras Al Khaimah'
  WHEN upper(trim(coalesce(location,'')))='FUJAIRAH' THEN 'Fujairah'
  ELSE vat_emirate
END
WHERE vat_emirate IS NULL;

-- Depreciation is a non-cash adjustment in the indirect cash-flow method.
UPDATE public.chart_of_accounts
SET cash_flow_category='non_cash'
WHERE account_code='6400'
  AND account_name ILIKE '%depreciation%'
  AND cash_flow_category IS DISTINCT FROM 'non_cash';

CREATE TABLE IF NOT EXISTS public.vat_return_adjustments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  period_start date NOT NULL,
  period_end date NOT NULL,
  box_code text NOT NULL CHECK (box_code IN ('1a','1b','1c','1d','1e','1f','1g','2','3','4','5','6','7','9','10')),
  emirate text CHECK (emirate IS NULL OR emirate IN
    ('Abu Dhabi','Dubai','Sharjah','Ajman','Umm Al Quwain','Ras Al Khaimah','Fujairah')),
  amount_aed numeric(18,2) NOT NULL DEFAULT 0,
  vat_aed numeric(18,2) NOT NULL DEFAULT 0,
  adjustment_aed numeric(18,2) NOT NULL DEFAULT 0,
  notes text NOT NULL DEFAULT '',
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL DEFAULT auth.uid(),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  branch_id uuid REFERENCES public.branches(id) ON DELETE SET NULL,
  CONSTRAINT vat_return_adjustments_period_check CHECK (period_end >= period_start)
);

-- Upgrade an installation where the v2.5 adjustment table was created before branch scoping.
ALTER TABLE public.vat_return_adjustments
  ADD COLUMN IF NOT EXISTS branch_id uuid REFERENCES public.branches(id) ON DELETE SET NULL;
ALTER TABLE public.vat_return_adjustments
  ALTER COLUMN created_by SET DEFAULT auth.uid();

CREATE INDEX IF NOT EXISTS idx_vat_return_adjustments_company_period
  ON public.vat_return_adjustments(company_id,period_start,period_end,box_code);

ALTER TABLE public.vat_return_adjustments ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS vat_return_adjustments_read ON public.vat_return_adjustments;
CREATE POLICY vat_return_adjustments_read ON public.vat_return_adjustments
  FOR SELECT TO authenticated
  USING (private.is_company_member(company_id) AND (branch_id IS NULL OR private.can_access_branch(branch_id)));

DROP POLICY IF EXISTS vat_return_adjustments_insert ON public.vat_return_adjustments;
CREATE POLICY vat_return_adjustments_insert ON public.vat_return_adjustments
  FOR INSERT TO authenticated
  WITH CHECK (private.can_manage_finance(company_id) AND (branch_id IS NULL OR private.can_access_branch(branch_id)));

DROP POLICY IF EXISTS vat_return_adjustments_update ON public.vat_return_adjustments;
CREATE POLICY vat_return_adjustments_update ON public.vat_return_adjustments
  FOR UPDATE TO authenticated
  USING (private.can_manage_finance(company_id) AND (branch_id IS NULL OR private.can_access_branch(branch_id)))
  WITH CHECK (private.can_manage_finance(company_id) AND (branch_id IS NULL OR private.can_access_branch(branch_id)));

DROP POLICY IF EXISTS vat_return_adjustments_delete ON public.vat_return_adjustments;
CREATE POLICY vat_return_adjustments_delete ON public.vat_return_adjustments
  FOR DELETE TO authenticated
  USING (private.can_manage_finance(company_id) AND (branch_id IS NULL OR private.can_access_branch(branch_id)));

GRANT SELECT,INSERT,UPDATE,DELETE ON public.vat_return_adjustments TO authenticated;

CREATE OR REPLACE FUNCTION public.touch_vat_return_adjustment_updated_at()
RETURNS trigger LANGUAGE plpgsql SET search_path TO '' AS $function$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_vat_return_adjustment_updated_at ON public.vat_return_adjustments;
CREATE TRIGGER trg_vat_return_adjustment_updated_at
BEFORE UPDATE ON public.vat_return_adjustments
FOR EACH ROW EXECUTE FUNCTION public.touch_vat_return_adjustment_updated_at();

CREATE OR REPLACE FUNCTION public.validate_vat_return_adjustment_scope()
RETURNS trigger LANGUAGE plpgsql SET search_path TO '' AS $function$
BEGIN
  IF NEW.branch_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.branches b
    WHERE b.id=NEW.branch_id AND b.company_id=NEW.company_id
  ) THEN
    RAISE EXCEPTION 'VAT return adjustment branch must belong to the selected company';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_validate_vat_return_adjustment_scope ON public.vat_return_adjustments;
CREATE TRIGGER trg_validate_vat_return_adjustment_scope
BEFORE INSERT OR UPDATE OF company_id,branch_id ON public.vat_return_adjustments
FOR EACH ROW EXECUTE FUNCTION public.validate_vat_return_adjustment_scope();

REVOKE ALL ON FUNCTION public.touch_vat_return_adjustment_updated_at() FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.validate_vat_return_adjustment_scope() FROM PUBLIC,anon,authenticated;

NOTIFY pgrst,'reload schema';

-- Keep VAT201 manual adjustment changes in the existing accounting audit trail.
CREATE OR REPLACE FUNCTION public.audit_vat_return_adjustment_change()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
DECLARE
  v_company_id uuid;
  v_record_id uuid;
  v_old jsonb;
  v_new jsonb;
BEGIN
  IF TG_OP='DELETE' THEN
    v_company_id:=OLD.company_id;
    v_record_id:=OLD.id;
    v_old:=to_jsonb(OLD);
    v_new:=NULL;
  ELSIF TG_OP='UPDATE' THEN
    v_company_id:=NEW.company_id;
    v_record_id:=NEW.id;
    v_old:=to_jsonb(OLD);
    v_new:=to_jsonb(NEW);
  ELSE
    v_company_id:=NEW.company_id;
    v_record_id:=NEW.id;
    v_old:=NULL;
    v_new:=to_jsonb(NEW);
  END IF;
  INSERT INTO public.accounting_audit_log(company_id,entity_table,record_id,action,old_data,new_data,changed_by)
  VALUES(v_company_id,'vat_return_adjustments',v_record_id,upper(TG_OP),v_old,v_new,auth.uid());
  IF TG_OP='DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_audit_vat_return_adjustment_change ON public.vat_return_adjustments;
CREATE TRIGGER trg_audit_vat_return_adjustment_change
AFTER INSERT OR UPDATE OR DELETE ON public.vat_return_adjustments
FOR EACH ROW EXECUTE FUNCTION public.audit_vat_return_adjustment_change();

REVOKE ALL ON FUNCTION public.audit_vat_return_adjustment_change() FROM PUBLIC,anon,authenticated;
