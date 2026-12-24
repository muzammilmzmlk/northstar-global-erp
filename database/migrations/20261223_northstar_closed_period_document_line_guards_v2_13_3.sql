-- Northstar Global ERP v2.13.3 security patch
-- Protect operational document lines from writes in closed accounting periods.

create or replace function private.guard_source_document_line_period()
returns trigger
language plpgsql
set search_path = ''
as $function$
declare
  v_parent_id uuid;
  v_company_id uuid;
  v_doc_date date;
begin
  if tg_op <> 'INSERT' then
    case tg_table_name
      when 'purchase_lines' then v_parent_id := old.purchase_id;
      when 'sale_lines' then v_parent_id := old.sale_id;
      when 'purchase_return_lines' then v_parent_id := old.purchase_return_id;
      when 'sales_return_lines' then v_parent_id := old.sales_return_id;
      when 'stock_transfer_lines' then v_parent_id := old.transfer_id;
      else raise exception 'Unsupported source document line table: %', tg_table_name;
    end case;

    if tg_table_name = 'purchase_lines' then
      select company_id, purchase_date into v_company_id, v_doc_date from public.purchases where id = v_parent_id;
    elsif tg_table_name = 'sale_lines' then
      select company_id, sale_date into v_company_id, v_doc_date from public.sales where id = v_parent_id;
    elsif tg_table_name = 'purchase_return_lines' then
      select company_id, return_date into v_company_id, v_doc_date from public.purchase_returns where id = v_parent_id;
    elsif tg_table_name = 'sales_return_lines' then
      select company_id, return_date into v_company_id, v_doc_date from public.sales_returns where id = v_parent_id;
    elsif tg_table_name = 'stock_transfer_lines' then
      select company_id, transfer_date into v_company_id, v_doc_date from public.stock_transfers where id = v_parent_id;
    end if;

    if v_company_id is not null and exists (
      select 1 from public.accounting_periods p
      where p.company_id = v_company_id and p.status = 'closed'
        and v_doc_date between p.start_date and p.end_date
    ) then
      raise exception 'Source document belongs to a closed financial period; its lines cannot be changed or deleted.';
    end if;
  end if;

  if tg_op <> 'DELETE' then
    case tg_table_name
      when 'purchase_lines' then v_parent_id := new.purchase_id;
      when 'sale_lines' then v_parent_id := new.sale_id;
      when 'purchase_return_lines' then v_parent_id := new.purchase_return_id;
      when 'sales_return_lines' then v_parent_id := new.sales_return_id;
      when 'stock_transfer_lines' then v_parent_id := new.transfer_id;
      else raise exception 'Unsupported source document line table: %', tg_table_name;
    end case;

    if tg_table_name = 'purchase_lines' then
      select company_id, purchase_date into v_company_id, v_doc_date from public.purchases where id = v_parent_id;
    elsif tg_table_name = 'sale_lines' then
      select company_id, sale_date into v_company_id, v_doc_date from public.sales where id = v_parent_id;
    elsif tg_table_name = 'purchase_return_lines' then
      select company_id, return_date into v_company_id, v_doc_date from public.purchase_returns where id = v_parent_id;
    elsif tg_table_name = 'sales_return_lines' then
      select company_id, return_date into v_company_id, v_doc_date from public.sales_returns where id = v_parent_id;
    elsif tg_table_name = 'stock_transfer_lines' then
      select company_id, transfer_date into v_company_id, v_doc_date from public.stock_transfers where id = v_parent_id;
    end if;

    if v_company_id is not null and exists (
      select 1 from public.accounting_periods p
      where p.company_id = v_company_id and p.status = 'closed'
        and v_doc_date between p.start_date and p.end_date
    ) then
      raise exception 'Cannot add or move a source document line into a closed financial period.';
    end if;
    return new;
  end if;
  return old;
end;
$function$;

drop trigger if exists trg_period_guard_purchase_lines on public.purchase_lines;
create trigger trg_period_guard_purchase_lines
before insert or update or delete on public.purchase_lines
for each row execute function private.guard_source_document_line_period();

drop trigger if exists trg_period_guard_sale_lines on public.sale_lines;
create trigger trg_period_guard_sale_lines
before insert or update or delete on public.sale_lines
for each row execute function private.guard_source_document_line_period();

drop trigger if exists trg_period_guard_purchase_return_lines on public.purchase_return_lines;
create trigger trg_period_guard_purchase_return_lines
before insert or update or delete on public.purchase_return_lines
for each row execute function private.guard_source_document_line_period();

drop trigger if exists trg_period_guard_sales_return_lines on public.sales_return_lines;
create trigger trg_period_guard_sales_return_lines
before insert or update or delete on public.sales_return_lines
for each row execute function private.guard_source_document_line_period();

drop trigger if exists trg_period_guard_stock_transfer_lines on public.stock_transfer_lines;
create trigger trg_period_guard_stock_transfer_lines
before insert or update or delete on public.stock_transfer_lines
for each row execute function private.guard_source_document_line_period();

revoke all on function private.guard_source_document_line_period() from public, anon, authenticated;
