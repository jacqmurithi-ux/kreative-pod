-- Deliberately narrow positive-path source fixture.
CREATE SCHEMA kp_positive;
CREATE TYPE kp_positive.item_state AS ENUM ('draft', 'live');
CREATE SEQUENCE kp_positive.item_id_seq AS bigint INCREMENT BY 1 MINVALUE 1 MAXVALUE 9223372036854775807 START WITH 1 CACHE 1 NO CYCLE;
CREATE TABLE kp_positive.items (
  id bigint DEFAULT nextval('kp_positive.item_id_seq'::regclass) NOT NULL,
  state kp_positive.item_state NOT NULL,
  label text NOT NULL,
  CONSTRAINT items_pkey PRIMARY KEY (id),
  CONSTRAINT items_label_nonempty CHECK (length(label) > 0)
) USING heap;
ALTER SEQUENCE kp_positive.item_id_seq OWNED BY kp_positive.items.id;
CREATE INDEX items_label_idx ON kp_positive.items USING btree (label);
CREATE FUNCTION kp_positive.item_count() RETURNS bigint LANGUAGE sql STABLE AS $function$ SELECT count(*) FROM kp_positive.items $function$;
CREATE VIEW kp_positive.live_items AS
  SELECT id, label FROM kp_positive.items WHERE state = 'live'::kp_positive.item_state;
ALTER TABLE kp_positive.items ENABLE ROW LEVEL SECURITY;
ALTER TABLE kp_positive.items FORCE ROW LEVEL SECURITY;
CREATE POLICY items_public_read ON kp_positive.items
  AS PERMISSIVE FOR SELECT TO PUBLIC USING (state = 'live'::kp_positive.item_state);
CREATE VIEW kp_positive.a_live_items_summary AS
  SELECT id, label FROM kp_positive.live_items;

-- Explicit ownership restoration for the isolated role/owner fixture.
ALTER TYPE kp_positive.item_state OWNER TO kp_fixture_owner;
ALTER TABLE kp_positive.items OWNER TO kp_fixture_owner;
ALTER SEQUENCE kp_positive.item_id_seq OWNER TO kp_fixture_owner;
ALTER VIEW kp_positive.live_items OWNER TO kp_fixture_owner;
ALTER VIEW kp_positive.a_live_items_summary OWNER TO kp_fixture_owner;
ALTER FUNCTION kp_positive.item_count() OWNER TO kp_fixture_owner;
ALTER SCHEMA kp_positive OWNER TO kp_fixture_owner;
SET ROLE kp_fixture_owner;
GRANT USAGE ON SCHEMA kp_positive TO kp_fixture_reader;
GRANT SELECT ON TABLE kp_positive.items TO kp_fixture_reader WITH GRANT OPTION;
RESET ROLE;
SET ROLE kp_fixture_reader;
GRANT SELECT ON TABLE kp_positive.items TO kp_fixture_member;
RESET ROLE;
SET ROLE kp_fixture_owner;
GRANT USAGE ON SCHEMA kp_positive TO kp_fixture_reader;
GRANT USAGE ON TYPE kp_positive.item_state TO kp_fixture_reader;
GRANT USAGE ON SEQUENCE kp_positive.item_id_seq TO kp_fixture_reader;
GRANT UPDATE (label) ON TABLE kp_positive.items TO kp_fixture_reader;
GRANT EXECUTE ON FUNCTION kp_positive.item_count() TO kp_fixture_reader;
RESET ROLE;

SET ROLE kp_fixture_owner;
ALTER DEFAULT PRIVILEGES IN SCHEMA kp_positive GRANT SELECT ON TABLES TO kp_fixture_reader;
RESET ROLE;
