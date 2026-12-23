-- Northstar v2.13: company inventory unit master with common global units.
create table if not exists public.inventory_units (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.companies(id) on delete cascade,
 unit_code text not null,
 unit_name text not null,
 symbol text,
 unit_type text not null default 'general',
 is_system boolean not null default false,
 is_active boolean not null default true,
 created_at timestamptz not null default now(),
 constraint inventory_units_code_format check (unit_code = upper(trim(unit_code)) and unit_code ~ '^[A-Z0-9_-]{1,20}$'),
 constraint inventory_units_company_code_unique unique(company_id,unit_code)
);
create index if not exists inventory_units_company_active_idx on public.inventory_units(company_id,is_active,unit_code);
alter table public.inventory_units enable row level security;
drop policy if exists inventory_units_company_read on public.inventory_units;
create policy inventory_units_company_read on public.inventory_units for select to authenticated using (private.is_company_member(company_id));
drop policy if exists inventory_units_admin_insert on public.inventory_units;
create policy inventory_units_admin_insert on public.inventory_units for insert to authenticated with check (private.is_company_admin(company_id) and not is_system);
drop policy if exists inventory_units_admin_update on public.inventory_units;
create policy inventory_units_admin_update on public.inventory_units for update to authenticated using (private.is_company_admin(company_id) and not is_system) with check (private.is_company_admin(company_id) and not is_system);
drop policy if exists inventory_units_admin_delete on public.inventory_units;
create policy inventory_units_admin_delete on public.inventory_units for delete to authenticated using (private.is_company_admin(company_id) and not is_system);

create or replace function private.seed_inventory_units_for_company()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.inventory_units(company_id,unit_code,unit_name,symbol,unit_type,is_system) values
 (new.id,'PCS','Piece','pcs','count',true),(new.id,'EA','Each','ea','count',true),
 (new.id,'KG','Kilogram','kg','weight',true),(new.id,'G','Gram','g','weight',true),(new.id,'MG','Milligram','mg','weight',true),(new.id,'TON','Metric tonne','t','weight',true),
 (new.id,'L','Litre','L','volume',true),(new.id,'ML','Millilitre','ml','volume',true),(new.id,'M3','Cubic metre','m³','volume',true),
 (new.id,'M','Metre','m','length',true),(new.id,'CM','Centimetre','cm','length',true),(new.id,'MM','Millimetre','mm','length',true),
 (new.id,'BOX','Box','box','packaging',true),(new.id,'PACK','Pack','pack','packaging',true),(new.id,'CTN','Carton','ctn','packaging',true),(new.id,'CASE','Case','case','packaging',true),
 (new.id,'DOZEN','Dozen','doz','count',true),(new.id,'SET','Set','set','count',true),(new.id,'PAIR','Pair','pair','count',true),
 (new.id,'BOTTLE','Bottle','btl','packaging',true),(new.id,'CAN','Can','can','packaging',true),(new.id,'JAR','Jar','jar','packaging',true),(new.id,'TIN','Tin','tin','packaging',true),(new.id,'TUB','Tub','tub','packaging',true),(new.id,'BUCKET','Bucket','bucket','packaging',true),
 (new.id,'BAG','Bag','bag','packaging',true),(new.id,'SACK','Sack','sack','packaging',true),(new.id,'TRAY','Tray','tray','packaging',true),(new.id,'ROLL','Roll','roll','packaging',true),(new.id,'BUNCH','Bunch','bunch','count',true),(new.id,'BUNDLE','Bundle','bundle','count',true),(new.id,'SERVING','Serving','serving','count',true)
 on conflict(company_id,unit_code) do nothing;
 return new;
end; $$;
revoke all on function private.seed_inventory_units_for_company() from public,anon,authenticated;
drop trigger if exists trg_seed_inventory_units_for_company on public.companies;
create trigger trg_seed_inventory_units_for_company after insert on public.companies for each row execute function private.seed_inventory_units_for_company();

insert into public.inventory_units(company_id,unit_code,unit_name,symbol,unit_type,is_system)
select c.id,u.unit_code,u.unit_name,u.symbol,u.unit_type,true from public.companies c
cross join (values
 ('PCS','Piece','pcs','count'),('EA','Each','ea','count'),('KG','Kilogram','kg','weight'),('G','Gram','g','weight'),('MG','Milligram','mg','weight'),('TON','Metric tonne','t','weight'),
 ('L','Litre','L','volume'),('ML','Millilitre','ml','volume'),('M3','Cubic metre','m³','volume'),('M','Metre','m','length'),('CM','Centimetre','cm','length'),('MM','Millimetre','mm','length'),
 ('BOX','Box','box','packaging'),('PACK','Pack','pack','packaging'),('CTN','Carton','ctn','packaging'),('CASE','Case','case','packaging'),('DOZEN','Dozen','doz','count'),('SET','Set','set','count'),('PAIR','Pair','pair','count'),
 ('BOTTLE','Bottle','btl','packaging'),('CAN','Can','can','packaging'),('JAR','Jar','jar','packaging'),('TIN','Tin','tin','packaging'),('TUB','Tub','tub','packaging'),('BUCKET','Bucket','bucket','packaging'),
 ('BAG','Bag','bag','packaging'),('SACK','Sack','sack','packaging'),('TRAY','Tray','tray','packaging'),('ROLL','Roll','roll','packaging'),('BUNCH','Bunch','bunch','count'),('BUNDLE','Bundle','bundle','count'),('SERVING','Serving','serving','count')
) as u(unit_code,unit_name,symbol,unit_type) on conflict(company_id,unit_code) do nothing;
