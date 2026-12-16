# Production relation DDL catalogue — batch 24 (relations 1–5)

- Capture date: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Branch: `fix/production-baseline-reconciliation`
- Scope: five named marketplace relations; PostgreSQL catalogue metadata only.
- Query mode: read-only SELECT. No application rows queried.
- This is a structured catalogue extract, not pg_dump output or a complete baseline.

## Exact query

```sql
select n.nspname schema_name,c.relname,
       pg_get_userbyid(c.relowner) owner_name,
       c.relrowsecurity,c.relforcerowsecurity,
       pg_get_viewdef(c.oid,true) view_definition,
       coalesce((select jsonb_agg(jsonb_build_object(
         'name',con.conname,'type',con.contype,'validated',con.convalidated,
         'definition',pg_get_constraintdef(con.oid,true)) order by con.conname)
         from pg_constraint con where con.conrelid=c.oid),'[]'::jsonb) constraints,
       coalesce((select jsonb_agg(jsonb_build_object(
         'name',i.relname,'definition',pg_get_indexdef(ix.indexrelid))
         order by i.relname)
         from pg_index ix join pg_class i on i.oid=ix.indexrelid
         where ix.indrelid=c.oid),'[]'::jsonb) indexes,
       coalesce((select jsonb_agg(jsonb_build_object(
         'name',p.polname,'command',p.polcmd,'permissive',p.polpermissive,
         'roles',p.polroles,'using',pg_get_expr(p.polqual,p.polrelid),
         'check',pg_get_expr(p.polwithcheck,p.polrelid)) order by p.polname)
         from pg_policy p where p.polrelid=c.oid),'[]'::jsonb) policies,
       coalesce((select jsonb_agg(jsonb_build_object(
         'name',t.tgname,'enabled',t.tgenabled,
         'definition',pg_get_triggerdef(t.oid,true)) order by t.tgname)
         from pg_trigger t where t.tgrelid=c.oid and not t.tgisinternal),
         '[]'::jsonb) triggers
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where (n.nspname='public' and c.relname in
 ('kp_categories','kp_creator_applications','kp_creator_members'))
   or (n.nspname='private' and c.relname in
 ('kp_marketplace_admins','kp_creator_application_notes'))
order by n.nspname,c.relname;
```

## Captured relation metadata

All five relations are owned by `postgres`, have RLS enabled, and do not FORCE RLS.

### private.kp_creator_application_notes
Constraints:
- `kp_creator_application_notes_application_id_fkey`: FOREIGN KEY (application_id) REFERENCES kp_creator_applications(id) ON DELETE RESTRICT
- `kp_creator_application_notes_note_check`: CHECK (char_length(btrim(note)) >= 1 AND char_length(btrim(note)) <= 2000)
- `kp_creator_application_notes_pkey`: PRIMARY KEY (id)
- `kp_creator_application_notes_reviewer_user_id_fkey`: FOREIGN KEY (reviewer_user_id) REFERENCES auth.users(id) ON DELETE RESTRICT

Indexes:
- `kp_creator_application_notes_pkey`: CREATE UNIQUE INDEX ... USING btree (id)

Policies: none returned. Non-internal triggers: none returned.

### private.kp_marketplace_admins
Constraints:
- `kp_marketplace_admins_created_by_fkey`: FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE RESTRICT
- `kp_marketplace_admins_pkey`: PRIMARY KEY (user_id)
- `kp_marketplace_admins_role_check`: CHECK (role = ANY (ARRAY['operations'::text, 'finance'::text, 'moderator'::text, 'superadmin'::text]))
- `kp_marketplace_admins_user_id_fkey`: FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE RESTRICT

Index:
- `kp_marketplace_admins_pkey`: CREATE UNIQUE INDEX ... USING btree (user_id)

Policies: none returned. Non-internal triggers: none returned.

### public.kp_categories
Constraints:
- `kp_categories_name_check`: CHECK (char_length(btrim(name)) >= 2 AND char_length(btrim(name)) <= 80)
- `kp_categories_parent_id_fkey`: FOREIGN KEY (parent_id) REFERENCES kp_categories(id) ON DELETE RESTRICT
- `kp_categories_pkey`: PRIMARY KEY (id)
- `kp_categories_slug_check`: CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'::text)
- `kp_categories_slug_key`: UNIQUE (slug)

Indexes:
- `kp_categories_pkey`: CREATE UNIQUE INDEX ... USING btree (id)
- `kp_categories_slug_key`: CREATE UNIQUE INDEX ... USING btree (slug)

Policy:
- `kp_categories_active_read`: permissive SELECT; roles OIDs 16480 and 16481; USING `active`; no WITH CHECK.

Non-internal triggers: none returned.

### public.kp_creator_applications
Constraints:
- `kp_creator_applications_applicant_user_id_fkey`: FOREIGN KEY (applicant_user_id) REFERENCES auth.users(id) ON DELETE RESTRICT
- `kp_creator_applications_applicant_user_id_key`: UNIQUE (applicant_user_id)
- `kp_creator_applications_bio_check`: CHECK (char_length(btrim(bio)) >= 20 AND char_length(btrim(bio)) <= 1200)
- `kp_creator_applications_business_name_check`: CHECK (business_name IS NULL OR char_length(btrim(business_name)) <= 120)
- `kp_creator_applications_category_check`: CHECK (char_length(btrim(category)) >= 2 AND char_length(btrim(category)) <= 80)
- `kp_creator_applications_check`: CHECK (status = 'submitted'::text AND reviewer_user_id IS NULL AND reviewed_at IS NULL OR (status = ANY (ARRAY['under_review'::text, 'approved'::text, 'rejected'::text, 'withdrawn'::text])) AND reviewer_user_id IS NOT NULL AND reviewed_at IS NOT NULL)
- `kp_creator_applications_display_name_check`: CHECK (char_length(btrim(display_name)) >= 2 AND char_length(btrim(display_name)) <= 100)
- `kp_creator_applications_location_label_check`: CHECK (location_label IS NULL OR char_length(btrim(location_label)) <= 120)
- `kp_creator_applications_pkey`: PRIMARY KEY (id)
- `kp_creator_applications_public_link_check`: CHECK (public_link IS NULL OR char_length(public_link) <= 500)
- `kp_creator_applications_reviewer_user_id_fkey`: FOREIGN KEY (reviewer_user_id) REFERENCES auth.users(id) ON DELETE RESTRICT
- `kp_creator_applications_status_check`: CHECK (status = ANY (ARRAY['submitted'::text, 'under_review'::text, 'approved'::text, 'rejected'::text, 'withdrawn'::text]))

Indexes:
- `kp_creator_applications_applicant_user_id_key`: UNIQUE btree (applicant_user_id)
- `kp_creator_applications_pkey`: UNIQUE btree (id)
- `kp_creator_applications_review_idx`: btree (status, created_at)

Policies:
- `kp_applicant_or_admin_read_applications`: permissive SELECT; role OID 16481; USING `((applicant_user_id = ( SELECT auth.uid() AS uid)) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin))`.
- `kp_applicant_submit`: permissive INSERT; role OID 16481; WITH CHECK `((applicant_user_id = ( SELECT auth.uid() AS uid)) AND (status = 'submitted'::text) AND (reviewer_user_id IS NULL) AND (reviewed_at IS NULL))`.

Non-internal triggers: none returned.

### public.kp_creator_members
Constraints:
- `kp_creator_members_creator_id_fkey`: FOREIGN KEY (creator_id) REFERENCES kp_creators(id) ON DELETE RESTRICT
- `kp_creator_members_membership_role_check`: CHECK (membership_role = ANY (ARRAY['owner'::text, 'manager'::text, 'fulfilment'::text]))
- `kp_creator_members_pkey`: PRIMARY KEY (creator_id, user_id)
- `kp_creator_members_status_check`: CHECK (status = ANY (ARRAY['invited'::text, 'active'::text, 'suspended'::text]))
- `kp_creator_members_user_id_fkey`: FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE RESTRICT

Indexes:
- `kp_creator_members_pkey`: UNIQUE btree (creator_id, user_id)
- `kp_creator_members_user_idx`: btree (user_id, status)

Policy:
- `kp_creator_membership_read`: permissive SELECT; role OID 16481; USING `((user_id = ( SELECT auth.uid() AS uid)) OR private.kp_is_creator_member(creator_id) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin))`.

Non-internal triggers: none returned.

## Completeness and verification boundary

- This batch captures five relations only. Six marketplace relations remain for the same exact DDL catalogue query.
- The returned constraint records were marked validated.
- Index definitions are abbreviated above where the returned full definition differs only by the index name/table prefix; full `pg_get_indexdef` strings were returned in the SQL result but should be retained verbatim in the final raw export.
- Policy role identifiers are catalogue OIDs, not role names; resolve against `pg_roles` in a separate capture before treating this as a reconstructable policy script.
- The query captures relation-level constraints, indexes, policies and non-internal triggers, but not complete CREATE TABLE statements, grants/default privileges, function bodies, dependencies or extension installation state.
- This artifact is not a complete schema dump or a PostgreSQL 17.11 replay fixture.
- No SHA-256 checksum is asserted.