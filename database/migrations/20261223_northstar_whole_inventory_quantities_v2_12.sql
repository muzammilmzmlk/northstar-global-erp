create or replace function private.guard_whole_inventory_quantity()
returns trigger language plpgsql set search_path='' as $$
declare v_qty numeric;
begin
 if tg_table_name in ('purchase_lines','sale_lines','purchase_return_lines','sales_return_lines') then
  v_qty:=new.quantity;
  if v_qty is null or v_qty<=0 or v_qty<>trunc(v_qty) then raise exception 'Inventory quantities must be whole numbers greater than zero'; end if;
 elsif tg_table_name='stock_transfer_lines' then
  if new.quantity_sent is null or new.quantity_sent<=0 or new.quantity_sent<>trunc(new.quantity_sent) then raise exception 'Transferred quantities must be whole numbers greater than zero'; end if;
  if new.quantity_received is not null and (new.quantity_received<0 or new.quantity_received<>trunc(new.quantity_received)) then raise exception 'Received quantities must be whole numbers greater than or equal to zero'; end if;
 elsif tg_table_name='stock_movements' then
  v_qty:=new.quantity_delta;
  if v_qty is null or v_qty<>trunc(v_qty) then raise exception 'Stock movement quantities must be whole numbers'; end if;
 elsif tg_table_name='stock_count_lines' then
  if new.counted_quantity is not null and (new.counted_quantity<0 or new.counted_quantity<>trunc(new.counted_quantity)) then raise exception 'Counted quantities must be whole numbers greater than or equal to zero'; end if;
 end if;
 return new;
end; $$;
revoke all on function private.guard_whole_inventory_quantity() from public,anon,authenticated;
drop trigger if exists trg_whole_quantity_purchase_lines on public.purchase_lines;
create trigger trg_whole_quantity_purchase_lines before insert or update on public.purchase_lines for each row execute function private.guard_whole_inventory_quantity();
drop trigger if exists trg_whole_quantity_sale_lines on public.sale_lines;
create trigger trg_whole_quantity_sale_lines before insert or update on public.sale_lines for each row execute function private.guard_whole_inventory_quantity();
drop trigger if exists trg_whole_quantity_purchase_return_lines on public.purchase_return_lines;
create trigger trg_whole_quantity_purchase_return_lines before insert or update on public.purchase_return_lines for each row execute function private.guard_whole_inventory_quantity();
drop trigger if exists trg_whole_quantity_sales_return_lines on public.sales_return_lines;
create trigger trg_whole_quantity_sales_return_lines before insert or update on public.sales_return_lines for each row execute function private.guard_whole_inventory_quantity();
drop trigger if exists trg_whole_quantity_stock_transfer_lines on public.stock_transfer_lines;
create trigger trg_whole_quantity_stock_transfer_lines before insert or update on public.stock_transfer_lines for each row execute function private.guard_whole_inventory_quantity();
drop trigger if exists trg_whole_quantity_stock_movements on public.stock_movements;
create trigger trg_whole_quantity_stock_movements before insert or update on public.stock_movements for each row execute function private.guard_whole_inventory_quantity();
drop trigger if exists trg_whole_quantity_stock_count_lines on public.stock_count_lines;
create trigger trg_whole_quantity_stock_count_lines before insert or update on public.stock_count_lines for each row execute function private.guard_whole_inventory_quantity();
