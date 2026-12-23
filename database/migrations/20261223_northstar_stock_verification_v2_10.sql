create unique index if not exists stock_counts_company_branch_month_key
on public.stock_counts(company_id,branch_id,count_month);

create or replace function private.inventory_create_stock_count(p_company_id uuid,p_branch_id uuid,p_count_month date,p_reason text)
returns uuid language plpgsql security definer set search_path='' as $$
declare v_uid uuid:=auth.uid(); v_id uuid:=gen_random_uuid();
begin
 if v_uid is null then raise exception 'Authentication required'; end if;
 if not private.is_company_member(p_company_id) or not private.can_access_branch(p_branch_id) then raise exception 'No access to selected company or branch'; end if;
 if not exists(select 1 from public.branches where id=p_branch_id and company_id=p_company_id and is_active) then raise exception 'Invalid or inactive branch'; end if;
 if p_count_month is null then raise exception 'Select a stock count month'; end if;
 insert into public.stock_counts(id,company_id,branch_id,count_month,status,reason,created_by)
 values(v_id,p_company_id,p_branch_id,date_trunc('month',p_count_month)::date,'draft',nullif(trim(coalesce(p_reason,'')),''),v_uid);
 insert into public.stock_count_lines(company_id,stock_count_id,product_id,system_quantity,counted_quantity,is_counted,system_unit_cost,system_stock_value,difference_value)
 select p_company_id,v_id,p.id,coalesce(sum(sm.quantity_delta),0),0,false,
  coalesce(nullif(p.purchase_unit_amount,0),p.default_unit_amount,0),
  round(coalesce(sum(sm.quantity_delta),0)*coalesce(nullif(p.purchase_unit_amount,0),p.default_unit_amount,0),2),0
 from public.products p left join public.stock_movements sm
  on sm.company_id=p_company_id and sm.branch_id=p_branch_id and sm.product_id=p.id
 where p.company_id=p_company_id and p.is_active group by p.id,p.purchase_unit_amount,p.default_unit_amount;
 insert into public.audit_logs(company_id,actor_user_id,action,table_name,record_id,details)
 values(p_company_id,v_uid,'create_stock_count','stock_counts',v_id,jsonb_build_object('branch_id',p_branch_id,'count_month',date_trunc('month',p_count_month)::date));
 return v_id;
end; $$;
revoke all on function private.inventory_create_stock_count(uuid,uuid,date,text) from public,anon;
grant execute on function private.inventory_create_stock_count(uuid,uuid,date,text) to authenticated;
create or replace function public.inventory_create_stock_count(p_company_id uuid,p_branch_id uuid,p_count_month date,p_reason text default null)
returns uuid language sql security invoker set search_path='' as $$ select private.inventory_create_stock_count($1,$2,$3,$4); $$;
revoke all on function public.inventory_create_stock_count(uuid,uuid,date,text) from public,anon;
grant execute on function public.inventory_create_stock_count(uuid,uuid,date,text) to authenticated;

create or replace function private.inventory_save_stock_count_lines(p_count_id uuid,p_lines jsonb)
returns void language plpgsql security definer set search_path='' as $$
declare v_uid uuid:=auth.uid(); c public.stock_counts%rowtype; x jsonb; v_line_id uuid; v_qty numeric; v_updated int:=0;
begin
 if v_uid is null then raise exception 'Authentication required'; end if;
 if jsonb_typeof(p_lines)<>'array' or jsonb_array_length(p_lines)=0 then raise exception 'Enter at least one counted line'; end if;
 select * into c from public.stock_counts where id=p_count_id for update;
 if not found then raise exception 'Stock count not found'; end if;
 if c.status<>'draft' then raise exception 'Only draft stock counts can be edited'; end if;
 if not private.is_company_member(c.company_id) or not private.can_access_branch(c.branch_id) then raise exception 'No access to this stock count'; end if;
 for x in select value from jsonb_array_elements(p_lines) loop
  v_line_id:=(x->>'line_id')::uuid; v_qty:=(x->>'counted_quantity')::numeric;
  if v_qty is null or v_qty<0 or v_qty<>trunc(v_qty) then raise exception 'Counted quantities must be whole numbers greater than or equal to zero'; end if;
  update public.stock_count_lines set counted_quantity=v_qty,is_counted=true,difference_value=round((v_qty-system_quantity)*system_unit_cost,2)
   where id=v_line_id and stock_count_id=c.id and company_id=c.company_id;
  if not found then raise exception 'Stock count line not found or does not belong to this count'; end if;
  v_updated:=v_updated+1;
 end loop;
 insert into public.audit_logs(company_id,actor_user_id,action,table_name,record_id,details)
 values(c.company_id,v_uid,'save_stock_count_lines','stock_count_lines',c.id,jsonb_build_object('updated_lines',v_updated));
end; $$;
revoke all on function private.inventory_save_stock_count_lines(uuid,jsonb) from public,anon;
grant execute on function private.inventory_save_stock_count_lines(uuid,jsonb) to authenticated;
create or replace function public.inventory_save_stock_count_lines(p_count_id uuid,p_lines jsonb)
returns void language sql security invoker set search_path='' as $$ select private.inventory_save_stock_count_lines($1,$2); $$;
revoke all on function public.inventory_save_stock_count_lines(uuid,jsonb) from public,anon;
grant execute on function public.inventory_save_stock_count_lines(uuid,jsonb) to authenticated;

create policy stock_count_lines_update on public.stock_count_lines for update to authenticated
using (exists(select 1 from public.stock_counts c where c.id=stock_count_lines.stock_count_id and c.status='draft' and private.can_access_branch(c.branch_id)))
with check (exists(select 1 from public.stock_counts c where c.id=stock_count_lines.stock_count_id and c.status='draft' and private.can_access_branch(c.branch_id)));

create or replace function private.guard_stock_count_line_period()
returns trigger language plpgsql set search_path='' as $$
declare v_count_id uuid; v_company uuid; v_month date;
begin
 if tg_op='DELETE' then v_count_id:=old.stock_count_id; else v_count_id:=new.stock_count_id; end if;
 select c.company_id,c.count_month into v_company,v_month from public.stock_counts c where c.id=v_count_id;
 if exists(select 1 from public.accounting_periods p where p.company_id=v_company and p.status='closed' and v_month between p.start_date and p.end_date) then
  raise exception 'Stock count belongs to a closed financial period and cannot be changed';
 end if;
 if tg_op='DELETE' then return old; else return new; end if;
end; $$;
revoke all on function private.guard_stock_count_line_period() from public,anon,authenticated;
drop trigger if exists trg_period_guard_stock_count_lines on public.stock_count_lines;
create trigger trg_period_guard_stock_count_lines before insert or update or delete on public.stock_count_lines
for each row execute function private.guard_stock_count_line_period();
