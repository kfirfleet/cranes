# יומן מנופים (kfirfleet/cranes)

Hebrew RTL phone app for bucket-crane work days and the crane companies' invoices. Same way of working with the user as in `kfirfleet/fleet` (CLAUDE.md there): Hebrew only, one tiny step at a time.

- `index.html` is the whole app. `supabase.js` is supabase-js 2.45.4 (UMD), stored here on purpose. GitHub Pages: https://kfirfleet.github.io/cranes/
- Backend: the fleet app's Supabase project, tables `crane_*`, private bucket `crane-invoices`. `setup.sql` holds all of it and is safe to run again.
- Access comes only from `crane_users` (`manager` or `office`). A signed-in user who is not in it sees nothing. Office: reads days, adds and edits invoices, no deleting. Keep every rule in the database, not only in the page.
- An invoice holds its days in `day_ids`. Its net amount must equal the sum of those days, otherwise it is shown as "תקלה". Never prefill the amount or date of a new invoice.
- This repository is public: never commit records, invoices, emails, passwords or secret keys. The publishable key in `index.html` is meant to be public.
