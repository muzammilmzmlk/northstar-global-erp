-- Add indexes for foreign-key columns identified by the Supabase database linter.
-- Additive only; no business data is changed.
create index if not exists accounting_audit_log_changed_by_idx
  on public.accounting_audit_log (changed_by);
create index if not exists sales_return_lines_company_id_idx
  on public.sales_return_lines (company_id);
create index if not exists sales_return_lines_product_id_idx
  on public.sales_return_lines (product_id);
create index if not exists sales_return_lines_sales_return_id_idx
  on public.sales_return_lines (sales_return_id);
create index if not exists sales_returns_branch_id_idx
  on public.sales_returns (branch_id);
create index if not exists sales_returns_original_sale_id_idx
  on public.sales_returns (original_sale_id);
create index if not exists vat_return_adjustments_branch_id_idx
  on public.vat_return_adjustments (branch_id);
create index if not exists vat_return_adjustments_created_by_idx
  on public.vat_return_adjustments (created_by);
