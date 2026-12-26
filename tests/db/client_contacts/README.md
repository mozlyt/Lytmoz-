# Client contacts and email bridge checks

Runs `supabase/migrations/20261226130000_client_contacts.sql` on a throw-away local PostgreSQL 16 with a small stand-in
for the tables it touches (`stub.sql`), then `test.sql` checks who a client can message and how emails are routed.

```sh
createdb cc_test
psql -d cc_test -f tests/db/client_contacts/stub.sql
psql -d cc_test -f supabase/migrations/20261226130000_client_contacts.sql
psql -d cc_test -v ON_ERROR_STOP=1 -f tests/db/client_contacts/test.sql   # ends with ALL PASSED
```

Never run these against the live project.
