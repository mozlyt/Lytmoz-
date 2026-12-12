-- Database size against the Supabase free plan's 500 MB database limit (Governance Code F5.6).
select pg_database_size(current_database()) as bytes;
