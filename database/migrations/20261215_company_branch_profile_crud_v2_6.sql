-- v2.6: Company and branch profile create/edit controls. Existing company/branch data is preserved.

create policy companies_admin_update
on public.companies
for update
to authenticated
using (private.is_company_admin(id))
with check (private.is_company_admin(id));

create or replace function public.create_company_workspace(
  p_name text, p_country_code text default null, p_currency_code text default 'AED',
  p_base_currency_code text default 'AED', p_vat_percentage numeric default 5,
  p_tax_regime text default null, p_financial_year_start date default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid(); v_company_id uuid;
  v_currency text := upper(trim(coalesce(p_currency_code, 'AED')));
  v_base_currency text := upper(trim(coalesce(p_base_currency_code, 'AED')));
  v_country text := nullif(upper(trim(coalesce(p_country_code, ''))), '');
begin
  if v_uid is null then raise exception 'Authentication required'; end if;
  if nullif(trim(coalesce(p_name, '')), '') is null then raise exception 'Company name is required'; end if;
  if v_currency !~ '^[A-Z]{3}$' or v_base_currency !~ '^[A-Z]{3}$' then raise exception 'Currency codes must be 3-letter codes'; end if;
  if v_country is not null and v_country !~ '^[A-Z]{2}$' then raise exception 'Country code must be a 2-letter ISO code'; end if;
  if p_vat_percentage is null or p_vat_percentage < 0 or p_vat_percentage > 100 then raise exception 'VAT percentage must be between 0 and 100'; end if;
  insert into public.companies(name,country_code,currency_code,base_currency_code,vat_percentage,tax_regime,financial_year_start)
  values(trim(p_name),v_country,v_currency,v_base_currency,p_vat_percentage,nullif(trim(coalesce(p_tax_regime,'')),''),p_financial_year_start)
  returning id into v_company_id;
  insert into public.company_users(company_id,user_id,role,is_active) values(v_company_id,v_uid,'owner',true);
  return v_company_id;
end; $$;
revoke all on function public.create_company_workspace(text,text,text,text,numeric,text,date) from public, anon;
grant execute on function public.create_company_workspace(text,text,text,text,numeric,text,date) to authenticated;
