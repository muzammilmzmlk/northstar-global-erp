# Northstar ERP — Local Supabase Development

## Safety boundary

- Work on Git branch `saas-foundation-dev`.
- Local Supabase is the development database. It is not production and must not be exposed publicly.
- Do not run `supabase db push --remote`, `supabase db reset --remote`, `supabase migration up --remote`, or any hosted migration command during setup.
- Do not export production rows or Auth users. The baseline must be schema-only.
- Never commit `.env`, access tokens, database passwords, service-role keys, or production credentials.

## Requirements (Windows)

1. Install Docker Desktop and start it.
2. Install Node.js LTS.
3. Install the Supabase CLI using the current official Windows installation instructions.
4. Open PowerShell in the repository root and check:
   ```powershell
   docker version
   supabase --version
   ```

The CLI v3 is local-by-default. A command needs an explicit `--remote` to target a hosted database. Keep hosted commands out of normal development scripts.

## Start the local stack

From the repository root:

```powershell
supabase start
```

The first start downloads container images. Save the local API URL, anon/publishable key, and Studio URL printed by the CLI. These are local development values only.

## Import the current schema without changing production

The current hosted Northstar database is PostgreSQL 17.12. Its schema is not yet tracked in this repository as migration files. Before local ERP feature work, create a schema-only baseline:

1. Authenticate with the Supabase CLI:
   ```powershell
   supabase login
   ```
2. Link the existing project for read-only export. This does not apply migrations:
   ```powershell
   supabase link --project-ref jirhhxrxjylsumhmkerj
   ```
   Enter the database password locally when prompted. Do not paste it into chat or commit it.
3. Export schema only (no rows, no Auth users, no financial or inventory data):
   ```powershell
   supabase db dump --remote -f supabase/schema_snapshot.sql
   ```
   This is a schema export. Do not use `--data-only`.
4. Review the dump for platform-owned objects and secrets. Do not commit any credentials.
5. Use the exported SQL as the initial migration only after reviewing that it includes all required public functions, triggers, RLS policies, grants, and extensions:
   ```powershell
   supabase migration new northstar_existing_schema_baseline
   ```
   Copy the reviewed schema SQL into the generated migration file. Keep `schema_snapshot.sql` as a local temporary file unless it is deliberately cleaned and approved for version control.
6. Build the local database from the reviewed migration:
   ```powershell
   supabase db reset
   ```
   This reset targets the local stack only. It drops and recreates the local database.
7. Verify:
   ```powershell
   supabase status
   supabase migration list
   ```

**Important:** Do not use `supabase db pull --remote` for this initial export. It can record a baseline in the hosted migration-history table. The schema-only dump workflow above avoids that production metadata change.

## Application connection

Do not replace the production Supabase URL/key in `src/app.js` for normal production use. Local app testing should use a separate local configuration path (environment/build-time injection) so production credentials and the live site remain unchanged. Never put a service-role key in browser code.

## Next implementation sequence

1. Capture and review the full existing schema baseline.
2. Rebuild it locally and run smoke tests against the current ERP.
3. Add SaaS tenant lifecycle, platform-admin authorization, feature entitlements, subscription records, and tenant limits as separate migrations.
4. Add backend checks to every relevant RPC and privileged function; hiding menu items is not authorization.
5. Add automated tenant-isolation and role/branch-access tests.
6. Run the full ERP regression suite before proposing any production deployment.

## Current known database facts

- Hosted PostgreSQL version: 17.12.
- Existing hosted schema: 33 public tables; RLS enabled on all 33 at the last audit.
- Hosted migration history has existing migrations through `20261224103824_add_admin_product_branch_stock_editor_v2_15_0`.
- No hosted schema changes are made by this setup commit.
