-- Explicit cluster-level role restoration plan for the isolated fixture only.
-- No passwords, login attributes, elevated capabilities, or production roles.
CREATE ROLE kp_fixture_owner NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE ROLE kp_fixture_reader NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE ROLE kp_fixture_member NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
GRANT kp_fixture_reader TO kp_fixture_member WITH INHERIT TRUE, SET TRUE GRANTED BY supabase_admin;
