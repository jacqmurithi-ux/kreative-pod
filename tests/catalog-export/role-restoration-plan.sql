-- Explicit cluster-level role restoration plan for the isolated fixture only.
-- No passwords, login attributes, elevated capabilities, or production roles.
CREATE ROLE kp_fixture_owner NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE ROLE kp_fixture_reader NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE ROLE kp_fixture_member NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
GRANT kp_fixture_reader TO kp_fixture_member WITH INHERIT TRUE, SET TRUE GRANTED BY postgres;

-- Bootstrap executor memberships let the isolated fixture exercise SET ROLE
-- without weakening the roles themselves or changing any production grants.
GRANT kp_fixture_owner TO postgres WITH ADMIN OPTION GRANTED BY postgres;
GRANT kp_fixture_reader TO postgres WITH ADMIN OPTION GRANTED BY postgres;
GRANT kp_fixture_member TO postgres WITH ADMIN OPTION GRANTED BY postgres;
