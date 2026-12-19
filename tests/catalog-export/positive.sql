-- Deliberately narrow positive-path source fixture.
CREATE ROLE kp_positive_owner NOLOGIN;
CREATE SCHEMA kp_positive AUTHORIZATION kp_positive_owner;
SET ROLE kp_positive_owner;
CREATE TYPE kp_positive.item_state AS ENUM ('draft', 'live');
CREATE SEQUENCE kp_positive.item_id_seq AS bigint INCREMENT BY 1 MINVALUE 1 MAXVALUE 9223372036854775807 START WITH 1 CACHE 1 NO CYCLE;
CREATE TABLE kp_positive.items (
  id bigint DEFAULT nextval('kp_positive.item_id_seq'::regclass) NOT NULL,
  state kp_positive.item_state NOT NULL,
  label text NOT NULL,
  CONSTRAINT items_pkey PRIMARY KEY (id),
  CONSTRAINT items_label_nonempty CHECK (length(label) > 0)
) USING heap;
CREATE INDEX items_label_idx ON kp_positive.items USING btree (label);
CREATE VIEW kp_positive.live_items AS
  SELECT id, label FROM kp_positive.items WHERE state = 'live'::kp_positive.item_state;
ALTER TABLE kp_positive.items ENABLE ROW LEVEL SECURITY;
ALTER TABLE kp_positive.items FORCE ROW LEVEL SECURITY;
CREATE POLICY items_public_read ON kp_positive.items
  AS PERMISSIVE FOR SELECT TO PUBLIC USING (state = 'live'::kp_positive.item_state);
RESET ROLE;
