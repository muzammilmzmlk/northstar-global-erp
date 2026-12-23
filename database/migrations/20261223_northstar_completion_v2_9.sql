-- Northstar ERP v2.9: safe first-company bootstrap, membership administration, and full source-document period locks.

-- Keep the public RPC invoker-safe; privileged bootstrap work is isolated in the private schema.
create or replace function private.create_company_workspace(
  p_name text,
  p_country_code text,
  p_currency_code text,
  p_base_currency_code text,
  p_vat_percentage numeric,
  p_tax_regime text,
  p_financial_year_start date
) returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_company_id uuid;
  v_currency text := upper(trim(coalesce(p_currency_code, 'AED')));
  v_base_currency text := upper(trim(coalesce(p_base_currency_code, 'AED')));
  v_country text := nullif(upper(trim(coalesce(p_country_code, ''))), '');
begin
  if v_uid is null then raise exception 'Authentication required'; end if;
  if nullif(trim(coalesce(p_name, '')), '') is null then raise exception 'Company name is required'; end if;
  if v_currency !~ '^[A-Z]{3}$' or v_base_currency !~ '^[A-Z]{3}$' then
    raise exception 'Currency codes must be 3-letter codes';
  end if;
  if v_country is not null and v_country !~ '^[A-Z]{2}$' then
    raise exception 'Country code must be a 2-letter ISO code';
  end if;
  if p_vat_percentage is null or p_vat_percentage < 0 or p_vat_percentage > 100 then
    raise exception 'VAT percentage must be between 0 and 100';
  end if;

  insert into public.companies(name,country_code,currency_code,base_currency_code,vat_percentage,tax_regime,financial_year_start)
  values(trim(p_name),v_country,v_currency,v_base_currency,p_vat_percentage,
    nullif(trim(coalesce(p_tax_regime,'')),''),p_financial_year_start)
  returning id into v_company_id;

  insert into public.company_users(company_id,user_id,role,is_active)
  values(v_company_id,v_uid,'owner',true);

  -- Every new workspace starts with one editable branch and a usable standard ledger.
  insert into public.branches(company_id,name,code,is_active)
  values(v_company_id,'Main Branch','MAIN',true);

  insert into public.chart_of_accounts
    (company_id,account_code,account_name,account_type,control_type,is_system,is_active,cash_flow_category)
  values
    (v_company_id,'1000','Cash on Hand','asset','cash',true,true,'cash_equivalent'),
    (v_company_id,'1010','Bank Accounts','asset','bank',true,true,'cash_equivalent'),
    (v_company_id,'1020','Card Clearing','asset','card_clearing',true,true,'cash_equivalent'),
    (v_company_id,'1100','Accounts Receivable','asset','receivable',true,true,'operating'),
    (v_company_id,'1200','Inventory','asset','inventory',true,true,'operating'),
    (v_company_id,'1300','Input VAT Recoverable','asset','input_vat',true,true,'operating'),
    (v_company_id,'1400','Prepaid Expenses','asset',null,true,true,'operating'),
    (v_company_id,'1500','Property, Plant and Equipment','asset','fixed_asset',true,true,'investing'),
    (v_company_id,'1590','Accumulated Depreciation','asset','contra_asset',true,true,'investing'),
    (v_company_id,'2000','Accounts Payable','liability','payable',true,true,'operating'),
    (v_company_id,'2100','Output VAT Payable','liability','output_vat',true,true,'operating'),
    (v_company_id,'2200','Accrued Expenses','liability',null,true,true,'operating'),
    (v_company_id,'2300','Staff Payable','liability',null,true,true,'operating'),
    (v_company_id,'2400','Bank Loans','liability','loan',true,true,'financing'),
    (v_company_id,'3000','Owner Capital','equity',null,true,true,'financing'),
    (v_company_id,'3100','Retained Earnings','equity',null,true,true,'financing'),
    (v_company_id,'4000','Sales Revenue','income',null,true,true,'operating'),
    (v_company_id,'4100','Stock Count Gain','income',null,true,true,'operating'),
    (v_company_id,'4200','Sales Returns and Allowances','income','contra_income',true,true,'operating'),
    (v_company_id,'5000','Cost of Goods Sold','expense',null,true,true,'operating'),
    (v_company_id,'5100','Stock Count Loss','expense',null,true,true,'operating'),
    (v_company_id,'6000','Salaries Expense','expense',null,true,true,'operating'),
    (v_company_id,'6100','Rent Expense','expense',null,true,true,'operating'),
    (v_company_id,'6200','Utilities Expense','expense',null,true,true,'operating'),
    (v_company_id,'6300','Bank Charges','expense',null,true,true,'operating'),
    (v_company_id,'6400','Depreciation Expense','expense',null,true,true,'non_cash'),
    (v_company_id,'6500','Other Operating Expenses','expense',null,true,true,'operating'),
    (v_company_id,'6600','Repairs and Maintenance','expense',null,true,true,'operating');

  if p_financial_year_start is not null then
    insert into public.accounting_periods(company_id,name,start_date,end_date,status)
    values(v_company_id,'FY '||extract(year from p_financial_year_start)::integer,
      p_financial_year_start,(p_financial_year_start + interval '1 year' - interval '1 day')::date,'open');
  end if;

  return v_company_id;
end;
$function$;

revoke all on function private.create_company_workspace(text,text,text,text,numeric,text,date) from public, anon;
grant usage on schema private to authenticated;
grant execute on function private.create_company_workspace(text,text,text,text,numeric,text,date) to authenticated;

create or replace function public.create_company_workspace(
  p_name text,
  p_country_code text default null,
  p_currency_code text default 'AED',
  p_base_currency_code text default 'AED',
  p_vat_percentage numeric default 5,
  p_tax_regime text default null,
  p_financial_year_start date default null
) returns uuid
language sql
security invoker
set search_path = ''
as $function$
  select private.create_company_workspace($1,$2,$3,$4,$5,$6,$7);
$function$;
revoke all on function public.create_company_workspace(text,text,text,text,numeric,text,date) from public, anon;
grant execute on function public.create_company_workspace(text,text,text,text,numeric,text,date) to authenticated;

-- Secure member and branch-access administration. The public RPC is invoker; private helper enforces admin authority.
create or replace function private.manage_company_member(
  p_company_id uuid,
  p_email text,
  p_role text,
  p_is_active boolean,
  p_branch_ids uuid[]
) returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := auth.uid();
  v_actor_role text;
  v_target uuid;
  v_existing_role text;
  v_membership_id uuid;
  v_branches uuid[] := coalesce(p_branch_ids,'{}'::uuid[]);
begin
  if v_actor is null then raise exception 'Authentication required'; end if;
  select role into v_actor_role from public.company_users
    where company_id=p_company_id and user_id=v_actor and is_active;
  if v_actor_role is null or v_actor_role not in ('owner','admin') then raise exception 'Only company owners and admins can manage members'; end if;
  if p_role is null or p_role not in ('owner','admin','main_manager','branch_manager','branch_staff','accountant') then
    raise exception 'Invalid company role';
  end if;
  if p_role='owner' and v_actor_role<>'owner' then raise exception 'Only an owner can assign the owner role'; end if;
  if nullif(trim(coalesce(p_email,'')),'') is null then raise exception 'User email is required'; end if;

  select u.id into v_target from auth.users u
    where lower(u.email)=lower(trim(p_email)) and u.deleted_at is null;
  if v_target is null then raise exception 'No registered account was found for this email. The user must register first.'; end if;

  select role into v_existing_role from public.company_users
    where company_id=p_company_id and user_id=v_target;

  if v_existing_role='owner' and (p_role<>'owner' or not p_is_active) and not exists(
    select 1 from public.company_users cu
    where cu.company_id=p_company_id and cu.role='owner' and cu.is_active and cu.user_id<>v_target
  ) then raise exception 'The company must retain at least one active owner'; end if;

  if p_role in ('main_manager','branch_manager','branch_staff','accountant') and cardinality(v_branches)=0 then
    raise exception 'Select at least one branch for this role';
  end if;
  if exists(
    select 1 from unnest(v_branches) x(branch_id)
    left join public.branches b on b.id=x.branch_id and b.company_id=p_company_id and b.is_active
    where b.id is null
  ) then raise exception 'One or more selected branches are invalid or inactive'; end if;

  insert into public.company_users(company_id,user_id,role,is_active)
  values(p_company_id,v_target,p_role,coalesce(p_is_active,true))
  on conflict(company_id,user_id) do update set role=excluded.role,is_active=excluded.is_active
  returning id into v_membership_id;

  delete from public.branch_access where company_id=p_company_id and user_id=v_target;
  if coalesce(p_is_active,true) and p_role not in ('owner','admin') then
    insert into public.branch_access(company_id,branch_id,user_id,granted_by)
    select p_company_id,x.branch_id,v_target,v_actor from unnest(v_branches) x(branch_id)
    on conflict(branch_id,user_id) do update set company_id=excluded.company_id,granted_by=excluded.granted_by;
  end if;

  insert into public.audit_logs(company_id,actor_user_id,action,table_name,record_id,details)
  values(p_company_id,v_actor,'manage_company_member','company_users',v_membership_id,
    jsonb_build_object('user_id',v_target,'role',p_role,'is_active',coalesce(p_is_active,true),'branch_ids',v_branches));
  return v_membership_id;
end;
$function$;
revoke all on function private.manage_company_member(uuid,text,text,boolean,uuid[]) from public, anon;
grant execute on function private.manage_company_member(uuid,text,text,boolean,uuid[]) to authenticated;

create or replace function public.manage_company_member(
  p_company_id uuid,
  p_email text,
  p_role text,
  p_is_active boolean default true,
  p_branch_ids uuid[] default '{}'::uuid[]
) returns uuid
language sql
security invoker
set search_path = ''
as $function$
  select private.manage_company_member($1,$2,$3,$4,$5);
$function$;
revoke all on function public.manage_company_member(uuid,text,text,boolean,uuid[]) from public, anon;
grant execute on function public.manage_company_member(uuid,text,text,boolean,uuid[]) to authenticated;

-- Enforce financial-period locks on all operational source documents, not only journal vouchers.
create or replace function private.guard_source_document_period()
returns trigger
language plpgsql
set search_path = ''
as $function$
declare
  v_company uuid;
  v_date date;
  v_old_company uuid;
  v_old_date date;
begin
  if tg_op <> 'INSERT' then
    v_old_company := old.company_id;
    if tg_table_name='purchases' then v_old_date:=old.purchase_date;
    elsif tg_table_name='sales' then v_old_date:=old.sale_date;
    elsif tg_table_name in ('purchase_returns','sales_returns') then v_old_date:=old.return_date;
    elsif tg_table_name='stock_transfers' then v_old_date:=old.transfer_date;
    elsif tg_table_name='stock_counts' then v_old_date:=old.count_month;
    end if;
    if exists(select 1 from public.accounting_periods p where p.company_id=v_old_company and p.status='closed' and v_old_date between p.start_date and p.end_date) then
      raise exception 'This source document belongs to a closed financial period and cannot be changed or deleted.';
    end if;
  end if;
  if tg_op <> 'DELETE' then
    v_company:=new.company_id;
    if tg_table_name='purchases' then v_date:=new.purchase_date;
    elsif tg_table_name='sales' then v_date:=new.sale_date;
    elsif tg_table_name in ('purchase_returns','sales_returns') then v_date:=new.return_date;
    elsif tg_table_name='stock_transfers' then v_date:=new.transfer_date;
    elsif tg_table_name='stock_counts' then v_date:=new.count_month;
    end if;
    if exists(select 1 from public.accounting_periods p where p.company_id=v_company and p.status='closed' and v_date between p.start_date and p.end_date) then
      raise exception 'Cannot create or move a source document into a closed financial period.';
    end if;
    return new;
  end if;
  return old;
end;
$function$;

revoke all on function private.guard_source_document_period() from public, anon, authenticated;

drop trigger if exists trg_period_guard_purchases on public.purchases;
create trigger trg_period_guard_purchases before insert or update or delete on public.purchases
for each row execute function private.guard_source_document_period();
drop trigger if exists trg_period_guard_sales on public.sales;
create trigger trg_period_guard_sales before insert or update or delete on public.sales
for each row execute function private.guard_source_document_period();
drop trigger if exists trg_period_guard_purchase_returns on public.purchase_returns;
create trigger trg_period_guard_purchase_returns before insert or update or delete on public.purchase_returns
for each row execute function private.guard_source_document_period();
drop trigger if exists trg_period_guard_sales_returns on public.sales_returns;
create trigger trg_period_guard_sales_returns before insert or update or delete on public.sales_returns
for each row execute function private.guard_source_document_period();
drop trigger if exists trg_period_guard_stock_transfers on public.stock_transfers;
create trigger trg_period_guard_stock_transfers before insert or update or delete on public.stock_transfers
for each row execute function private.guard_source_document_period();
drop trigger if exists trg_period_guard_stock_counts on public.stock_counts;
create trigger trg_period_guard_stock_counts before insert or update or delete on public.stock_counts
for each row execute function private.guard_source_document_period();
