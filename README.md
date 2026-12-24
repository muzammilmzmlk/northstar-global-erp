# Northstar Global ERP — Accounting Integration v2.13.1

This ZIP contains the browser frontend and additive SQL migrations through v2.13.1. The connected Supabase project has the corresponding migrations applied. Earlier live-only migration bodies remain represented by the live migration index and must not be replayed.

## Run

1. Serve this folder over HTTP (for example `python3 -m http.server 4173`).
2. Open `index.html` in a browser.
3. Sign in with an authorized Supabase user. The project URL and publishable key are configured in the frontend.

## Key accounting workflows

- First-company onboarding creates the owner membership, Main Branch, 28 starter ledger accounts and an initial open financial period when a financial-year start date is supplied.
- Multi-company workspace switching, user role administration and branch-level access assignment.
- Chart of Accounts and cash-flow classification.
- Journal entries, opening balances, branch-aware reports and financial periods.
- Purchase and Sales bills allow an explicit VAT treatment on each bill: configured Standard VAT (5% for the current company) or No VAT (0%).
- Purchase returns require the original purchase invoice and inherit its VAT rate. Supplier, branch and cumulative return quantities are validated against that source invoice.
- Sales Returns / Credit Notes require an original posted sales invoice. Customer, branch and VAT are inherited; remaining quantities are validated; returned stock is restored at historical weighted-average cost; credit note reverses sales returns, output VAT, receivable/refund, inventory and COGS. Admin-only reversal is audited.
- Stock and GL posting are performed transactionally by database functions.
- Inter-branch stock dispatch, partial/full receiving and reversal.
- Monthly stock verification snapshots, counted-quantity saving, owner/admin approval and automatic GL adjustments.
- Whole-number inventory quantities are enforced in the frontend and database for purchase, sales, returns, stock transfers, stock movements and physical counts.
- Closed financial periods block journal vouchers and operational source-document changes, including purchases, sales, returns, stock transfers and stock counts.
- VAT source-document to GL reconciliation and audit history.
- UAE VAT201 worksheet: standard-rated sales mapped by branch Emirate (boxes 1a–1g), standard-rated input VAT (box 9), manual period/branch entries for boxes 2–7 and 10, automatic totals for boxes 8 and 11–14, separate adjustment columns, full VAT201 CSV export and a No-VAT classification review. Manual adjustments are included in the accounting audit log.
- IAS 7-oriented indirect cash-flow statement with profit, non-cash adjustments, operating working-capital changes, investing/financing cash flows, and opening/closing cash reconciliation. The Balance Sheet includes current/accumulated earnings in equity so the accounting equation reconciles before year-end closing entries. Depreciation account 6400 is classified as non-cash.

## Database

- v2.3 accounting integration: `database/migrations/20261215_accounting_completion_v2_3.sql`
- v2.4 optional VAT and purchase-return inheritance: `database/migrations/20261215_accounting_vat_optional_and_return_inheritance_v2_4.sql`
- v2.5 VAT201 and indirect cash flow: `database/migrations/20261215_accounting_vat201_and_indirect_cashflow_v2_5.sql`
- v2.6 company and branch profile create/edit: `database/migrations/20261215_company_branch_profile_crud_v2_6.sql`
- v2.4 return-posting guard fix: `database/migrations/20261215_accounting_vat_optional_and_return_inheritance_v2_4.sql` (includes the zero-value posted-return shell needed by the existing immutability guard).

The connected Supabase project has received the v2.3–v2.7.2 additive updates and the 23 Dec 2026 v2.9–v2.13.1 completion migrations. The company/branch profile migration adds an admin-only company update policy and a restricted company-creation function; it does not insert or modify company, branch, accounting or inventory records. Sales Return / Credit Note migrations were applied to the connected database as `sales_return_credit_note_workflow_v2_7`, `sales_return_audit_and_access_hardening_v2_7_1`, and `allow_sales_return_stock_movement_v2_7_2`. These latest live migrations are recorded in the Supabase project migration history; this ZIP contains the matching frontend and verification notes, not a replayable SQL dump of those three live migration scripts.

## Important

The VAT201 page is a preparation worksheet, not an FTA filing connection. Posted sales returns are deducted from the corresponding branch/Emirate Box 1 sales and output VAT totals. Posted bills currently support Standard VAT (5%) or No VAT only. No VAT is not automatically treated as zero-rated, exempt or out-of-scope. Boxes 2–7 and 10 require supported manual entries, and blocked/non-recoverable input tax must be adjusted in Box 9. Standard-rated sales are assigned by each branch’s configured VAT Emirate; any unmapped branch is flagged and excluded from the Emirate boxes until mapped. Review all tax codes, recoverability, imports, adjustments and tax periods with your accountant before filing.

The cash-flow page now provides an IAS 7-oriented indirect-method reconciliation, but interest/dividend/tax presentation, restricted cash, non-cash investing/financing disclosures and all account classifications still require accountant review. Authenticated browser end-to-end testing and accountant sign-off remain outstanding. Supabase Auth leaked-password protection must be enabled by a project administrator. See `ACCOUNTING-UPDATE.txt` and `TEST-RESULTS.txt` before production use.

## v2.7 — Company and Branch Profiles
- Company profile create/edit: name, country code, currency, base currency, VAT percentage, tax regime and financial-year start.
- Branch create/edit: name, code, location, VAT Emirate and active status.
- Company creation assigns the signed-in creator as owner through a restricted database function.
- Company edits and branch writes remain restricted to company owners/admins. No existing company, branch, or transaction records were populated or altered as sample data.


### v2.7 update
Sales Return / Credit Note is now available from the Sales register. Select an original posted invoice, enter return quantities, choose the actual refund method, and post. The backend inherits VAT/branch/customer, caps cumulative quantities, restores inventory at original cost, and posts a balanced credit-note voucher. Admin-only reversal is available. VAT201 output boxes now deduct sales returns.

Company and Branch create/edit controls remain available to company owners/admins. No sample company or branch details were created.

The connected Supabase project has already received migrations v2.7, v2.7.1 and v2.7.2. Do not re-run these against a database that already has them. Browser end-to-end testing with a real signed-in session remains outstanding.


## v2.8 — Fresh company onboarding (historical)
- After sign-in, if the user has no active company membership, the frontend now opens a first-company setup screen instead of rejecting the login.
- The setup form creates a company through `create_company_workspace`; the signed-in user is assigned the `owner` role, then the app loads the new workspace.
- No existing transaction data, auth users, currency master data, database schema, or migrations are removed by this frontend update.
- At the v2.8 milestone, the first branch and ledger accounts still needed manual setup. This was superseded by v2.9: new workspaces now receive a Main Branch and 28 starter ledger accounts automatically.


## Verification status

Rollback-only database QA has covered company bootstrap, owner assignment, starter ledger setup, balanced journal create/edit/delete, audit logging, closed-period rejection for journal and source documents, member/branch assignment, purchase/sales/returns posting, inter-branch transfer and receiving, stock-count creation/save/approval, and whole-number quantity enforcement. The live Supabase security advisor now reports only the leaked-password protection warning; the nine authenticated-callable inventory SECURITY DEFINER warnings were removed by moving the privileged implementations to the private schema and retaining invoker wrappers in the public API.

The active company in the connected database is DANIAL RESTAURANT. Its owner membership, Main Branch, 28 starter accounts and FY 2027 period are initialized. Its country/tax-regime fields and the Main Branch VAT Emirate remain unset until the owner confirms the correct values.

Authenticated browser end-to-end testing could not be run because the execution environment blocks local browser navigation. No GitHub repositories are connected to this workspace, so live website deployment is not performed by this ZIP build. Supabase Auth leaked-password protection must be enabled by a project administrator in Authentication → Settings → Password Security. UAE VAT201 classification/recoverability and IAS 7 presentation still require accountant review before statutory filing.


## v2.9–v2.12 completion
- v2.9: automatic first-workspace bootstrap, role/branch member administration and closed-period guards across operational source documents.
- v2.10: monthly stock verification snapshot, line saving, approval and GL adjustment workflow.
- v2.11: privileged inventory RPC implementations moved into the private schema with public SECURITY INVOKER wrappers; security linter warnings reduced from nine inventory warnings to zero.
- v2.12: whole-number inventory quantity enforcement at database level and matching frontend input validation.
- The live migration names and order are recorded in `database/LIVE-MIGRATIONS-v2_12.txt`.


## v2.13.2 — QA hardening
- Date defaults use the browser local date (verified for Asia/Dubai), not UTC.
- Shared workspace bootstrap now surfaces errors from common data queries instead of silently presenting incomplete empty data.
- No database migration or production business-data changes.
- Full authenticated browser E2E, Supabase Auth leaked-password protection setting, live deployment and accountant sign-off remain outstanding. See `RELEASE-NOTES-v2_13_2.txt` and `TEST-RESULTS.txt`.

## v2.13.1 — Currency Master & Inventory Units
- Currencies & Rates displays all 21 active supported currencies with code, name, symbol and decimal places.
- Exchange-rate entry uses currency dropdowns. Company create/edit forms use the full supported currency list.
- Inventory now includes 32 standard units across count, weight, volume, length and packaging.
- Product create/edit uses an inventory-unit dropdown. Owner/Admin can add custom company units.
- Existing product unit values and transactions are preserved. Newly created companies automatically receive the standard unit list.
- Live Supabase migrations: `northstar_currency_display_and_inventory_units_v2_13` and `northstar_additional_inventory_units_v2_13_1`.


### Browser smoke test (v2.13.2)

A lightweight unauthenticated browser smoke test is available at `tests/browser-smoke.py`. It requires Python Playwright and Chromium at `/usr/bin/chromium` in the current test environment. Run it with `npm run test:browser-smoke`. The test stubs Supabase and checks the sign-in/sign-up entry flow only; it is not authenticated end-to-end coverage of ERP modules.


## v2.13.4 — Company legal and tax profile
- Company onboarding and company create/edit now capture legal company name, VAT Registration Number (TRN), trade licence number, phone, email, website, registered address, city and postal code.
- Company register displays legal name and VAT TRN.
- Additive database migration: `database/migrations/20261224_add_company_legal_tax_contact_profile_fields_v2_13_4.sql`.
- Fields are optional and intended to be completed by the company owner/admin. No company details are auto-filled or guessed.
- See `RELEASE-NOTES-v2_13_4.txt` and `QA-STATUS-v2_13_4.txt`.


## v2.13.5 — Public-schema access hardening
- Removed anonymous privileges from public-schema tables and sequences, and removed PUBLIC/anon function execution grants.
- Added default privilege restrictions for future public-schema objects created by postgres.
- Revoked direct execution on trigger-only accounting/inventory guard functions while retaining their database triggers.
- Verified all 33 public tables have RLS and policies, and anonymous access count is zero.
- Required authenticated application RPC permissions were checked and retained.
- Supabase Auth leaked-password protection remains a dashboard-only admin setting; enable it in Authentication → Settings → Password Security.
- See `RELEASE-NOTES-v2_13_5.txt` and `QA-STATUS-v2_13_5.txt`.
