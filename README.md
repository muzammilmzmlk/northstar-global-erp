# Northstar Global ERP — Accounting Integration v2.13.1

This repository is the source home for Northstar Global ERP. The current packaged QA-hardening release is v2.13.2.

## Included application
- Browser frontend: `index.html`, `src/app.js`, `src/style.css`
- Database migrations and live migration history: `database/`
- Browser smoke test: `tests/browser-smoke.py`
- Release notes and QA results: `RELEASE-NOTES-v2_13_2.txt`, `TEST-RESULTS.txt`

## Run
1. Serve the project folder over HTTP (for example, `python3 -m http.server 4173`).
2. Open `index.html` in a browser.
3. Sign in with an authorized Supabase user. Supabase project URL and publishable key are configured in the frontend.

## Current release
v2.13.2 — QA hardening. See `RELEASE-NOTES-v2_13_2.txt` and `TEST-RESULTS.txt` for verification scope and outstanding items.

## Important
- Do not replay historical live-only migrations against the already-updated connected Supabase database. Follow `database/LIVE-MIGRATIONS-v2_13.txt`.
- Authenticated browser end-to-end testing and accountant sign-off remain outstanding.
- Supabase Auth leaked-password protection must be enabled by a project administrator.
- VAT201 classification/recoverability and IAS 7 presentation require accountant review before statutory filing.
