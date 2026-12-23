# Northstar Global ERP — v2.13.2

This is the GitHub repository for the Northstar Global ERP Accounting & Inventory project.

## Repository status
The repository has been initialized and access verified. The complete v2.13.2 QA-hardening source package has **not yet been uploaded**. The source package is available in the ChatGPT conversation as:

`Northstar_Global_ERP_Accounting_Inventory_v2_13_2_QA_Hardening.zip`

The package includes the browser frontend, database migration files and history, release notes, and QA results. Its SHA-256 is:

`6d73924cd1fe9a35660b64976571da8fdc006aec4f6eb3bf55873bdc3c9bfa2c`

## Release notes and checks
After the source package is added, review `RELEASE-NOTES-v2_13_2.txt` and `TEST-RESULTS.txt` before deployment.

## Important
- Do not replay historical live-only migrations against the already-updated connected Supabase database.
- Authenticated browser end-to-end testing and accountant sign-off remain outstanding.
- Supabase Auth leaked-password protection must be enabled by a project administrator.
- VAT201 classification/recoverability and IAS 7 presentation require accountant review before statutory filing.
