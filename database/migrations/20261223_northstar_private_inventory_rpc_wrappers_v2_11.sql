alter function public.inventory_approve_stock_count(uuid) set schema private;
alter function public.inventory_create_transfer(uuid,uuid,uuid,text,date,jsonb) set schema private;
alter function public.inventory_delete_document(text,uuid) set schema private;
alter function public.inventory_delete_purchase(uuid) set schema private;
alter function public.inventory_delete_sales_return(uuid) set schema private;
alter function public.inventory_post_document(text,uuid,uuid,text,date,jsonb,uuid,text,text,text,numeric,numeric,uuid) set schema private;
alter function public.inventory_post_sales_return(uuid,uuid,uuid,text,date,jsonb,text,text,text,numeric) set schema private;
alter function public.inventory_receive_transfer(uuid,jsonb) set schema private;
alter function public.inventory_transfer_branch_options(uuid) set schema private;

revoke all on function private.inventory_approve_stock_count(uuid) from public,anon;
revoke all on function private.inventory_create_transfer(uuid,uuid,uuid,text,date,jsonb) from public,anon;
revoke all on function private.inventory_delete_document(text,uuid) from public,anon;
revoke all on function private.inventory_delete_purchase(uuid) from public,anon;
revoke all on function private.inventory_delete_sales_return(uuid) from public,anon;
revoke all on function private.inventory_post_document(text,uuid,uuid,text,date,jsonb,uuid,text,text,text,numeric,numeric,uuid) from public,anon;
revoke all on function private.inventory_post_sales_return(uuid,uuid,uuid,text,date,jsonb,text,text,text,numeric) from public,anon;
revoke all on function private.inventory_receive_transfer(uuid,jsonb) from public,anon;
revoke all on function private.inventory_transfer_branch_options(uuid) from public,anon;
grant execute on function private.inventory_approve_stock_count(uuid) to authenticated;
grant execute on function private.inventory_create_transfer(uuid,uuid,uuid,text,date,jsonb) to authenticated;
grant execute on function private.inventory_delete_document(text,uuid) to authenticated;
grant execute on function private.inventory_delete_purchase(uuid) to authenticated;
grant execute on function private.inventory_delete_sales_return(uuid) to authenticated;
grant execute on function private.inventory_post_document(text,uuid,uuid,text,date,jsonb,uuid,text,text,text,numeric,numeric,uuid) to authenticated;
grant execute on function private.inventory_post_sales_return(uuid,uuid,uuid,text,date,jsonb,text,text,text,numeric) to authenticated;
grant execute on function private.inventory_receive_transfer(uuid,jsonb) to authenticated;
grant execute on function private.inventory_transfer_branch_options(uuid) to authenticated;

create or replace function public.inventory_approve_stock_count(p_count_id uuid)
returns void language sql security invoker set search_path='' as $$ select private.inventory_approve_stock_count($1); $$;
create or replace function public.inventory_create_transfer(p_company_id uuid,p_from uuid,p_to uuid,p_reference text,p_date date,p_lines jsonb)
returns uuid language sql security invoker set search_path='' as $$ select private.inventory_create_transfer($1,$2,$3,$4,$5,$6); $$;
create or replace function public.inventory_delete_document(p_kind text,p_document_id uuid)
returns void language sql security invoker set search_path='' as $$ select private.inventory_delete_document($1,$2); $$;
create or replace function public.inventory_delete_purchase(p_purchase_id uuid)
returns void language sql security invoker set search_path='' as $$ select private.inventory_delete_purchase($1); $$;
create or replace function public.inventory_delete_sales_return(p_document_id uuid)
returns void language sql security invoker set search_path='' as $$ select private.inventory_delete_sales_return($1); $$;
create or replace function public.inventory_post_document(p_kind text,p_company_id uuid,p_branch_id uuid,p_reference text,p_doc_date date,p_lines jsonb,p_party_id uuid,p_reason text,p_payment_method text,p_currency_code text,p_exchange_rate numeric,p_vat_rate numeric,p_original_purchase_id uuid)
returns uuid language sql security invoker set search_path='' as $$ select private.inventory_post_document($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13); $$;
create or replace function public.inventory_post_sales_return(p_company_id uuid,p_branch_id uuid,p_original_sale_id uuid,p_reference text,p_return_date date,p_lines jsonb,p_reason text,p_refund_method text,p_currency_code text,p_exchange_rate numeric)
returns uuid language sql security invoker set search_path='' as $$ select private.inventory_post_sales_return($1,$2,$3,$4,$5,$6,$7,$8,$9,$10); $$;
create or replace function public.inventory_receive_transfer(p_transfer_id uuid,p_received jsonb)
returns void language sql security invoker set search_path='' as $$ select private.inventory_receive_transfer($1,$2); $$;
create or replace function public.inventory_transfer_branch_options(p_company_id uuid)
returns table(id uuid,name text,code text) language sql security invoker set search_path='' as $$ select * from private.inventory_transfer_branch_options($1); $$;

revoke all on function public.inventory_approve_stock_count(uuid) from public,anon;
revoke all on function public.inventory_create_transfer(uuid,uuid,uuid,text,date,jsonb) from public,anon;
revoke all on function public.inventory_delete_document(text,uuid) from public,anon;
revoke all on function public.inventory_delete_purchase(uuid) from public,anon;
revoke all on function public.inventory_delete_sales_return(uuid) from public,anon;
revoke all on function public.inventory_post_document(text,uuid,uuid,text,date,jsonb,uuid,text,text,text,numeric,numeric,uuid) from public,anon;
revoke all on function public.inventory_post_sales_return(uuid,uuid,uuid,text,date,jsonb,text,text,text,numeric) from public,anon;
revoke all on function public.inventory_receive_transfer(uuid,jsonb) from public,anon;
revoke all on function public.inventory_transfer_branch_options(uuid) from public,anon;
grant execute on function public.inventory_approve_stock_count(uuid) to authenticated;
grant execute on function public.inventory_create_transfer(uuid,uuid,uuid,text,date,jsonb) to authenticated;
grant execute on function public.inventory_delete_document(text,uuid) to authenticated;
grant execute on function public.inventory_delete_purchase(uuid) to authenticated;
grant execute on function public.inventory_delete_sales_return(uuid) to authenticated;
grant execute on function public.inventory_post_document(text,uuid,uuid,text,date,jsonb,uuid,text,text,text,numeric,numeric,uuid) to authenticated;
grant execute on function public.inventory_post_sales_return(uuid,uuid,uuid,text,date,jsonb,text,text,text,numeric) to authenticated;
grant execute on function public.inventory_receive_transfer(uuid,jsonb) to authenticated;
grant execute on function public.inventory_transfer_branch_options(uuid) to authenticated;
