-- Run after Alembic migrations with a database administrator.
BEGIN;
SET LOCAL lock_timeout = '5s';
REVOKE INSERT, UPDATE, DELETE ON TABLE public.alembic_version FROM chess_app;
GRANT SELECT ON TABLE public.alembic_version TO chess_app;
COMMIT;
