-- Northstar Global ERP v2.13.4
-- Company legal, VAT and contact profile fields.
alter table public.companies
  add column if not exists legal_name text,
  add column if not exists trn text,
  add column if not exists trade_license_number text,
  add column if not exists phone text,
  add column if not exists email text,
  add column if not exists website text,
  add column if not exists address text,
  add column if not exists city text,
  add column if not exists postal_code text;

comment on column public.companies.trn is 'Company VAT registration number / Tax Registration Number (TRN).';
comment on column public.companies.legal_name is 'Legal registered company name as shown on official documents.';
comment on column public.companies.trade_license_number is 'Business or trade licence registration number.';
