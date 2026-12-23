-- Add additional restaurant and retail stock units to the standard unit set.
create or replace function private.seed_inventory_units_for_company()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.inventory_units(company_id,unit_code,unit_name,symbol,unit_type,is_system) values
 (new.id,'PCS','Piece','pcs','count',true),(new.id,'EA','Each','ea','count',true),(new.id,'KG','Kilogram','kg','weight',true),(new.id,'G','Gram','g','weight',true),(new.id,'MG','Milligram','mg','weight',true),(new.id,'TON','Metric tonne','t','weight',true),
 (new.id,'L','Litre','L','volume',true),(new.id,'ML','Millilitre','ml','volume',true),(new.id,'M3','Cubic metre','m³','volume',true),(new.id,'M','Metre','m','length',true),(new.id,'CM','Centimetre','cm','length',true),(new.id,'MM','Millimetre','mm','length',true),
 (new.id,'BOX','Box','box','packaging',true),(new.id,'PACK','Pack','pack','packaging',true),(new.id,'CTN','Carton','ctn','packaging',true),(new.id,'CASE','Case','case','packaging',true),(new.id,'DOZEN','Dozen','doz','count',true),(new.id,'SET','Set','set','count',true),(new.id,'PAIR','Pair','pair','count',true),
 (new.id,'BOTTLE','Bottle','btl','packaging',true),(new.id,'CAN','Can','can','packaging',true),(new.id,'JAR','Jar','jar','packaging',true),(new.id,'TIN','Tin','tin','packaging',true),(new.id,'TUB','Tub','tub','packaging',true),(new.id,'BUCKET','Bucket','bucket','packaging',true),
 (new.id,'BAG','Bag','bag','packaging',true),(new.id,'SACK','Sack','sack','packaging',true),(new.id,'TRAY','Tray','tray','packaging',true),(new.id,'ROLL','Roll','roll','packaging',true),(new.id,'BUNCH','Bunch','bunch','count',true),(new.id,'BUNDLE','Bundle','bundle','count',true),(new.id,'SERVING','Serving','serving','count',true)
 on conflict(company_id,unit_code) do nothing;
 return new;
end; $$;
insert into public.inventory_units(company_id,unit_code,unit_name,symbol,unit_type,is_system)
select c.id,u.unit_code,u.unit_name,u.symbol,u.unit_type,true from public.companies c
cross join (values ('EA','Each','ea','count'),('CASE','Case','case','packaging'),('JAR','Jar','jar','packaging'),('TIN','Tin','tin','packaging'),('TUB','Tub','tub','packaging'),('BUCKET','Bucket','bucket','packaging'),('BUNDLE','Bundle','bundle','count'),('SERVING','Serving','serving','count')) as u(unit_code,unit_name,symbol,unit_type)
on conflict(company_id,unit_code) do nothing;
