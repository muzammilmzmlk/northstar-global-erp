-- Accounting v2.4: optional document VAT and purchase-return VAT inheritance.
-- Standard VAT uses the configured company rate (5% for the current company).
-- A document may explicitly use 0% VAT. Purchase returns inherit the original purchase VAT rate.

-- Keep the previous RPC overloads intact for backward compatibility.

CREATE OR REPLACE FUNCTION public.inventory_post_document_core(
  p_kind text,
  p_company_id uuid,
  p_branch_id uuid,
  p_reference text,
  p_doc_date date,
  p_lines jsonb,
  p_party_id uuid,
  p_reason text,
  p_vat_rate numeric,
  p_original_purchase_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_id uuid := gen_random_uuid();
  v_line jsonb;
  v_product uuid;
  v_qty numeric;
  v_amount numeric;
  v_stock numeric;
  v_subtotal numeric := 0;
  v_vat_rate numeric := 0;
  v_vat numeric := 0;
  v_total numeric := 0;
  v_original_supplier uuid;
  v_original_branch uuid;
  v_original_vat numeric;
  v_purchased_qty numeric;
  v_previously_returned numeric;
  v_current_returned numeric;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  IF NOT private.is_company_member(p_company_id) THEN RAISE EXCEPTION 'Not a company member'; END IF;
  IF NOT private.can_access_branch(p_branch_id) THEN RAISE EXCEPTION 'No access to selected branch'; END IF;
  IF p_kind NOT IN ('purchase','sale','purchase_return','opening') THEN RAISE EXCEPTION 'Unsupported document type'; END IF;
  IF jsonb_typeof(p_lines) <> 'array' OR jsonb_array_length(p_lines) = 0 THEN RAISE EXCEPTION 'At least one product line is required'; END IF;

  IF p_kind IN ('purchase','sale') THEN
    SELECT COALESCE(vat_percentage,5) INTO v_vat_rate FROM public.companies WHERE id=p_company_id;
    IF p_vat_rate IS NULL THEN RAISE EXCEPTION 'Select the VAT treatment for this document'; END IF;
    IF p_vat_rate NOT IN (0, v_vat_rate) THEN RAISE EXCEPTION 'VAT rate must be either 0%% or the configured company rate of %%%', v_vat_rate; END IF;
    v_vat_rate := p_vat_rate;
  ELSIF p_kind='purchase_return' THEN
    IF p_original_purchase_id IS NULL THEN RAISE EXCEPTION 'Select the original purchase invoice for this return'; END IF;
    SELECT supplier_id,branch_id,COALESCE(vat_rate,0)
      INTO v_original_supplier,v_original_branch,v_original_vat
    FROM public.purchases
    WHERE id=p_original_purchase_id AND company_id=p_company_id AND status='posted'
    FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Original purchase invoice not found or not posted'; END IF;
    IF v_original_supplier IS DISTINCT FROM p_party_id THEN RAISE EXCEPTION 'Return supplier must match the original purchase invoice'; END IF;
    IF v_original_branch IS DISTINCT FROM p_branch_id THEN RAISE EXCEPTION 'Return branch must match the original purchase invoice'; END IF;
    v_vat_rate := v_original_vat;
  ELSE
    v_vat_rate := 0;
  END IF;

  SELECT COALESCE(SUM((x->>'quantity')::numeric * (x->>'unit_amount')::numeric),0)
    INTO v_subtotal FROM jsonb_array_elements(p_lines) x;
  v_vat := ROUND(v_subtotal*v_vat_rate/100,2);
  v_total := v_subtotal+v_vat;

  IF p_kind='purchase' THEN
    INSERT INTO public.purchases(id,company_id,branch_id,supplier_id,reference_no,purchase_date,status,created_by,subtotal,vat_rate,vat_amount,total_amount)
    VALUES(v_id,p_company_id,p_branch_id,p_party_id,COALESCE(NULLIF(p_reference,''),'PUR-'||LEFT(v_id::text,8)),COALESCE(p_doc_date,current_date),'posted',v_uid,v_subtotal,v_vat_rate,v_vat,v_total);
  ELSIF p_kind='sale' THEN
    INSERT INTO public.sales(id,company_id,branch_id,customer_id,reference_no,sale_date,status,created_by,subtotal,vat_rate,vat_amount,total_amount)
    VALUES(v_id,p_company_id,p_branch_id,p_party_id,COALESCE(NULLIF(p_reference,''),'SAL-'||LEFT(v_id::text,8)),COALESCE(p_doc_date,current_date),'posted',v_uid,v_subtotal,v_vat_rate,v_vat,v_total);
  ELSIF p_kind='purchase_return' THEN
    INSERT INTO public.purchase_returns(id,company_id,branch_id,supplier_id,original_purchase_id,reference_no,return_date,reason,status,created_by,subtotal,vat_rate,vat_amount,total_amount)
    VALUES(v_id,p_company_id,p_branch_id,p_party_id,p_original_purchase_id,COALESCE(NULLIF(p_reference,''),'RET-'||LEFT(v_id::text,8)),COALESCE(p_doc_date,current_date),p_reason,'posted',v_uid,0,v_vat_rate,0,0);
  END IF;

  FOR v_line IN SELECT value FROM jsonb_array_elements(p_lines) LOOP
    v_product := (v_line->>'product_id')::uuid;
    v_qty := (v_line->>'quantity')::numeric;
    v_amount := COALESCE((v_line->>'unit_amount')::numeric,0);
    IF v_qty<=0 OR v_amount<0 THEN RAISE EXCEPTION 'Quantity must be positive and amount cannot be negative'; END IF;
    IF NOT EXISTS(SELECT 1 FROM public.products p WHERE p.id=v_product AND p.company_id=p_company_id AND p.is_active) THEN RAISE EXCEPTION 'Invalid or inactive product'; END IF;
    PERFORM pg_advisory_xact_lock(hashtextextended(p_branch_id::text||':'||v_product::text,0));
    SELECT COALESCE(SUM(sm.quantity_delta),0) INTO v_stock
      FROM public.stock_movements sm WHERE sm.company_id=p_company_id AND sm.branch_id=p_branch_id AND sm.product_id=v_product;
    IF p_kind IN ('sale','purchase_return') AND v_stock<v_qty THEN
      RAISE EXCEPTION 'Insufficient stock for product % (available %, requested %)',v_product,v_stock,v_qty;
    END IF;

    IF p_kind='purchase_return' THEN
      SELECT COALESCE(SUM(pl.quantity),0) INTO v_purchased_qty
      FROM public.purchase_lines pl WHERE pl.company_id=p_company_id AND pl.purchase_id=p_original_purchase_id AND pl.product_id=v_product;
      SELECT COALESCE(SUM(prl.quantity),0) INTO v_previously_returned
      FROM public.purchase_return_lines prl
      JOIN public.purchase_returns pr ON pr.id=prl.purchase_return_id
      WHERE pr.company_id=p_company_id AND pr.original_purchase_id=p_original_purchase_id AND pr.status='posted' AND pr.id<>v_id AND prl.product_id=v_product;
      SELECT COALESCE(SUM(prl.quantity),0) INTO v_current_returned
      FROM public.purchase_return_lines prl
      WHERE prl.purchase_return_id=v_id AND prl.product_id=v_product;
      IF v_current_returned+v_qty > v_purchased_qty-v_previously_returned THEN
        RAISE EXCEPTION 'Return quantity for product % exceeds the remaining quantity on the original purchase invoice',v_product;
      END IF;
    END IF;

    IF p_kind='purchase' THEN
      INSERT INTO public.purchase_lines(company_id,purchase_id,product_id,quantity,unit_amount) VALUES(p_company_id,v_id,v_product,v_qty,v_amount);
      INSERT INTO public.stock_movements(company_id,branch_id,product_id,movement_type,quantity_delta,unit_amount,source_table,source_id,created_by) VALUES(p_company_id,p_branch_id,v_product,'purchase',v_qty,v_amount,'purchases',v_id,v_uid);
      UPDATE public.products SET purchase_unit_amount=v_amount,default_unit_amount=v_amount,last_purchase_date=COALESCE(p_doc_date,current_date)
      WHERE id=v_product AND (last_purchase_date IS NULL OR COALESCE(p_doc_date,current_date)>=last_purchase_date);
    ELSIF p_kind='sale' THEN
      INSERT INTO public.sale_lines(company_id,sale_id,product_id,quantity,unit_amount) VALUES(p_company_id,v_id,v_product,v_qty,v_amount);
      INSERT INTO public.stock_movements(company_id,branch_id,product_id,movement_type,quantity_delta,unit_amount,source_table,source_id,created_by) VALUES(p_company_id,p_branch_id,v_product,'sale',-v_qty,v_amount,'sales',v_id,v_uid);
    ELSIF p_kind='purchase_return' THEN
      INSERT INTO public.purchase_return_lines(company_id,purchase_return_id,product_id,quantity,unit_amount) VALUES(p_company_id,v_id,v_product,v_qty,v_amount);
      INSERT INTO public.stock_movements(company_id,branch_id,product_id,movement_type,quantity_delta,unit_amount,source_table,source_id,created_by) VALUES(p_company_id,p_branch_id,v_product,'purchase_return',-v_qty,v_amount,'purchase_returns',v_id,v_uid);
    ELSE
      INSERT INTO public.stock_movements(company_id,branch_id,product_id,movement_type,quantity_delta,unit_amount,source_table,source_id,created_by) VALUES(p_company_id,p_branch_id,v_product,'opening',v_qty,v_amount,'opening_balance',v_id,v_uid);
    END IF;
  END LOOP;

  INSERT INTO public.audit_logs(company_id,actor_user_id,action,table_name,record_id,details)
  VALUES(p_company_id,v_uid,'post_'||p_kind,p_kind,v_id,jsonb_build_object('branch_id',p_branch_id,'reference',p_reference,'subtotal',v_subtotal,'vat_rate',v_vat_rate,'vat_amount',v_vat,'total_amount',v_total,'original_purchase_id',p_original_purchase_id));
  RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.inventory_post_document(
  p_kind text,
  p_company_id uuid,
  p_branch_id uuid,
  p_reference text,
  p_doc_date date,
  p_lines jsonb,
  p_party_id uuid,
  p_reason text,
  p_payment_method text,
  p_currency_code text,
  p_exchange_rate numeric,
  p_vat_rate numeric,
  p_original_purchase_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_id uuid;
  v_base_currency text;
  v_subtotal numeric;
  v_vat numeric;
  v_total numeric;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  IF NOT private.is_company_member(p_company_id) THEN RAISE EXCEPTION 'Not a company member'; END IF;
  IF p_payment_method NOT IN ('cash','card','bank','credit','other','unrecorded') THEN RAISE EXCEPTION 'Invalid payment method'; END IF;
  IF p_exchange_rate IS NULL OR p_exchange_rate<=0 THEN RAISE EXCEPTION 'Exchange rate must be greater than zero'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.accounting_currencies WHERE code=p_currency_code AND is_active) THEN RAISE EXCEPTION 'Unsupported transaction currency'; END IF;
  SELECT base_currency_code INTO v_base_currency FROM public.companies WHERE id=p_company_id;
  IF v_base_currency IS NULL THEN RAISE EXCEPTION 'Company not found'; END IF;

  v_id := public.inventory_post_document_core(p_kind,p_company_id,p_branch_id,p_reference,p_doc_date,p_lines,p_party_id,p_reason,p_vat_rate,p_original_purchase_id);

  IF p_kind='purchase' THEN
    SELECT subtotal,vat_amount,total_amount INTO v_subtotal,v_vat,v_total FROM public.purchases WHERE id=v_id;
    UPDATE public.purchases SET payment_method=p_payment_method,transaction_currency_code=p_currency_code,exchange_rate=p_exchange_rate,base_currency_code=v_base_currency,
      base_subtotal=ROUND(v_subtotal*p_exchange_rate,2),base_vat_amount=ROUND(v_vat*p_exchange_rate,2),base_total_amount=ROUND(v_total*p_exchange_rate,2)
    WHERE id=v_id AND company_id=p_company_id;
  ELSIF p_kind='sale' THEN
    SELECT subtotal,vat_amount,total_amount INTO v_subtotal,v_vat,v_total FROM public.sales WHERE id=v_id;
    UPDATE public.sales SET payment_method=p_payment_method,transaction_currency_code=p_currency_code,exchange_rate=p_exchange_rate,base_currency_code=v_base_currency,
      base_subtotal=ROUND(v_subtotal*p_exchange_rate,2),base_vat_amount=ROUND(v_vat*p_exchange_rate,2),base_total_amount=ROUND(v_total*p_exchange_rate,2)
    WHERE id=v_id AND company_id=p_company_id;
  ELSIF p_kind='purchase_return' THEN
    UPDATE public.purchase_returns SET transaction_currency_code=p_currency_code,exchange_rate=p_exchange_rate,base_currency_code=v_base_currency
    WHERE id=v_id AND company_id=p_company_id;
    PERFORM public.post_purchase_return_to_gl(p_company_id,p_branch_id,v_id,COALESCE(NULLIF(p_reference,''),'RET-'||LEFT(v_id::text,8)),COALESCE(p_doc_date,current_date),p_currency_code,p_exchange_rate,v_base_currency,p_party_id);
  END IF;

  UPDATE public.stock_movements SET transaction_currency_code=p_currency_code,exchange_rate=p_exchange_rate,base_currency_code=v_base_currency,base_unit_amount=ROUND(unit_amount*p_exchange_rate,4)
  WHERE company_id=p_company_id AND source_id=v_id AND source_table IN ('purchases','sales','purchase_returns','opening_balance');
  IF p_kind='purchase' THEN
    UPDATE public.products p SET purchase_unit_amount=ROUND(purchase_unit_amount*p_exchange_rate,4),default_unit_amount=ROUND(default_unit_amount*p_exchange_rate,4)
    WHERE p.company_id=p_company_id AND EXISTS(SELECT 1 FROM public.purchase_lines l WHERE l.purchase_id=v_id AND l.product_id=p.id);
  ELSIF p_kind='opening' THEN
    PERFORM public.post_opening_stock_to_gl(p_company_id,p_branch_id,v_id,COALESCE(NULLIF(p_reference,''),'OPEN-'||LEFT(v_id::text,8)),COALESCE(p_doc_date,current_date),p_currency_code,p_exchange_rate,v_base_currency);
  END IF;
  RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.post_purchase_return_to_gl(
  p_company_id uuid,
  p_branch_id uuid,
  p_return_id uuid,
  p_reference text,
  p_date date,
  p_currency text,
  p_rate numeric,
  p_base_currency text,
  p_supplier_id uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_subtotal numeric;
  v_vat_rate numeric;
  v_vat numeric;
  v_total numeric;
  v_voucher uuid := gen_random_uuid();
  v_ap uuid;
  v_inventory uuid;
  v_input_vat uuid;
  v_line integer := 1;
BEGIN
  SELECT COALESCE(SUM(quantity*unit_amount),0) INTO v_subtotal
  FROM public.purchase_return_lines WHERE company_id=p_company_id AND purchase_return_id=p_return_id;
  IF v_subtotal<=0 THEN RAISE EXCEPTION 'Purchase return amount must be greater than zero for accounting posting'; END IF;
  SELECT COALESCE(vat_rate,0) INTO v_vat_rate FROM public.purchase_returns WHERE id=p_return_id AND company_id=p_company_id;
  v_vat := ROUND(v_subtotal*v_vat_rate/100,2);
  v_total := v_subtotal+v_vat;
  SELECT id INTO v_ap FROM public.chart_of_accounts WHERE company_id=p_company_id AND account_code='2000' AND is_active;
  SELECT id INTO v_inventory FROM public.chart_of_accounts WHERE company_id=p_company_id AND account_code='1200' AND is_active;
  SELECT id INTO v_input_vat FROM public.chart_of_accounts WHERE company_id=p_company_id AND account_code='1300' AND is_active;
  IF v_ap IS NULL OR v_inventory IS NULL OR (v_vat>0 AND v_input_vat IS NULL) THEN RAISE EXCEPTION 'Purchase return accounting accounts are missing'; END IF;

  UPDATE public.purchase_returns SET subtotal=v_subtotal,vat_rate=v_vat_rate,vat_amount=v_vat,total_amount=v_total,
    base_subtotal=ROUND(v_subtotal*p_rate,2),base_vat_amount=ROUND(v_vat*p_rate,2),base_total_amount=ROUND(v_total*p_rate,2)
  WHERE id=p_return_id AND company_id=p_company_id;

  INSERT INTO public.accounting_vouchers(id,company_id,branch_id,voucher_type,voucher_number,voucher_date,reference_no,narration,status,currency_code,exchange_rate,base_currency_code,created_by)
  VALUES(v_voucher,p_company_id,p_branch_id,'debit_note','AUTO-RET-'||LEFT(p_return_id::text,8),p_date,p_reference,
    'Automatic supplier credit note from purchase return '||p_reference,'draft',p_currency,p_rate,p_base_currency,auth.uid());
  INSERT INTO public.accounting_voucher_lines(company_id,voucher_id,line_no,account_id,description,debit,credit,currency_debit,currency_credit,party_id)
  VALUES(p_company_id,v_voucher,v_line,v_ap, 'Supplier return / payable reduction',ROUND(v_total*p_rate,2),0,v_total,0,p_supplier_id);
  v_line := v_line+1;
  INSERT INTO public.accounting_voucher_lines(company_id,voucher_id,line_no,account_id,description,debit,credit,currency_debit,currency_credit)
  VALUES(p_company_id,v_voucher,v_line,v_inventory,'Inventory returned to supplier',0,ROUND(v_subtotal*p_rate,2),0,v_subtotal);
  IF v_vat>0 THEN
    INSERT INTO public.accounting_voucher_lines(company_id,voucher_id,line_no,account_id,description,debit,credit,currency_debit,currency_credit)
    VALUES(p_company_id,v_voucher,v_line+1,v_input_vat,'Input VAT reversal',0,ROUND(v_vat*p_rate,2),0,v_vat);
  END IF;
  UPDATE public.accounting_vouchers SET status='posted' WHERE id=v_voucher;
END;
$function$;

NOTIFY pgrst, 'reload schema';

-- Restrict callable functions to the intended authenticated RPC. Internal SECURITY DEFINER helpers are not exposed.
REVOKE ALL ON FUNCTION public.inventory_post_document(text,uuid,uuid,text,date,jsonb,uuid,text,text,text,numeric) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.inventory_post_document_core(text,uuid,uuid,text,date,jsonb,uuid,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.inventory_post_document_core(text,uuid,uuid,text,date,jsonb,uuid,text,numeric,uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.post_purchase_return_to_gl(uuid,uuid,uuid,text,date,text,numeric,text,uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.inventory_post_document(text,uuid,uuid,text,date,jsonb,uuid,text,text,text,numeric,numeric,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.inventory_post_document(text,uuid,uuid,text,date,jsonb,uuid,text,text,text,numeric,numeric,uuid) TO authenticated;
NOTIFY pgrst, 'reload schema';
