-- Explicit cluster-level role restoration plan for the isolated fixture only.
-- No passwords, login attributes, elevated capabilities, or production roles.
CREATE ROLE kp_fixture_owner NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE ROLE kp_fixture_reader NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE ROLE kp_fixture_member NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;

-- The isolated executor must be able to SET ROLE to fixture owners/grantors.
GRANT kp_fixture_owner TO supabase_admin;
GRANT kp_fixture_reader TO supabase_admin;
GRANT kp_fixture_member TO supabase_admin;
GRANT kp_fixture_reader TO kp_fixture_member WITH INHERIT TRUE, SET TRUE GRANTED BY supabase_admin;
