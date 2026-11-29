-- ============================================================================
-- MemberJunction PostgreSQL Migration
-- Converted from SQL Server using TypeScript conversion pipeline
-- ============================================================================

-- Extensions
-- None required: UUID defaults use the built-in gen_random_uuid() (PostgreSQL 13+).

-- Schema
--
-- The schema name is emitted UNQUOTED, so PostgreSQL folds it to lowercase. That is deliberate and
-- self-consistent: everything downstream in a converted migration refers to it unquoted too, so
-- both definition and lookup land on the same folded name.
--
-- DOWNSTREAM NOTE for the build engineer: a PostgreSQL database that was populated by an EARLIER
-- converter — one that emitted a quoted, case-preserved name — already holds that mixed-case
-- schema: for a target named MySchema_Name, the quoted "MySchema_Name". Re-converting against
-- that database creates a SECOND, empty schema myschema_name rather than reusing the existing
-- one, because IF NOT EXISTS compares the folded name and finds no match. The repo's own committed
-- migrations-pg files are unaffected (the only quoted CREATE SCHEMAs there are the four pg_dump
-- baselines, which this path does not produce), so this is an open-app / downstream concern, not
-- one for this repo's Flyway history.
CREATE SCHEMA IF NOT EXISTS __mj_BizAppsReferrals;
SET search_path TO __mj_BizAppsReferrals, public;

-- Ensure backslashes in string literals are treated literally (not as escape sequences)
SET standard_conforming_strings = on;

-- NOTE: Earlier converter versions made INTEGER to BOOLEAN cast implicit by
-- modifying the system catalog so SS-style INSERT INTO bool_col VALUES (1)
-- would work. That modification required pg_catalog write privileges, which
-- managed PG (RDS, Aurora, Cloud SQL, Azure) does not grant. As of v5.30 all
-- bulk INSERTs are emitted with native TRUE/FALSE values directly, so the
-- cast modification is no longer needed. Removed to support managed-PG
-- installs out of the box.


-- ===================== DDL: Tables, PKs, Indexes =====================

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 WHERE (SELECT "TOP" 1 "ID" FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'D1000001-0000-0000-0000-000000000011' AND "Name" = 'ProfessionalProfileID') IS NULL
    ) THEN
        "EXEC" ${mjSchema}."spUpdateEntityFieldRelatedEntityNameFieldMap" @"EntityFieldID"=(SELECT "TOP" 1 "ID" FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'D1000001-0000-0000-0000-000000000011' AND "Name" = 'ProfessionalProfileID'), @"RelatedEntityNameFieldMap"='ProfessionalProfile';
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 WHERE (SELECT "TOP" 1 "ID" FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'D1000001-0000-0000-0000-000000000011' AND "Name" = 'JurisdictionID') IS NULL
    ) THEN
        "EXEC" ${mjSchema}."spUpdateEntityFieldRelatedEntityNameFieldMap" @"EntityFieldID"=(SELECT "TOP" 1 "ID" FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'D1000001-0000-0000-0000-000000000011' AND "Name" = 'JurisdictionID'), @"RelatedEntityNameFieldMap"='Jurisdiction';
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 WHERE (SELECT "TOP" 1 "ID" FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'D1000001-0000-0000-0000-000000000011' AND "Name" = 'VerifiedByPersonID') IS NULL
    ) THEN
        "EXEC" ${mjSchema}."spUpdateEntityFieldRelatedEntityNameFieldMap" @"EntityFieldID"=(SELECT "TOP" 1 "ID" FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'D1000001-0000-0000-0000-000000000011' AND "Name" = 'VerifiedByPersonID'), @"RelatedEntityNameFieldMap"='VerifiedByPerson';
    END IF;
END $$;


-- ===================== Views =====================

DO $do$
DECLARE
  v_target_schema CONSTANT TEXT := '__mj_BizAppsReferrals';
  v_target_name CONSTANT TEXT := 'vwConflictCheckParties';
  vsql CONSTANT TEXT := $vsql$CREATE OR REPLACE VIEW __mj_BizAppsReferrals."vwConflictCheckParties"
AS SELECT
    c.*,
    "mjBizAppsReferralsReferralRequest_ReferralRequestID"."RequestNumber" AS "ReferralRequest"
FROM
    __mj_BizAppsReferrals."ConflictCheckParty" AS c
LEFT OUTER JOIN
    __mj_BizAppsReferrals."ReferralRequest" AS "mjBizAppsReferralsReferralRequest_ReferralRequestID"
  ON
    c."ReferralRequestID" = "mjBizAppsReferralsReferralRequest_ReferralRequestID"."ID"$vsql$;
  v_target_oid OID;
  v_dep RECORD;
  v_captured JSONB[] := ARRAY[]::JSONB[];
  v_n INTEGER;
BEGIN
  EXECUTE vsql;
EXCEPTION WHEN invalid_table_definition THEN
  -- Column list changed; need CASCADE. Preserve dependent views first.
  SELECT c.oid INTO v_target_oid
  FROM pg_class c JOIN pg_namespace n ON c.relnamespace = n.oid
  WHERE n.nspname = v_target_schema AND c.relname = v_target_name AND c.relkind = 'v';
  IF v_target_oid IS NOT NULL THEN
    FOR v_dep IN
      WITH RECURSIVE deps AS (
        SELECT c.oid, c.relname AS name, n.nspname AS schema, 1 AS depth
        FROM pg_rewrite r
        JOIN pg_depend d ON d.objid = r.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE d.refobjid = v_target_oid AND d.deptype = 'n'
          AND c.oid <> v_target_oid AND c.relkind = 'v'
        UNION
        SELECT c.oid, c.relname, n.nspname, p.depth + 1
        FROM deps p
        JOIN pg_rewrite r ON TRUE
        JOIN pg_depend d ON d.objid = r.oid AND d.refobjid = p.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE c.relkind = 'v' AND c.oid <> p.oid
      )
      SELECT oid, name, schema, MAX(depth) AS max_depth,
             pg_catalog.pg_get_viewdef(oid, true) AS viewdef
      FROM deps GROUP BY oid, name, schema
      ORDER BY MAX(depth) ASC
    LOOP
      v_captured := v_captured || jsonb_build_object(
        'schema', v_dep.schema, 'name', v_dep.name, 'def', v_dep.viewdef);
    END LOOP;
  END IF;
  EXECUTE format('DROP VIEW IF EXISTS %I.%I CASCADE', v_target_schema, v_target_name);
  EXECUTE vsql;
  IF v_captured IS NOT NULL AND array_length(v_captured, 1) > 0 THEN
    FOR v_n IN 1..array_length(v_captured, 1) LOOP
      BEGIN
        EXECUTE format('CREATE VIEW %I.%I AS %s',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', v_captured[v_n]->>'def');
      EXCEPTION WHEN others THEN
        RAISE WARNING 'Could not restore dependent view %.%: %',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', SQLERRM;
      END;
    END LOOP;
  END IF;
END;
$do$;

DO $do$
DECLARE
  v_target_schema CONSTANT TEXT := '__mj_BizAppsReferrals';
  v_target_name CONSTANT TEXT := 'vwProfessionalAvailabilityWindows';
  vsql CONSTANT TEXT := $vsql$CREATE OR REPLACE VIEW __mj_BizAppsReferrals."vwProfessionalAvailabilityWindows"
AS SELECT
    p.*,
    "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"."DisplayName" AS "ProfessionalProfile"
FROM
    __mj_BizAppsReferrals."ProfessionalAvailabilityWindow" AS p
LEFT OUTER JOIN
    __mj_BizAppsReferrals."ProfessionalProfile" AS "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"
  ON
    p."ProfessionalProfileID" = "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"."ID"$vsql$;
  v_target_oid OID;
  v_dep RECORD;
  v_captured JSONB[] := ARRAY[]::JSONB[];
  v_n INTEGER;
BEGIN
  EXECUTE vsql;
EXCEPTION WHEN invalid_table_definition THEN
  -- Column list changed; need CASCADE. Preserve dependent views first.
  SELECT c.oid INTO v_target_oid
  FROM pg_class c JOIN pg_namespace n ON c.relnamespace = n.oid
  WHERE n.nspname = v_target_schema AND c.relname = v_target_name AND c.relkind = 'v';
  IF v_target_oid IS NOT NULL THEN
    FOR v_dep IN
      WITH RECURSIVE deps AS (
        SELECT c.oid, c.relname AS name, n.nspname AS schema, 1 AS depth
        FROM pg_rewrite r
        JOIN pg_depend d ON d.objid = r.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE d.refobjid = v_target_oid AND d.deptype = 'n'
          AND c.oid <> v_target_oid AND c.relkind = 'v'
        UNION
        SELECT c.oid, c.relname, n.nspname, p.depth + 1
        FROM deps p
        JOIN pg_rewrite r ON TRUE
        JOIN pg_depend d ON d.objid = r.oid AND d.refobjid = p.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE c.relkind = 'v' AND c.oid <> p.oid
      )
      SELECT oid, name, schema, MAX(depth) AS max_depth,
             pg_catalog.pg_get_viewdef(oid, true) AS viewdef
      FROM deps GROUP BY oid, name, schema
      ORDER BY MAX(depth) ASC
    LOOP
      v_captured := v_captured || jsonb_build_object(
        'schema', v_dep.schema, 'name', v_dep.name, 'def', v_dep.viewdef);
    END LOOP;
  END IF;
  EXECUTE format('DROP VIEW IF EXISTS %I.%I CASCADE', v_target_schema, v_target_name);
  EXECUTE vsql;
  IF v_captured IS NOT NULL AND array_length(v_captured, 1) > 0 THEN
    FOR v_n IN 1..array_length(v_captured, 1) LOOP
      BEGIN
        EXECUTE format('CREATE VIEW %I.%I AS %s',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', v_captured[v_n]->>'def');
      EXCEPTION WHEN others THEN
        RAISE WARNING 'Could not restore dependent view %.%: %',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', SQLERRM;
      END;
    END LOOP;
  END IF;
END;
$do$;

DO $do$
DECLARE
  v_target_schema CONSTANT TEXT := '__mj_BizAppsReferrals';
  v_target_name CONSTANT TEXT := 'vwProfessionalCredentials';
  vsql CONSTANT TEXT := $vsql$CREATE OR REPLACE VIEW __mj_BizAppsReferrals."vwProfessionalCredentials"
AS SELECT
    p.*,
    "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"."DisplayName" AS "ProfessionalProfile",
    "mjBizAppsReferralsJurisdiction_JurisdictionID"."Name" AS "Jurisdiction",
    "mjBizAppsCommonPerson_VerifiedByPersonID"."DisplayName" AS "VerifiedByPerson"
FROM
    __mj_BizAppsReferrals."ProfessionalCredential" AS p
LEFT OUTER JOIN
    __mj_BizAppsReferrals."ProfessionalProfile" AS "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"
  ON
    p."ProfessionalProfileID" = "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"."ID"
LEFT OUTER JOIN
    __mj_BizAppsReferrals."Jurisdiction" AS "mjBizAppsReferralsJurisdiction_JurisdictionID"
  ON
    p."JurisdictionID" = "mjBizAppsReferralsJurisdiction_JurisdictionID"."ID"
LEFT OUTER JOIN
    __mj_BizAppsCommon."Person" AS "mjBizAppsCommonPerson_VerifiedByPersonID"
  ON
    p."VerifiedByPersonID" = "mjBizAppsCommonPerson_VerifiedByPersonID"."ID"$vsql$;
  v_target_oid OID;
  v_dep RECORD;
  v_captured JSONB[] := ARRAY[]::JSONB[];
  v_n INTEGER;
BEGIN
  EXECUTE vsql;
EXCEPTION WHEN invalid_table_definition THEN
  -- Column list changed; need CASCADE. Preserve dependent views first.
  SELECT c.oid INTO v_target_oid
  FROM pg_class c JOIN pg_namespace n ON c.relnamespace = n.oid
  WHERE n.nspname = v_target_schema AND c.relname = v_target_name AND c.relkind = 'v';
  IF v_target_oid IS NOT NULL THEN
    FOR v_dep IN
      WITH RECURSIVE deps AS (
        SELECT c.oid, c.relname AS name, n.nspname AS schema, 1 AS depth
        FROM pg_rewrite r
        JOIN pg_depend d ON d.objid = r.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE d.refobjid = v_target_oid AND d.deptype = 'n'
          AND c.oid <> v_target_oid AND c.relkind = 'v'
        UNION
        SELECT c.oid, c.relname, n.nspname, p.depth + 1
        FROM deps p
        JOIN pg_rewrite r ON TRUE
        JOIN pg_depend d ON d.objid = r.oid AND d.refobjid = p.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE c.relkind = 'v' AND c.oid <> p.oid
      )
      SELECT oid, name, schema, MAX(depth) AS max_depth,
             pg_catalog.pg_get_viewdef(oid, true) AS viewdef
      FROM deps GROUP BY oid, name, schema
      ORDER BY MAX(depth) ASC
    LOOP
      v_captured := v_captured || jsonb_build_object(
        'schema', v_dep.schema, 'name', v_dep.name, 'def', v_dep.viewdef);
    END LOOP;
  END IF;
  EXECUTE format('DROP VIEW IF EXISTS %I.%I CASCADE', v_target_schema, v_target_name);
  EXECUTE vsql;
  IF v_captured IS NOT NULL AND array_length(v_captured, 1) > 0 THEN
    FOR v_n IN 1..array_length(v_captured, 1) LOOP
      BEGIN
        EXECUTE format('CREATE VIEW %I.%I AS %s',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', v_captured[v_n]->>'def');
      EXCEPTION WHEN others THEN
        RAISE WARNING 'Could not restore dependent view %.%: %',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', SQLERRM;
      END;
    END LOOP;
  END IF;
END;
$do$;

DO $do$
DECLARE
  v_target_schema CONSTANT TEXT := '__mj_BizAppsReferrals';
  v_target_name CONSTANT TEXT := 'vwProfessionalJurisdictions';
  vsql CONSTANT TEXT := $vsql$CREATE OR REPLACE VIEW __mj_BizAppsReferrals."vwProfessionalJurisdictions"
AS SELECT
    p.*,
    "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"."DisplayName" AS "ProfessionalProfile",
    "mjBizAppsReferralsJurisdiction_JurisdictionID"."Name" AS "Jurisdiction"
FROM
    __mj_BizAppsReferrals."ProfessionalJurisdiction" AS p
LEFT OUTER JOIN
    __mj_BizAppsReferrals."ProfessionalProfile" AS "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"
  ON
    p."ProfessionalProfileID" = "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"."ID"
LEFT OUTER JOIN
    __mj_BizAppsReferrals."Jurisdiction" AS "mjBizAppsReferralsJurisdiction_JurisdictionID"
  ON
    p."JurisdictionID" = "mjBizAppsReferralsJurisdiction_JurisdictionID"."ID"$vsql$;
  v_target_oid OID;
  v_dep RECORD;
  v_captured JSONB[] := ARRAY[]::JSONB[];
  v_n INTEGER;
BEGIN
  EXECUTE vsql;
EXCEPTION WHEN invalid_table_definition THEN
  -- Column list changed; need CASCADE. Preserve dependent views first.
  SELECT c.oid INTO v_target_oid
  FROM pg_class c JOIN pg_namespace n ON c.relnamespace = n.oid
  WHERE n.nspname = v_target_schema AND c.relname = v_target_name AND c.relkind = 'v';
  IF v_target_oid IS NOT NULL THEN
    FOR v_dep IN
      WITH RECURSIVE deps AS (
        SELECT c.oid, c.relname AS name, n.nspname AS schema, 1 AS depth
        FROM pg_rewrite r
        JOIN pg_depend d ON d.objid = r.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE d.refobjid = v_target_oid AND d.deptype = 'n'
          AND c.oid <> v_target_oid AND c.relkind = 'v'
        UNION
        SELECT c.oid, c.relname, n.nspname, p.depth + 1
        FROM deps p
        JOIN pg_rewrite r ON TRUE
        JOIN pg_depend d ON d.objid = r.oid AND d.refobjid = p.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE c.relkind = 'v' AND c.oid <> p.oid
      )
      SELECT oid, name, schema, MAX(depth) AS max_depth,
             pg_catalog.pg_get_viewdef(oid, true) AS viewdef
      FROM deps GROUP BY oid, name, schema
      ORDER BY MAX(depth) ASC
    LOOP
      v_captured := v_captured || jsonb_build_object(
        'schema', v_dep.schema, 'name', v_dep.name, 'def', v_dep.viewdef);
    END LOOP;
  END IF;
  EXECUTE format('DROP VIEW IF EXISTS %I.%I CASCADE', v_target_schema, v_target_name);
  EXECUTE vsql;
  IF v_captured IS NOT NULL AND array_length(v_captured, 1) > 0 THEN
    FOR v_n IN 1..array_length(v_captured, 1) LOOP
      BEGIN
        EXECUTE format('CREATE VIEW %I.%I AS %s',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', v_captured[v_n]->>'def');
      EXCEPTION WHEN others THEN
        RAISE WARNING 'Could not restore dependent view %.%: %',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', SQLERRM;
      END;
    END LOOP;
  END IF;
END;
$do$;

DO $do$
DECLARE
  v_target_schema CONSTANT TEXT := '__mj_BizAppsReferrals';
  v_target_name CONSTANT TEXT := 'vwProfessionalPracticeAreas';
  vsql CONSTANT TEXT := $vsql$CREATE OR REPLACE VIEW __mj_BizAppsReferrals."vwProfessionalPracticeAreas"
AS SELECT
    p.*,
    "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"."DisplayName" AS "ProfessionalProfile",
    "mjBizAppsReferralsPracticeArea_PracticeAreaID"."Name" AS "PracticeArea"
FROM
    __mj_BizAppsReferrals."ProfessionalPracticeArea" AS p
LEFT OUTER JOIN
    __mj_BizAppsReferrals."ProfessionalProfile" AS "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"
  ON
    p."ProfessionalProfileID" = "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"."ID"
LEFT OUTER JOIN
    __mj_BizAppsReferrals."PracticeArea" AS "mjBizAppsReferralsPracticeArea_PracticeAreaID"
  ON
    p."PracticeAreaID" = "mjBizAppsReferralsPracticeArea_PracticeAreaID"."ID"$vsql$;
  v_target_oid OID;
  v_dep RECORD;
  v_captured JSONB[] := ARRAY[]::JSONB[];
  v_n INTEGER;
BEGIN
  EXECUTE vsql;
EXCEPTION WHEN invalid_table_definition THEN
  -- Column list changed; need CASCADE. Preserve dependent views first.
  SELECT c.oid INTO v_target_oid
  FROM pg_class c JOIN pg_namespace n ON c.relnamespace = n.oid
  WHERE n.nspname = v_target_schema AND c.relname = v_target_name AND c.relkind = 'v';
  IF v_target_oid IS NOT NULL THEN
    FOR v_dep IN
      WITH RECURSIVE deps AS (
        SELECT c.oid, c.relname AS name, n.nspname AS schema, 1 AS depth
        FROM pg_rewrite r
        JOIN pg_depend d ON d.objid = r.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE d.refobjid = v_target_oid AND d.deptype = 'n'
          AND c.oid <> v_target_oid AND c.relkind = 'v'
        UNION
        SELECT c.oid, c.relname, n.nspname, p.depth + 1
        FROM deps p
        JOIN pg_rewrite r ON TRUE
        JOIN pg_depend d ON d.objid = r.oid AND d.refobjid = p.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE c.relkind = 'v' AND c.oid <> p.oid
      )
      SELECT oid, name, schema, MAX(depth) AS max_depth,
             pg_catalog.pg_get_viewdef(oid, true) AS viewdef
      FROM deps GROUP BY oid, name, schema
      ORDER BY MAX(depth) ASC
    LOOP
      v_captured := v_captured || jsonb_build_object(
        'schema', v_dep.schema, 'name', v_dep.name, 'def', v_dep.viewdef);
    END LOOP;
  END IF;
  EXECUTE format('DROP VIEW IF EXISTS %I.%I CASCADE', v_target_schema, v_target_name);
  EXECUTE vsql;
  IF v_captured IS NOT NULL AND array_length(v_captured, 1) > 0 THEN
    FOR v_n IN 1..array_length(v_captured, 1) LOOP
      BEGIN
        EXECUTE format('CREATE VIEW %I.%I AS %s',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', v_captured[v_n]->>'def');
      EXCEPTION WHEN others THEN
        RAISE WARNING 'Could not restore dependent view %.%: %',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', SQLERRM;
      END;
    END LOOP;
  END IF;
END;
$do$;

DO $do$
DECLARE
  v_target_schema CONSTANT TEXT := '__mj_BizAppsReferrals';
  v_target_name CONSTANT TEXT := 'vwProfessionalProfiles';
  vsql CONSTANT TEXT := $vsql$CREATE OR REPLACE VIEW __mj_BizAppsReferrals."vwProfessionalProfiles"
AS SELECT
    p.*,
    "mjBizAppsCommonPerson_PersonID"."DisplayName" AS "Person",
    "mjBizAppsCommonOrganization_OrganizationID"."Name" AS "Organization",
    "MJUser_UserID"."Name" AS "User"
FROM
    __mj_BizAppsReferrals."ProfessionalProfile" AS p
LEFT OUTER JOIN
    __mj_BizAppsCommon."Person" AS "mjBizAppsCommonPerson_PersonID"
  ON
    p."PersonID" = "mjBizAppsCommonPerson_PersonID"."ID"
LEFT OUTER JOIN
    __mj_BizAppsCommon."Organization" AS "mjBizAppsCommonOrganization_OrganizationID"
  ON
    p."OrganizationID" = "mjBizAppsCommonOrganization_OrganizationID"."ID"
LEFT OUTER JOIN
    ${mjSchema}."User" AS "MJUser_UserID"
  ON
    p."UserID" = "MJUser_UserID"."ID"$vsql$;
  v_target_oid OID;
  v_dep RECORD;
  v_captured JSONB[] := ARRAY[]::JSONB[];
  v_n INTEGER;
BEGIN
  EXECUTE vsql;
EXCEPTION WHEN invalid_table_definition THEN
  -- Column list changed; need CASCADE. Preserve dependent views first.
  SELECT c.oid INTO v_target_oid
  FROM pg_class c JOIN pg_namespace n ON c.relnamespace = n.oid
  WHERE n.nspname = v_target_schema AND c.relname = v_target_name AND c.relkind = 'v';
  IF v_target_oid IS NOT NULL THEN
    FOR v_dep IN
      WITH RECURSIVE deps AS (
        SELECT c.oid, c.relname AS name, n.nspname AS schema, 1 AS depth
        FROM pg_rewrite r
        JOIN pg_depend d ON d.objid = r.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE d.refobjid = v_target_oid AND d.deptype = 'n'
          AND c.oid <> v_target_oid AND c.relkind = 'v'
        UNION
        SELECT c.oid, c.relname, n.nspname, p.depth + 1
        FROM deps p
        JOIN pg_rewrite r ON TRUE
        JOIN pg_depend d ON d.objid = r.oid AND d.refobjid = p.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE c.relkind = 'v' AND c.oid <> p.oid
      )
      SELECT oid, name, schema, MAX(depth) AS max_depth,
             pg_catalog.pg_get_viewdef(oid, true) AS viewdef
      FROM deps GROUP BY oid, name, schema
      ORDER BY MAX(depth) ASC
    LOOP
      v_captured := v_captured || jsonb_build_object(
        'schema', v_dep.schema, 'name', v_dep.name, 'def', v_dep.viewdef);
    END LOOP;
  END IF;
  EXECUTE format('DROP VIEW IF EXISTS %I.%I CASCADE', v_target_schema, v_target_name);
  EXECUTE vsql;
  IF v_captured IS NOT NULL AND array_length(v_captured, 1) > 0 THEN
    FOR v_n IN 1..array_length(v_captured, 1) LOOP
      BEGIN
        EXECUTE format('CREATE VIEW %I.%I AS %s',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', v_captured[v_n]->>'def');
      EXCEPTION WHEN others THEN
        RAISE WARNING 'Could not restore dependent view %.%: %',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', SQLERRM;
      END;
    END LOOP;
  END IF;
END;
$do$;

DO $do$
DECLARE
  v_target_schema CONSTANT TEXT := '__mj_BizAppsReferrals';
  v_target_name CONSTANT TEXT := 'vwReciprocitySnapshots';
  vsql CONSTANT TEXT := $vsql$CREATE OR REPLACE VIEW __mj_BizAppsReferrals."vwReciprocitySnapshots"
AS SELECT
    r.*,
    "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"."DisplayName" AS "ProfessionalProfile"
FROM
    __mj_BizAppsReferrals."ReciprocitySnapshot" AS r
LEFT OUTER JOIN
    __mj_BizAppsReferrals."ProfessionalProfile" AS "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"
  ON
    r."ProfessionalProfileID" = "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"."ID"$vsql$;
  v_target_oid OID;
  v_dep RECORD;
  v_captured JSONB[] := ARRAY[]::JSONB[];
  v_n INTEGER;
BEGIN
  EXECUTE vsql;
EXCEPTION WHEN invalid_table_definition THEN
  -- Column list changed; need CASCADE. Preserve dependent views first.
  SELECT c.oid INTO v_target_oid
  FROM pg_class c JOIN pg_namespace n ON c.relnamespace = n.oid
  WHERE n.nspname = v_target_schema AND c.relname = v_target_name AND c.relkind = 'v';
  IF v_target_oid IS NOT NULL THEN
    FOR v_dep IN
      WITH RECURSIVE deps AS (
        SELECT c.oid, c.relname AS name, n.nspname AS schema, 1 AS depth
        FROM pg_rewrite r
        JOIN pg_depend d ON d.objid = r.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE d.refobjid = v_target_oid AND d.deptype = 'n'
          AND c.oid <> v_target_oid AND c.relkind = 'v'
        UNION
        SELECT c.oid, c.relname, n.nspname, p.depth + 1
        FROM deps p
        JOIN pg_rewrite r ON TRUE
        JOIN pg_depend d ON d.objid = r.oid AND d.refobjid = p.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE c.relkind = 'v' AND c.oid <> p.oid
      )
      SELECT oid, name, schema, MAX(depth) AS max_depth,
             pg_catalog.pg_get_viewdef(oid, true) AS viewdef
      FROM deps GROUP BY oid, name, schema
      ORDER BY MAX(depth) ASC
    LOOP
      v_captured := v_captured || jsonb_build_object(
        'schema', v_dep.schema, 'name', v_dep.name, 'def', v_dep.viewdef);
    END LOOP;
  END IF;
  EXECUTE format('DROP VIEW IF EXISTS %I.%I CASCADE', v_target_schema, v_target_name);
  EXECUTE vsql;
  IF v_captured IS NOT NULL AND array_length(v_captured, 1) > 0 THEN
    FOR v_n IN 1..array_length(v_captured, 1) LOOP
      BEGIN
        EXECUTE format('CREATE VIEW %I.%I AS %s',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', v_captured[v_n]->>'def');
      EXCEPTION WHEN others THEN
        RAISE WARNING 'Could not restore dependent view %.%: %',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', SQLERRM;
      END;
    END LOOP;
  END IF;
END;
$do$;

DO $do$
DECLARE
  v_target_schema CONSTANT TEXT := '__mj_BizAppsReferrals';
  v_target_name CONSTANT TEXT := 'vwReferralAssignments';
  vsql CONSTANT TEXT := $vsql$CREATE OR REPLACE VIEW __mj_BizAppsReferrals."vwReferralAssignments"
AS SELECT
    r.*,
    "mjBizAppsReferralsReferralRequest_ReferralRequestID"."RequestNumber" AS "ReferralRequest",
    "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"."DisplayName" AS "ProfessionalProfile"
FROM
    __mj_BizAppsReferrals."ReferralAssignment" AS r
LEFT OUTER JOIN
    __mj_BizAppsReferrals."ReferralRequest" AS "mjBizAppsReferralsReferralRequest_ReferralRequestID"
  ON
    r."ReferralRequestID" = "mjBizAppsReferralsReferralRequest_ReferralRequestID"."ID"
LEFT OUTER JOIN
    __mj_BizAppsReferrals."ProfessionalProfile" AS "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"
  ON
    r."ProfessionalProfileID" = "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"."ID"$vsql$;
  v_target_oid OID;
  v_dep RECORD;
  v_captured JSONB[] := ARRAY[]::JSONB[];
  v_n INTEGER;
BEGIN
  EXECUTE vsql;
EXCEPTION WHEN invalid_table_definition THEN
  -- Column list changed; need CASCADE. Preserve dependent views first.
  SELECT c.oid INTO v_target_oid
  FROM pg_class c JOIN pg_namespace n ON c.relnamespace = n.oid
  WHERE n.nspname = v_target_schema AND c.relname = v_target_name AND c.relkind = 'v';
  IF v_target_oid IS NOT NULL THEN
    FOR v_dep IN
      WITH RECURSIVE deps AS (
        SELECT c.oid, c.relname AS name, n.nspname AS schema, 1 AS depth
        FROM pg_rewrite r
        JOIN pg_depend d ON d.objid = r.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE d.refobjid = v_target_oid AND d.deptype = 'n'
          AND c.oid <> v_target_oid AND c.relkind = 'v'
        UNION
        SELECT c.oid, c.relname, n.nspname, p.depth + 1
        FROM deps p
        JOIN pg_rewrite r ON TRUE
        JOIN pg_depend d ON d.objid = r.oid AND d.refobjid = p.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE c.relkind = 'v' AND c.oid <> p.oid
      )
      SELECT oid, name, schema, MAX(depth) AS max_depth,
             pg_catalog.pg_get_viewdef(oid, true) AS viewdef
      FROM deps GROUP BY oid, name, schema
      ORDER BY MAX(depth) ASC
    LOOP
      v_captured := v_captured || jsonb_build_object(
        'schema', v_dep.schema, 'name', v_dep.name, 'def', v_dep.viewdef);
    END LOOP;
  END IF;
  EXECUTE format('DROP VIEW IF EXISTS %I.%I CASCADE', v_target_schema, v_target_name);
  EXECUTE vsql;
  IF v_captured IS NOT NULL AND array_length(v_captured, 1) > 0 THEN
    FOR v_n IN 1..array_length(v_captured, 1) LOOP
      BEGIN
        EXECUTE format('CREATE VIEW %I.%I AS %s',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', v_captured[v_n]->>'def');
      EXCEPTION WHEN others THEN
        RAISE WARNING 'Could not restore dependent view %.%: %',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', SQLERRM;
      END;
    END LOOP;
  END IF;
END;
$do$;

DO $do$
DECLARE
  v_target_schema CONSTANT TEXT := '__mj_BizAppsReferrals';
  v_target_name CONSTANT TEXT := 'vwReferralEscalations';
  vsql CONSTANT TEXT := $vsql$CREATE OR REPLACE VIEW __mj_BizAppsReferrals."vwReferralEscalations"
AS SELECT
    r.*,
    "mjBizAppsReferralsReferralRequest_ReferralRequestID"."RequestNumber" AS "ReferralRequest",
    "mjBizAppsCommonPerson_AcknowledgedByPersonID"."DisplayName" AS "AcknowledgedByPerson",
    "mjBizAppsCommonPerson_ResolvedByPersonID"."DisplayName" AS "ResolvedByPerson"
FROM
    __mj_BizAppsReferrals."ReferralEscalation" AS r
LEFT OUTER JOIN
    __mj_BizAppsReferrals."ReferralRequest" AS "mjBizAppsReferralsReferralRequest_ReferralRequestID"
  ON
    r."ReferralRequestID" = "mjBizAppsReferralsReferralRequest_ReferralRequestID"."ID"
LEFT OUTER JOIN
    __mj_BizAppsCommon."Person" AS "mjBizAppsCommonPerson_AcknowledgedByPersonID"
  ON
    r."AcknowledgedByPersonID" = "mjBizAppsCommonPerson_AcknowledgedByPersonID"."ID"
LEFT OUTER JOIN
    __mj_BizAppsCommon."Person" AS "mjBizAppsCommonPerson_ResolvedByPersonID"
  ON
    r."ResolvedByPersonID" = "mjBizAppsCommonPerson_ResolvedByPersonID"."ID"$vsql$;
  v_target_oid OID;
  v_dep RECORD;
  v_captured JSONB[] := ARRAY[]::JSONB[];
  v_n INTEGER;
BEGIN
  EXECUTE vsql;
EXCEPTION WHEN invalid_table_definition THEN
  -- Column list changed; need CASCADE. Preserve dependent views first.
  SELECT c.oid INTO v_target_oid
  FROM pg_class c JOIN pg_namespace n ON c.relnamespace = n.oid
  WHERE n.nspname = v_target_schema AND c.relname = v_target_name AND c.relkind = 'v';
  IF v_target_oid IS NOT NULL THEN
    FOR v_dep IN
      WITH RECURSIVE deps AS (
        SELECT c.oid, c.relname AS name, n.nspname AS schema, 1 AS depth
        FROM pg_rewrite r
        JOIN pg_depend d ON d.objid = r.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE d.refobjid = v_target_oid AND d.deptype = 'n'
          AND c.oid <> v_target_oid AND c.relkind = 'v'
        UNION
        SELECT c.oid, c.relname, n.nspname, p.depth + 1
        FROM deps p
        JOIN pg_rewrite r ON TRUE
        JOIN pg_depend d ON d.objid = r.oid AND d.refobjid = p.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE c.relkind = 'v' AND c.oid <> p.oid
      )
      SELECT oid, name, schema, MAX(depth) AS max_depth,
             pg_catalog.pg_get_viewdef(oid, true) AS viewdef
      FROM deps GROUP BY oid, name, schema
      ORDER BY MAX(depth) ASC
    LOOP
      v_captured := v_captured || jsonb_build_object(
        'schema', v_dep.schema, 'name', v_dep.name, 'def', v_dep.viewdef);
    END LOOP;
  END IF;
  EXECUTE format('DROP VIEW IF EXISTS %I.%I CASCADE', v_target_schema, v_target_name);
  EXECUTE vsql;
  IF v_captured IS NOT NULL AND array_length(v_captured, 1) > 0 THEN
    FOR v_n IN 1..array_length(v_captured, 1) LOOP
      BEGIN
        EXECUTE format('CREATE VIEW %I.%I AS %s',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', v_captured[v_n]->>'def');
      EXCEPTION WHEN others THEN
        RAISE WARNING 'Could not restore dependent view %.%: %',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', SQLERRM;
      END;
    END LOOP;
  END IF;
END;
$do$;

DO $do$
DECLARE
  v_target_schema CONSTANT TEXT := '__mj_BizAppsReferrals';
  v_target_name CONSTANT TEXT := 'vwReferralFeedbacks';
  vsql CONSTANT TEXT := $vsql$CREATE OR REPLACE VIEW __mj_BizAppsReferrals."vwReferralFeedbacks"
AS SELECT
    r.*,
    "mjBizAppsReferralsReferralRequest_ReferralRequestID"."RequestNumber" AS "ReferralRequest",
    "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"."DisplayName" AS "ProfessionalProfile"
FROM
    __mj_BizAppsReferrals."ReferralFeedback" AS r
LEFT OUTER JOIN
    __mj_BizAppsReferrals."ReferralRequest" AS "mjBizAppsReferralsReferralRequest_ReferralRequestID"
  ON
    r."ReferralRequestID" = "mjBizAppsReferralsReferralRequest_ReferralRequestID"."ID"
LEFT OUTER JOIN
    __mj_BizAppsReferrals."ProfessionalProfile" AS "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"
  ON
    r."ProfessionalProfileID" = "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"."ID"$vsql$;
  v_target_oid OID;
  v_dep RECORD;
  v_captured JSONB[] := ARRAY[]::JSONB[];
  v_n INTEGER;
BEGIN
  EXECUTE vsql;
EXCEPTION WHEN invalid_table_definition THEN
  -- Column list changed; need CASCADE. Preserve dependent views first.
  SELECT c.oid INTO v_target_oid
  FROM pg_class c JOIN pg_namespace n ON c.relnamespace = n.oid
  WHERE n.nspname = v_target_schema AND c.relname = v_target_name AND c.relkind = 'v';
  IF v_target_oid IS NOT NULL THEN
    FOR v_dep IN
      WITH RECURSIVE deps AS (
        SELECT c.oid, c.relname AS name, n.nspname AS schema, 1 AS depth
        FROM pg_rewrite r
        JOIN pg_depend d ON d.objid = r.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE d.refobjid = v_target_oid AND d.deptype = 'n'
          AND c.oid <> v_target_oid AND c.relkind = 'v'
        UNION
        SELECT c.oid, c.relname, n.nspname, p.depth + 1
        FROM deps p
        JOIN pg_rewrite r ON TRUE
        JOIN pg_depend d ON d.objid = r.oid AND d.refobjid = p.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE c.relkind = 'v' AND c.oid <> p.oid
      )
      SELECT oid, name, schema, MAX(depth) AS max_depth,
             pg_catalog.pg_get_viewdef(oid, true) AS viewdef
      FROM deps GROUP BY oid, name, schema
      ORDER BY MAX(depth) ASC
    LOOP
      v_captured := v_captured || jsonb_build_object(
        'schema', v_dep.schema, 'name', v_dep.name, 'def', v_dep.viewdef);
    END LOOP;
  END IF;
  EXECUTE format('DROP VIEW IF EXISTS %I.%I CASCADE', v_target_schema, v_target_name);
  EXECUTE vsql;
  IF v_captured IS NOT NULL AND array_length(v_captured, 1) > 0 THEN
    FOR v_n IN 1..array_length(v_captured, 1) LOOP
      BEGIN
        EXECUTE format('CREATE VIEW %I.%I AS %s',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', v_captured[v_n]->>'def');
      EXCEPTION WHEN others THEN
        RAISE WARNING 'Could not restore dependent view %.%: %',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', SQLERRM;
      END;
    END LOOP;
  END IF;
END;
$do$;

DO $do$
DECLARE
  v_target_schema CONSTANT TEXT := '__mj_BizAppsReferrals';
  v_target_name CONSTANT TEXT := 'vwReferralOutcomes';
  vsql CONSTANT TEXT := $vsql$CREATE OR REPLACE VIEW __mj_BizAppsReferrals."vwReferralOutcomes"
AS SELECT
    r.*,
    "mjBizAppsReferralsReferralRequest_ReferralRequestID"."RequestNumber" AS "ReferralRequest",
    "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"."DisplayName" AS "ProfessionalProfile"
FROM
    __mj_BizAppsReferrals."ReferralOutcome" AS r
LEFT OUTER JOIN
    __mj_BizAppsReferrals."ReferralRequest" AS "mjBizAppsReferralsReferralRequest_ReferralRequestID"
  ON
    r."ReferralRequestID" = "mjBizAppsReferralsReferralRequest_ReferralRequestID"."ID"
LEFT OUTER JOIN
    __mj_BizAppsReferrals."ProfessionalProfile" AS "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"
  ON
    r."ProfessionalProfileID" = "mjBizAppsReferralsProfessionalProfile_ProfessionalProfileID"."ID"$vsql$;
  v_target_oid OID;
  v_dep RECORD;
  v_captured JSONB[] := ARRAY[]::JSONB[];
  v_n INTEGER;
BEGIN
  EXECUTE vsql;
EXCEPTION WHEN invalid_table_definition THEN
  -- Column list changed; need CASCADE. Preserve dependent views first.
  SELECT c.oid INTO v_target_oid
  FROM pg_class c JOIN pg_namespace n ON c.relnamespace = n.oid
  WHERE n.nspname = v_target_schema AND c.relname = v_target_name AND c.relkind = 'v';
  IF v_target_oid IS NOT NULL THEN
    FOR v_dep IN
      WITH RECURSIVE deps AS (
        SELECT c.oid, c.relname AS name, n.nspname AS schema, 1 AS depth
        FROM pg_rewrite r
        JOIN pg_depend d ON d.objid = r.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE d.refobjid = v_target_oid AND d.deptype = 'n'
          AND c.oid <> v_target_oid AND c.relkind = 'v'
        UNION
        SELECT c.oid, c.relname, n.nspname, p.depth + 1
        FROM deps p
        JOIN pg_rewrite r ON TRUE
        JOIN pg_depend d ON d.objid = r.oid AND d.refobjid = p.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE c.relkind = 'v' AND c.oid <> p.oid
      )
      SELECT oid, name, schema, MAX(depth) AS max_depth,
             pg_catalog.pg_get_viewdef(oid, true) AS viewdef
      FROM deps GROUP BY oid, name, schema
      ORDER BY MAX(depth) ASC
    LOOP
      v_captured := v_captured || jsonb_build_object(
        'schema', v_dep.schema, 'name', v_dep.name, 'def', v_dep.viewdef);
    END LOOP;
  END IF;
  EXECUTE format('DROP VIEW IF EXISTS %I.%I CASCADE', v_target_schema, v_target_name);
  EXECUTE vsql;
  IF v_captured IS NOT NULL AND array_length(v_captured, 1) > 0 THEN
    FOR v_n IN 1..array_length(v_captured, 1) LOOP
      BEGIN
        EXECUTE format('CREATE VIEW %I.%I AS %s',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', v_captured[v_n]->>'def');
      EXCEPTION WHEN others THEN
        RAISE WARNING 'Could not restore dependent view %.%: %',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', SQLERRM;
      END;
    END LOOP;
  END IF;
END;
$do$;

DO $do$
DECLARE
  v_target_schema CONSTANT TEXT := '__mj_BizAppsReferrals';
  v_target_name CONSTANT TEXT := 'vwReferralRequests';
  vsql CONSTANT TEXT := $vsql$CREATE OR REPLACE VIEW __mj_BizAppsReferrals."vwReferralRequests"
AS SELECT
    r.*,
    "mjBizAppsCommonPerson_SeekerPersonID"."DisplayName" AS "SeekerPerson",
    "mjBizAppsReferralsPracticeArea_PracticeAreaID"."Name" AS "PracticeArea",
    "mjBizAppsReferralsJurisdiction_JurisdictionID"."Name" AS "Jurisdiction",
    "mjBizAppsReferralsReferralTier_ReferralTierID"."Name" AS "ReferralTier",
    "mjBizAppsReferralsProfessionalProfile_AssignedProfessionalID"."DisplayName" AS "AssignedProfessional",
    "mjBizAppsReferralsProfessionalProfile_ReferringProfessionalID"."DisplayName" AS "ReferringProfessional"
FROM
    __mj_BizAppsReferrals."ReferralRequest" AS r
LEFT OUTER JOIN
    __mj_BizAppsCommon."Person" AS "mjBizAppsCommonPerson_SeekerPersonID"
  ON
    r."SeekerPersonID" = "mjBizAppsCommonPerson_SeekerPersonID"."ID"
LEFT OUTER JOIN
    __mj_BizAppsReferrals."PracticeArea" AS "mjBizAppsReferralsPracticeArea_PracticeAreaID"
  ON
    r."PracticeAreaID" = "mjBizAppsReferralsPracticeArea_PracticeAreaID"."ID"
LEFT OUTER JOIN
    __mj_BizAppsReferrals."Jurisdiction" AS "mjBizAppsReferralsJurisdiction_JurisdictionID"
  ON
    r."JurisdictionID" = "mjBizAppsReferralsJurisdiction_JurisdictionID"."ID"
LEFT OUTER JOIN
    __mj_BizAppsReferrals."ReferralTier" AS "mjBizAppsReferralsReferralTier_ReferralTierID"
  ON
    r."ReferralTierID" = "mjBizAppsReferralsReferralTier_ReferralTierID"."ID"
LEFT OUTER JOIN
    __mj_BizAppsReferrals."ProfessionalProfile" AS "mjBizAppsReferralsProfessionalProfile_AssignedProfessionalID"
  ON
    r."AssignedProfessionalID" = "mjBizAppsReferralsProfessionalProfile_AssignedProfessionalID"."ID"
LEFT OUTER JOIN
    __mj_BizAppsReferrals."ProfessionalProfile" AS "mjBizAppsReferralsProfessionalProfile_ReferringProfessionalID"
  ON
    r."ReferringProfessionalID" = "mjBizAppsReferralsProfessionalProfile_ReferringProfessionalID"."ID"$vsql$;
  v_target_oid OID;
  v_dep RECORD;
  v_captured JSONB[] := ARRAY[]::JSONB[];
  v_n INTEGER;
BEGIN
  EXECUTE vsql;
EXCEPTION WHEN invalid_table_definition THEN
  -- Column list changed; need CASCADE. Preserve dependent views first.
  SELECT c.oid INTO v_target_oid
  FROM pg_class c JOIN pg_namespace n ON c.relnamespace = n.oid
  WHERE n.nspname = v_target_schema AND c.relname = v_target_name AND c.relkind = 'v';
  IF v_target_oid IS NOT NULL THEN
    FOR v_dep IN
      WITH RECURSIVE deps AS (
        SELECT c.oid, c.relname AS name, n.nspname AS schema, 1 AS depth
        FROM pg_rewrite r
        JOIN pg_depend d ON d.objid = r.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE d.refobjid = v_target_oid AND d.deptype = 'n'
          AND c.oid <> v_target_oid AND c.relkind = 'v'
        UNION
        SELECT c.oid, c.relname, n.nspname, p.depth + 1
        FROM deps p
        JOIN pg_rewrite r ON TRUE
        JOIN pg_depend d ON d.objid = r.oid AND d.refobjid = p.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE c.relkind = 'v' AND c.oid <> p.oid
      )
      SELECT oid, name, schema, MAX(depth) AS max_depth,
             pg_catalog.pg_get_viewdef(oid, true) AS viewdef
      FROM deps GROUP BY oid, name, schema
      ORDER BY MAX(depth) ASC
    LOOP
      v_captured := v_captured || jsonb_build_object(
        'schema', v_dep.schema, 'name', v_dep.name, 'def', v_dep.viewdef);
    END LOOP;
  END IF;
  EXECUTE format('DROP VIEW IF EXISTS %I.%I CASCADE', v_target_schema, v_target_name);
  EXECUTE vsql;
  IF v_captured IS NOT NULL AND array_length(v_captured, 1) > 0 THEN
    FOR v_n IN 1..array_length(v_captured, 1) LOOP
      BEGIN
        EXECUTE format('CREATE VIEW %I.%I AS %s',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', v_captured[v_n]->>'def');
      EXCEPTION WHEN others THEN
        RAISE WARNING 'Could not restore dependent view %.%: %',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', SQLERRM;
      END;
    END LOOP;
  END IF;
END;
$do$;

DO $do$
DECLARE
  v_target_schema CONSTANT TEXT := '__mj_BizAppsReferrals';
  v_target_name CONSTANT TEXT := 'vwReferralTiers';
  vsql CONSTANT TEXT := $vsql$CREATE OR REPLACE VIEW __mj_BizAppsReferrals."vwReferralTiers"
AS SELECT
    r.*
FROM
    __mj_BizAppsReferrals."ReferralTier" AS r$vsql$;
  v_target_oid OID;
  v_dep RECORD;
  v_captured JSONB[] := ARRAY[]::JSONB[];
  v_n INTEGER;
BEGIN
  EXECUTE vsql;
EXCEPTION WHEN invalid_table_definition THEN
  -- Column list changed; need CASCADE. Preserve dependent views first.
  SELECT c.oid INTO v_target_oid
  FROM pg_class c JOIN pg_namespace n ON c.relnamespace = n.oid
  WHERE n.nspname = v_target_schema AND c.relname = v_target_name AND c.relkind = 'v';
  IF v_target_oid IS NOT NULL THEN
    FOR v_dep IN
      WITH RECURSIVE deps AS (
        SELECT c.oid, c.relname AS name, n.nspname AS schema, 1 AS depth
        FROM pg_rewrite r
        JOIN pg_depend d ON d.objid = r.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE d.refobjid = v_target_oid AND d.deptype = 'n'
          AND c.oid <> v_target_oid AND c.relkind = 'v'
        UNION
        SELECT c.oid, c.relname, n.nspname, p.depth + 1
        FROM deps p
        JOIN pg_rewrite r ON TRUE
        JOIN pg_depend d ON d.objid = r.oid AND d.refobjid = p.oid
        JOIN pg_class c ON c.oid = r.ev_class
        JOIN pg_namespace n ON c.relnamespace = n.oid
        WHERE c.relkind = 'v' AND c.oid <> p.oid
      )
      SELECT oid, name, schema, MAX(depth) AS max_depth,
             pg_catalog.pg_get_viewdef(oid, true) AS viewdef
      FROM deps GROUP BY oid, name, schema
      ORDER BY MAX(depth) ASC
    LOOP
      v_captured := v_captured || jsonb_build_object(
        'schema', v_dep.schema, 'name', v_dep.name, 'def', v_dep.viewdef);
    END LOOP;
  END IF;
  EXECUTE format('DROP VIEW IF EXISTS %I.%I CASCADE', v_target_schema, v_target_name);
  EXECUTE vsql;
  IF v_captured IS NOT NULL AND array_length(v_captured, 1) > 0 THEN
    FOR v_n IN 1..array_length(v_captured, 1) LOOP
      BEGIN
        EXECUTE format('CREATE VIEW %I.%I AS %s',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', v_captured[v_n]->>'def');
      EXCEPTION WHEN others THEN
        RAISE WARNING 'Could not restore dependent view %.%: %',
          v_captured[v_n]->>'schema', v_captured[v_n]->>'name', SQLERRM;
      END;
    END LOOP;
  END IF;
END;
$do$;


-- ===================== Stored Procedures (sp*) =====================

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spCreateConflictCheckParty'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spCreateConflictCheckParty"(
    IN p_ID UUID DEFAULT NULL,
    IN p_ReferralRequestID UUID DEFAULT NULL,
    IN p_PartyName VARCHAR(255) DEFAULT NULL,
    IN p_PartyRole VARCHAR(30) DEFAULT NULL,
    IN p_OrganizationName_Clear BOOLEAN DEFAULT FALSE,
    IN p_OrganizationName VARCHAR(255) DEFAULT NULL,
    IN p_NormalizedName VARCHAR(255) DEFAULT NULL,
    IN p_Notes_Clear BOOLEAN DEFAULT FALSE,
    IN p_Notes TEXT DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwConflictCheckParties" AS
$$
BEGIN
IF p_ID IS NOT NULL THEN
        -- User provided a value, use it
        INSERT INTO __mj_BizAppsReferrals."ConflictCheckParty"
            (
                "ID",
                "ReferralRequestID",
                "PartyName",
                "PartyRole",
                "OrganizationName",
                "NormalizedName",
                "Notes"
            )
        VALUES
            (
                p_ID,
                p_ReferralRequestID,
                p_PartyName,
                COALESCE(p_PartyRole, 'Adverse'),
                CASE WHEN p_OrganizationName_Clear = TRUE THEN NULL ELSE COALESCE(p_OrganizationName, NULL) END,
                p_NormalizedName,
                CASE WHEN p_Notes_Clear = TRUE THEN NULL ELSE COALESCE(p_Notes, NULL) END
            );
    ELSE
        -- No value provided, let database use its default (e.g., gen_random_uuid())
        INSERT INTO __mj_BizAppsReferrals."ConflictCheckParty"
            (
                "ReferralRequestID",
                "PartyName",
                "PartyRole",
                "OrganizationName",
                "NormalizedName",
                "Notes"
            )
        VALUES
            (
                p_ReferralRequestID,
                p_PartyName,
                COALESCE(p_PartyRole, 'Adverse'),
                CASE WHEN p_OrganizationName_Clear = TRUE THEN NULL ELSE COALESCE(p_OrganizationName, NULL) END,
                p_NormalizedName,
                CASE WHEN p_Notes_Clear = TRUE THEN NULL ELSE COALESCE(p_Notes, NULL) END
            );
    END IF;
    -- return the new record from the base view, which might have some calculated fields
    RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwConflictCheckParties" WHERE "ID" = p_ID;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spUpdateConflictCheckParty'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spUpdateConflictCheckParty"(
    IN p_ID UUID,
    IN p_ReferralRequestID UUID DEFAULT NULL,
    IN p_PartyName VARCHAR(255) DEFAULT NULL,
    IN p_PartyRole VARCHAR(30) DEFAULT NULL,
    IN p_OrganizationName_Clear BOOLEAN DEFAULT FALSE,
    IN p_OrganizationName VARCHAR(255) DEFAULT NULL,
    IN p_NormalizedName VARCHAR(255) DEFAULT NULL,
    IN p_Notes_Clear BOOLEAN DEFAULT FALSE,
    IN p_Notes TEXT DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwConflictCheckParties" AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
UPDATE
        __mj_BizAppsReferrals."ConflictCheckParty"
    SET
        "ReferralRequestID" = COALESCE(p_ReferralRequestID, "ReferralRequestID"),
        "PartyName" = COALESCE(p_PartyName, "PartyName"),
        "PartyRole" = COALESCE(p_PartyRole, "PartyRole"),
        "OrganizationName" = CASE WHEN p_OrganizationName_Clear = TRUE THEN NULL ELSE COALESCE(p_OrganizationName, "OrganizationName") END,
        "NormalizedName" = COALESCE(p_NormalizedName, "NormalizedName"),
        "Notes" = CASE WHEN p_Notes_Clear = TRUE THEN NULL ELSE COALESCE(p_Notes, "Notes") END,
        "__mj_UpdatedAt" = NOW()
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwConflictCheckParties" WHERE 1=0;
    ELSE
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwConflictCheckParties" WHERE "ID" = p_ID;
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spDeleteConflictCheckParty'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spDeleteConflictCheckParty"(
    IN p_ID UUID
)
RETURNS TABLE("_result_id" UUID) AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
DELETE FROM
        __mj_BizAppsReferrals."ConflictCheckParty"
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT NULL::UUID AS "_result_id";
    ELSE
        RETURN QUERY SELECT p_ID::UUID AS "_result_id";
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spCreateProfessionalAvailabilityWindow'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spCreateProfessionalAvailabilityWindow"(
    IN p_ID UUID DEFAULT NULL,
    IN p_ProfessionalProfileID UUID DEFAULT NULL,
    IN p_WindowType VARCHAR(40) DEFAULT NULL,
    IN p_StartsAt TIMESTAMPTZ DEFAULT NULL,
    IN p_EndsAt TIMESTAMPTZ DEFAULT NULL,
    IN p_CapacityOverride_Clear BOOLEAN DEFAULT FALSE,
    IN p_CapacityOverride INTEGER DEFAULT NULL,
    IN p_Reason_Clear BOOLEAN DEFAULT FALSE,
    IN p_Reason VARCHAR(500) DEFAULT NULL,
    IN p_IsActive BOOLEAN DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwProfessionalAvailabilityWindows" AS
$$
BEGIN
IF p_ID IS NOT NULL THEN
        -- User provided a value, use it
        INSERT INTO __mj_BizAppsReferrals."ProfessionalAvailabilityWindow"
            (
                "ID",
                "ProfessionalProfileID",
                "WindowType",
                "StartsAt",
                "EndsAt",
                "CapacityOverride",
                "Reason",
                "IsActive"
            )
        VALUES
            (
                p_ID,
                p_ProfessionalProfileID,
                COALESCE(p_WindowType, 'Paused'),
                p_StartsAt,
                p_EndsAt,
                CASE WHEN p_CapacityOverride_Clear = TRUE THEN NULL ELSE COALESCE(p_CapacityOverride, NULL) END,
                CASE WHEN p_Reason_Clear = TRUE THEN NULL ELSE COALESCE(p_Reason, NULL) END,
                COALESCE(p_IsActive, TRUE)
            );
    ELSE
        -- No value provided, let database use its default (e.g., gen_random_uuid())
        INSERT INTO __mj_BizAppsReferrals."ProfessionalAvailabilityWindow"
            (
                "ProfessionalProfileID",
                "WindowType",
                "StartsAt",
                "EndsAt",
                "CapacityOverride",
                "Reason",
                "IsActive"
            )
        VALUES
            (
                p_ProfessionalProfileID,
                COALESCE(p_WindowType, 'Paused'),
                p_StartsAt,
                p_EndsAt,
                CASE WHEN p_CapacityOverride_Clear = TRUE THEN NULL ELSE COALESCE(p_CapacityOverride, NULL) END,
                CASE WHEN p_Reason_Clear = TRUE THEN NULL ELSE COALESCE(p_Reason, NULL) END,
                COALESCE(p_IsActive, TRUE)
            );
    END IF;
    -- return the new record from the base view, which might have some calculated fields
    RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwProfessionalAvailabilityWindows" WHERE "ID" = p_ID;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spUpdateProfessionalAvailabilityWindow'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalAvailabilityWindow"(
    IN p_ID UUID,
    IN p_ProfessionalProfileID UUID DEFAULT NULL,
    IN p_WindowType VARCHAR(40) DEFAULT NULL,
    IN p_StartsAt TIMESTAMPTZ DEFAULT NULL,
    IN p_EndsAt TIMESTAMPTZ DEFAULT NULL,
    IN p_CapacityOverride_Clear BOOLEAN DEFAULT FALSE,
    IN p_CapacityOverride INTEGER DEFAULT NULL,
    IN p_Reason_Clear BOOLEAN DEFAULT FALSE,
    IN p_Reason VARCHAR(500) DEFAULT NULL,
    IN p_IsActive BOOLEAN DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwProfessionalAvailabilityWindows" AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
UPDATE
        __mj_BizAppsReferrals."ProfessionalAvailabilityWindow"
    SET
        "ProfessionalProfileID" = COALESCE(p_ProfessionalProfileID, "ProfessionalProfileID"),
        "WindowType" = COALESCE(p_WindowType, "WindowType"),
        "StartsAt" = COALESCE(p_StartsAt, "StartsAt"),
        "EndsAt" = COALESCE(p_EndsAt, "EndsAt"),
        "CapacityOverride" = CASE WHEN p_CapacityOverride_Clear = TRUE THEN NULL ELSE COALESCE(p_CapacityOverride, "CapacityOverride") END,
        "Reason" = CASE WHEN p_Reason_Clear = TRUE THEN NULL ELSE COALESCE(p_Reason, "Reason") END,
        "IsActive" = COALESCE(p_IsActive, "IsActive"),
        "__mj_UpdatedAt" = NOW()
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwProfessionalAvailabilityWindows" WHERE 1=0;
    ELSE
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwProfessionalAvailabilityWindows" WHERE "ID" = p_ID;
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spDeleteProfessionalAvailabilityWindow'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalAvailabilityWindow"(
    IN p_ID UUID
)
RETURNS TABLE("_result_id" UUID) AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
DELETE FROM
        __mj_BizAppsReferrals."ProfessionalAvailabilityWindow"
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT NULL::UUID AS "_result_id";
    ELSE
        RETURN QUERY SELECT p_ID::UUID AS "_result_id";
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spCreateProfessionalCredential'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spCreateProfessionalCredential"(
    IN p_ID UUID DEFAULT NULL,
    IN p_ProfessionalProfileID UUID DEFAULT NULL,
    IN p_JurisdictionID_Clear BOOLEAN DEFAULT FALSE,
    IN p_JurisdictionID UUID DEFAULT NULL,
    IN p_CredentialCode VARCHAR(100) DEFAULT NULL,
    IN p_CredentialName VARCHAR(255) DEFAULT NULL,
    IN p_IssuerName_Clear BOOLEAN DEFAULT FALSE,
    IN p_IssuerName VARCHAR(255) DEFAULT NULL,
    IN p_ProviderKey VARCHAR(100) DEFAULT NULL,
    IN p_ExternalReferenceID_Clear BOOLEAN DEFAULT FALSE,
    IN p_ExternalReferenceID VARCHAR(255) DEFAULT NULL,
    IN p_VerificationStatus VARCHAR(30) DEFAULT NULL,
    IN p_IssuedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_IssuedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_ExpiresAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_ExpiresAt TIMESTAMPTZ DEFAULT NULL,
    IN p_VerifiedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_VerifiedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_VerifiedByPersonID_Clear BOOLEAN DEFAULT FALSE,
    IN p_VerifiedByPersonID UUID DEFAULT NULL,
    IN p_EvidenceURL_Clear BOOLEAN DEFAULT FALSE,
    IN p_EvidenceURL VARCHAR(1000) DEFAULT NULL,
    IN p_MetadataJSON_Clear BOOLEAN DEFAULT FALSE,
    IN p_MetadataJSON TEXT DEFAULT NULL,
    IN p_IsPrimary BOOLEAN DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwProfessionalCredentials" AS
$$
BEGIN
IF p_ID IS NOT NULL THEN
        -- User provided a value, use it
        INSERT INTO __mj_BizAppsReferrals."ProfessionalCredential"
            (
                "ID",
                "ProfessionalProfileID",
                "JurisdictionID",
                "CredentialCode",
                "CredentialName",
                "IssuerName",
                "ProviderKey",
                "ExternalReferenceID",
                "VerificationStatus",
                "IssuedAt",
                "ExpiresAt",
                "VerifiedAt",
                "VerifiedByPersonID",
                "EvidenceURL",
                "MetadataJSON",
                "IsPrimary"
            )
        VALUES
            (
                p_ID,
                p_ProfessionalProfileID,
                CASE WHEN p_JurisdictionID_Clear = TRUE THEN NULL ELSE COALESCE(p_JurisdictionID, NULL) END,
                p_CredentialCode,
                p_CredentialName,
                CASE WHEN p_IssuerName_Clear = TRUE THEN NULL ELSE COALESCE(p_IssuerName, NULL) END,
                COALESCE(p_ProviderKey, 'Manual'),
                CASE WHEN p_ExternalReferenceID_Clear = TRUE THEN NULL ELSE COALESCE(p_ExternalReferenceID, NULL) END,
                COALESCE(p_VerificationStatus, 'Pending'),
                CASE WHEN p_IssuedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_IssuedAt, NULL) END,
                CASE WHEN p_ExpiresAt_Clear = TRUE THEN NULL ELSE COALESCE(p_ExpiresAt, NULL) END,
                CASE WHEN p_VerifiedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_VerifiedAt, NULL) END,
                CASE WHEN p_VerifiedByPersonID_Clear = TRUE THEN NULL ELSE COALESCE(p_VerifiedByPersonID, NULL) END,
                CASE WHEN p_EvidenceURL_Clear = TRUE THEN NULL ELSE COALESCE(p_EvidenceURL, NULL) END,
                CASE WHEN p_MetadataJSON_Clear = TRUE THEN NULL ELSE COALESCE(p_MetadataJSON, NULL) END,
                COALESCE(p_IsPrimary, FALSE)
            );
    ELSE
        -- No value provided, let database use its default (e.g., gen_random_uuid())
        INSERT INTO __mj_BizAppsReferrals."ProfessionalCredential"
            (
                "ProfessionalProfileID",
                "JurisdictionID",
                "CredentialCode",
                "CredentialName",
                "IssuerName",
                "ProviderKey",
                "ExternalReferenceID",
                "VerificationStatus",
                "IssuedAt",
                "ExpiresAt",
                "VerifiedAt",
                "VerifiedByPersonID",
                "EvidenceURL",
                "MetadataJSON",
                "IsPrimary"
            )
        VALUES
            (
                p_ProfessionalProfileID,
                CASE WHEN p_JurisdictionID_Clear = TRUE THEN NULL ELSE COALESCE(p_JurisdictionID, NULL) END,
                p_CredentialCode,
                p_CredentialName,
                CASE WHEN p_IssuerName_Clear = TRUE THEN NULL ELSE COALESCE(p_IssuerName, NULL) END,
                COALESCE(p_ProviderKey, 'Manual'),
                CASE WHEN p_ExternalReferenceID_Clear = TRUE THEN NULL ELSE COALESCE(p_ExternalReferenceID, NULL) END,
                COALESCE(p_VerificationStatus, 'Pending'),
                CASE WHEN p_IssuedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_IssuedAt, NULL) END,
                CASE WHEN p_ExpiresAt_Clear = TRUE THEN NULL ELSE COALESCE(p_ExpiresAt, NULL) END,
                CASE WHEN p_VerifiedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_VerifiedAt, NULL) END,
                CASE WHEN p_VerifiedByPersonID_Clear = TRUE THEN NULL ELSE COALESCE(p_VerifiedByPersonID, NULL) END,
                CASE WHEN p_EvidenceURL_Clear = TRUE THEN NULL ELSE COALESCE(p_EvidenceURL, NULL) END,
                CASE WHEN p_MetadataJSON_Clear = TRUE THEN NULL ELSE COALESCE(p_MetadataJSON, NULL) END,
                COALESCE(p_IsPrimary, FALSE)
            );
    END IF;
    -- return the new record from the base view, which might have some calculated fields
    RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwProfessionalCredentials" WHERE "ID" = p_ID;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spUpdateProfessionalCredential'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalCredential"(
    IN p_ID UUID,
    IN p_ProfessionalProfileID UUID DEFAULT NULL,
    IN p_JurisdictionID_Clear BOOLEAN DEFAULT FALSE,
    IN p_JurisdictionID UUID DEFAULT NULL,
    IN p_CredentialCode VARCHAR(100) DEFAULT NULL,
    IN p_CredentialName VARCHAR(255) DEFAULT NULL,
    IN p_IssuerName_Clear BOOLEAN DEFAULT FALSE,
    IN p_IssuerName VARCHAR(255) DEFAULT NULL,
    IN p_ProviderKey VARCHAR(100) DEFAULT NULL,
    IN p_ExternalReferenceID_Clear BOOLEAN DEFAULT FALSE,
    IN p_ExternalReferenceID VARCHAR(255) DEFAULT NULL,
    IN p_VerificationStatus VARCHAR(30) DEFAULT NULL,
    IN p_IssuedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_IssuedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_ExpiresAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_ExpiresAt TIMESTAMPTZ DEFAULT NULL,
    IN p_VerifiedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_VerifiedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_VerifiedByPersonID_Clear BOOLEAN DEFAULT FALSE,
    IN p_VerifiedByPersonID UUID DEFAULT NULL,
    IN p_EvidenceURL_Clear BOOLEAN DEFAULT FALSE,
    IN p_EvidenceURL VARCHAR(1000) DEFAULT NULL,
    IN p_MetadataJSON_Clear BOOLEAN DEFAULT FALSE,
    IN p_MetadataJSON TEXT DEFAULT NULL,
    IN p_IsPrimary BOOLEAN DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwProfessionalCredentials" AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
UPDATE
        __mj_BizAppsReferrals."ProfessionalCredential"
    SET
        "ProfessionalProfileID" = COALESCE(p_ProfessionalProfileID, "ProfessionalProfileID"),
        "JurisdictionID" = CASE WHEN p_JurisdictionID_Clear = TRUE THEN NULL ELSE COALESCE(p_JurisdictionID, "JurisdictionID") END,
        "CredentialCode" = COALESCE(p_CredentialCode, "CredentialCode"),
        "CredentialName" = COALESCE(p_CredentialName, "CredentialName"),
        "IssuerName" = CASE WHEN p_IssuerName_Clear = TRUE THEN NULL ELSE COALESCE(p_IssuerName, "IssuerName") END,
        "ProviderKey" = COALESCE(p_ProviderKey, "ProviderKey"),
        "ExternalReferenceID" = CASE WHEN p_ExternalReferenceID_Clear = TRUE THEN NULL ELSE COALESCE(p_ExternalReferenceID, "ExternalReferenceID") END,
        "VerificationStatus" = COALESCE(p_VerificationStatus, "VerificationStatus"),
        "IssuedAt" = CASE WHEN p_IssuedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_IssuedAt, "IssuedAt") END,
        "ExpiresAt" = CASE WHEN p_ExpiresAt_Clear = TRUE THEN NULL ELSE COALESCE(p_ExpiresAt, "ExpiresAt") END,
        "VerifiedAt" = CASE WHEN p_VerifiedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_VerifiedAt, "VerifiedAt") END,
        "VerifiedByPersonID" = CASE WHEN p_VerifiedByPersonID_Clear = TRUE THEN NULL ELSE COALESCE(p_VerifiedByPersonID, "VerifiedByPersonID") END,
        "EvidenceURL" = CASE WHEN p_EvidenceURL_Clear = TRUE THEN NULL ELSE COALESCE(p_EvidenceURL, "EvidenceURL") END,
        "MetadataJSON" = CASE WHEN p_MetadataJSON_Clear = TRUE THEN NULL ELSE COALESCE(p_MetadataJSON, "MetadataJSON") END,
        "IsPrimary" = COALESCE(p_IsPrimary, "IsPrimary"),
        "__mj_UpdatedAt" = NOW()
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwProfessionalCredentials" WHERE 1=0;
    ELSE
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwProfessionalCredentials" WHERE "ID" = p_ID;
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spDeleteProfessionalCredential'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalCredential"(
    IN p_ID UUID
)
RETURNS TABLE("_result_id" UUID) AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
DELETE FROM
        __mj_BizAppsReferrals."ProfessionalCredential"
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT NULL::UUID AS "_result_id";
    ELSE
        RETURN QUERY SELECT p_ID::UUID AS "_result_id";
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spCreateProfessionalJurisdiction'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spCreateProfessionalJurisdiction"(
    IN p_ID UUID DEFAULT NULL,
    IN p_ProfessionalProfileID UUID DEFAULT NULL,
    IN p_JurisdictionID UUID DEFAULT NULL,
    IN p_LicenseNumber_Clear BOOLEAN DEFAULT FALSE,
    IN p_LicenseNumber VARCHAR(100) DEFAULT NULL,
    IN p_AdmissionYear_Clear BOOLEAN DEFAULT FALSE,
    IN p_AdmissionYear INTEGER DEFAULT NULL,
    IN p_StandingStatus VARCHAR(30) DEFAULT NULL,
    IN p_IsPrimary BOOLEAN DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwProfessionalJurisdictions" AS
$$
BEGIN
IF p_ID IS NOT NULL THEN
        -- User provided a value, use it
        INSERT INTO __mj_BizAppsReferrals."ProfessionalJurisdiction"
            (
                "ID",
                "ProfessionalProfileID",
                "JurisdictionID",
                "LicenseNumber",
                "AdmissionYear",
                "StandingStatus",
                "IsPrimary"
            )
        VALUES
            (
                p_ID,
                p_ProfessionalProfileID,
                p_JurisdictionID,
                CASE WHEN p_LicenseNumber_Clear = TRUE THEN NULL ELSE COALESCE(p_LicenseNumber, NULL) END,
                CASE WHEN p_AdmissionYear_Clear = TRUE THEN NULL ELSE COALESCE(p_AdmissionYear, NULL) END,
                COALESCE(p_StandingStatus, 'GoodStanding'),
                COALESCE(p_IsPrimary, FALSE)
            );
    ELSE
        -- No value provided, let database use its default (e.g., gen_random_uuid())
        INSERT INTO __mj_BizAppsReferrals."ProfessionalJurisdiction"
            (
                "ProfessionalProfileID",
                "JurisdictionID",
                "LicenseNumber",
                "AdmissionYear",
                "StandingStatus",
                "IsPrimary"
            )
        VALUES
            (
                p_ProfessionalProfileID,
                p_JurisdictionID,
                CASE WHEN p_LicenseNumber_Clear = TRUE THEN NULL ELSE COALESCE(p_LicenseNumber, NULL) END,
                CASE WHEN p_AdmissionYear_Clear = TRUE THEN NULL ELSE COALESCE(p_AdmissionYear, NULL) END,
                COALESCE(p_StandingStatus, 'GoodStanding'),
                COALESCE(p_IsPrimary, FALSE)
            );
    END IF;
    -- return the new record from the base view, which might have some calculated fields
    RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwProfessionalJurisdictions" WHERE "ID" = p_ID;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spUpdateProfessionalJurisdiction'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalJurisdiction"(
    IN p_ID UUID,
    IN p_ProfessionalProfileID UUID DEFAULT NULL,
    IN p_JurisdictionID UUID DEFAULT NULL,
    IN p_LicenseNumber_Clear BOOLEAN DEFAULT FALSE,
    IN p_LicenseNumber VARCHAR(100) DEFAULT NULL,
    IN p_AdmissionYear_Clear BOOLEAN DEFAULT FALSE,
    IN p_AdmissionYear INTEGER DEFAULT NULL,
    IN p_StandingStatus VARCHAR(30) DEFAULT NULL,
    IN p_IsPrimary BOOLEAN DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwProfessionalJurisdictions" AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
UPDATE
        __mj_BizAppsReferrals."ProfessionalJurisdiction"
    SET
        "ProfessionalProfileID" = COALESCE(p_ProfessionalProfileID, "ProfessionalProfileID"),
        "JurisdictionID" = COALESCE(p_JurisdictionID, "JurisdictionID"),
        "LicenseNumber" = CASE WHEN p_LicenseNumber_Clear = TRUE THEN NULL ELSE COALESCE(p_LicenseNumber, "LicenseNumber") END,
        "AdmissionYear" = CASE WHEN p_AdmissionYear_Clear = TRUE THEN NULL ELSE COALESCE(p_AdmissionYear, "AdmissionYear") END,
        "StandingStatus" = COALESCE(p_StandingStatus, "StandingStatus"),
        "IsPrimary" = COALESCE(p_IsPrimary, "IsPrimary"),
        "__mj_UpdatedAt" = NOW()
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwProfessionalJurisdictions" WHERE 1=0;
    ELSE
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwProfessionalJurisdictions" WHERE "ID" = p_ID;
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spDeleteProfessionalJurisdiction'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalJurisdiction"(
    IN p_ID UUID
)
RETURNS TABLE("_result_id" UUID) AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
DELETE FROM
        __mj_BizAppsReferrals."ProfessionalJurisdiction"
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT NULL::UUID AS "_result_id";
    ELSE
        RETURN QUERY SELECT p_ID::UUID AS "_result_id";
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spCreateProfessionalPracticeArea'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spCreateProfessionalPracticeArea"(
    IN p_ID UUID DEFAULT NULL,
    IN p_ProfessionalProfileID UUID DEFAULT NULL,
    IN p_PracticeAreaID UUID DEFAULT NULL,
    IN p_ProficiencyLevel VARCHAR(30) DEFAULT NULL,
    IN p_YearsInPractice INTEGER DEFAULT NULL,
    IN p_IsPrimary BOOLEAN DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwProfessionalPracticeAreas" AS
$$
BEGIN
IF p_ID IS NOT NULL THEN
        -- User provided a value, use it
        INSERT INTO __mj_BizAppsReferrals."ProfessionalPracticeArea"
            (
                "ID",
                "ProfessionalProfileID",
                "PracticeAreaID",
                "ProficiencyLevel",
                "YearsInPractice",
                "IsPrimary"
            )
        VALUES
            (
                p_ID,
                p_ProfessionalProfileID,
                p_PracticeAreaID,
                COALESCE(p_ProficiencyLevel, 'Standard'),
                COALESCE(p_YearsInPractice, 0),
                COALESCE(p_IsPrimary, FALSE)
            );
    ELSE
        -- No value provided, let database use its default (e.g., gen_random_uuid())
        INSERT INTO __mj_BizAppsReferrals."ProfessionalPracticeArea"
            (
                "ProfessionalProfileID",
                "PracticeAreaID",
                "ProficiencyLevel",
                "YearsInPractice",
                "IsPrimary"
            )
        VALUES
            (
                p_ProfessionalProfileID,
                p_PracticeAreaID,
                COALESCE(p_ProficiencyLevel, 'Standard'),
                COALESCE(p_YearsInPractice, 0),
                COALESCE(p_IsPrimary, FALSE)
            );
    END IF;
    -- return the new record from the base view, which might have some calculated fields
    RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwProfessionalPracticeAreas" WHERE "ID" = p_ID;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spUpdateProfessionalPracticeArea'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalPracticeArea"(
    IN p_ID UUID,
    IN p_ProfessionalProfileID UUID DEFAULT NULL,
    IN p_PracticeAreaID UUID DEFAULT NULL,
    IN p_ProficiencyLevel VARCHAR(30) DEFAULT NULL,
    IN p_YearsInPractice INTEGER DEFAULT NULL,
    IN p_IsPrimary BOOLEAN DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwProfessionalPracticeAreas" AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
UPDATE
        __mj_BizAppsReferrals."ProfessionalPracticeArea"
    SET
        "ProfessionalProfileID" = COALESCE(p_ProfessionalProfileID, "ProfessionalProfileID"),
        "PracticeAreaID" = COALESCE(p_PracticeAreaID, "PracticeAreaID"),
        "ProficiencyLevel" = COALESCE(p_ProficiencyLevel, "ProficiencyLevel"),
        "YearsInPractice" = COALESCE(p_YearsInPractice, "YearsInPractice"),
        "IsPrimary" = COALESCE(p_IsPrimary, "IsPrimary"),
        "__mj_UpdatedAt" = NOW()
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwProfessionalPracticeAreas" WHERE 1=0;
    ELSE
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwProfessionalPracticeAreas" WHERE "ID" = p_ID;
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spDeleteProfessionalPracticeArea'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalPracticeArea"(
    IN p_ID UUID
)
RETURNS TABLE("_result_id" UUID) AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
DELETE FROM
        __mj_BizAppsReferrals."ProfessionalPracticeArea"
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT NULL::UUID AS "_result_id";
    ELSE
        RETURN QUERY SELECT p_ID::UUID AS "_result_id";
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spCreateProfessionalProfile'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spCreateProfessionalProfile"(
    IN p_ID UUID DEFAULT NULL,
    IN p_PersonID_Clear BOOLEAN DEFAULT FALSE,
    IN p_PersonID UUID DEFAULT NULL,
    IN p_OrganizationID_Clear BOOLEAN DEFAULT FALSE,
    IN p_OrganizationID UUID DEFAULT NULL,
    IN p_UserID_Clear BOOLEAN DEFAULT FALSE,
    IN p_UserID UUID DEFAULT NULL,
    IN p_DisplayName VARCHAR(200) DEFAULT NULL,
    IN p_FirmName_Clear BOOLEAN DEFAULT FALSE,
    IN p_FirmName VARCHAR(200) DEFAULT NULL,
    IN p_Email VARCHAR(255) DEFAULT NULL,
    IN p_Phone_Clear BOOLEAN DEFAULT FALSE,
    IN p_Phone VARCHAR(50) DEFAULT NULL,
    IN p_LicenseNumber_Clear BOOLEAN DEFAULT FALSE,
    IN p_LicenseNumber VARCHAR(100) DEFAULT NULL,
    IN p_VerificationStatus VARCHAR(30) DEFAULT NULL,
    IN p_AvailabilityStatus VARCHAR(30) DEFAULT NULL,
    IN p_Bio_Clear BOOLEAN DEFAULT FALSE,
    IN p_Bio TEXT DEFAULT NULL,
    IN p_YearsExperience INTEGER DEFAULT NULL,
    IN p_Languages_Clear BOOLEAN DEFAULT FALSE,
    IN p_Languages VARCHAR(255) DEFAULT NULL,
    IN p_HourlyRateMin_Clear BOOLEAN DEFAULT FALSE,
    IN p_HourlyRateMin NUMERIC(10,2) DEFAULT NULL,
    IN p_HourlyRateMax_Clear BOOLEAN DEFAULT FALSE,
    IN p_HourlyRateMax NUMERIC(10,2) DEFAULT NULL,
    IN p_AcceptsProBono BOOLEAN DEFAULT NULL,
    IN p_AcceptsContingency BOOLEAN DEFAULT NULL,
    IN p_ActiveReferralCount INTEGER DEFAULT NULL,
    IN p_MaxConcurrentReferrals INTEGER DEFAULT NULL,
    IN p_AverageResponseHours_Clear BOOLEAN DEFAULT FALSE,
    IN p_AverageResponseHours NUMERIC(6,2) DEFAULT NULL,
    IN p_AverageRating_Clear BOOLEAN DEFAULT FALSE,
    IN p_AverageRating NUMERIC(3,2) DEFAULT NULL,
    IN p_TotalAcceptedCount INTEGER DEFAULT NULL,
    IN p_TotalCompletedCount INTEGER DEFAULT NULL,
    IN p_IsActive BOOLEAN DEFAULT NULL,
    IN p_ReadinessScore_Clear BOOLEAN DEFAULT FALSE,
    IN p_ReadinessScore NUMERIC(5,2) DEFAULT NULL,
    IN p_ReciprocityIndex_Clear BOOLEAN DEFAULT FALSE,
    IN p_ReciprocityIndex NUMERIC(6,3) DEFAULT NULL,
    IN p_ReadinessComputedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_ReadinessComputedAt TIMESTAMPTZ DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwProfessionalProfiles" AS
$$
BEGIN
IF p_ID IS NOT NULL THEN
        -- User provided a value, use it
        INSERT INTO __mj_BizAppsReferrals."ProfessionalProfile"
            (
                "ID",
                "PersonID",
                "OrganizationID",
                "UserID",
                "DisplayName",
                "FirmName",
                "Email",
                "Phone",
                "LicenseNumber",
                "VerificationStatus",
                "AvailabilityStatus",
                "Bio",
                "YearsExperience",
                "Languages",
                "HourlyRateMin",
                "HourlyRateMax",
                "AcceptsProBono",
                "AcceptsContingency",
                "ActiveReferralCount",
                "MaxConcurrentReferrals",
                "AverageResponseHours",
                "AverageRating",
                "TotalAcceptedCount",
                "TotalCompletedCount",
                "IsActive",
                "ReadinessScore",
                "ReciprocityIndex",
                "ReadinessComputedAt"
            )
        VALUES
            (
                p_ID,
                CASE WHEN p_PersonID_Clear = TRUE THEN NULL ELSE COALESCE(p_PersonID, NULL) END,
                CASE WHEN p_OrganizationID_Clear = TRUE THEN NULL ELSE COALESCE(p_OrganizationID, NULL) END,
                CASE WHEN p_UserID_Clear = TRUE THEN NULL ELSE COALESCE(p_UserID, NULL) END,
                p_DisplayName,
                CASE WHEN p_FirmName_Clear = TRUE THEN NULL ELSE COALESCE(p_FirmName, NULL) END,
                p_Email,
                CASE WHEN p_Phone_Clear = TRUE THEN NULL ELSE COALESCE(p_Phone, NULL) END,
                CASE WHEN p_LicenseNumber_Clear = TRUE THEN NULL ELSE COALESCE(p_LicenseNumber, NULL) END,
                COALESCE(p_VerificationStatus, 'Pending'),
                COALESCE(p_AvailabilityStatus, 'Available'),
                CASE WHEN p_Bio_Clear = TRUE THEN NULL ELSE COALESCE(p_Bio, NULL) END,
                COALESCE(p_YearsExperience, 0),
                CASE WHEN p_Languages_Clear = TRUE THEN NULL ELSE COALESCE(p_Languages, 'English') END,
                CASE WHEN p_HourlyRateMin_Clear = TRUE THEN NULL ELSE COALESCE(p_HourlyRateMin, NULL) END,
                CASE WHEN p_HourlyRateMax_Clear = TRUE THEN NULL ELSE COALESCE(p_HourlyRateMax, NULL) END,
                COALESCE(p_AcceptsProBono, FALSE),
                COALESCE(p_AcceptsContingency, FALSE),
                COALESCE(p_ActiveReferralCount, 0),
                COALESCE(p_MaxConcurrentReferrals, 10),
                CASE WHEN p_AverageResponseHours_Clear = TRUE THEN NULL ELSE COALESCE(p_AverageResponseHours, NULL) END,
                CASE WHEN p_AverageRating_Clear = TRUE THEN NULL ELSE COALESCE(p_AverageRating, NULL) END,
                COALESCE(p_TotalAcceptedCount, 0),
                COALESCE(p_TotalCompletedCount, 0),
                COALESCE(p_IsActive, TRUE),
                CASE WHEN p_ReadinessScore_Clear = TRUE THEN NULL ELSE COALESCE(p_ReadinessScore, NULL) END,
                CASE WHEN p_ReciprocityIndex_Clear = TRUE THEN NULL ELSE COALESCE(p_ReciprocityIndex, NULL) END,
                CASE WHEN p_ReadinessComputedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_ReadinessComputedAt, NULL) END
            );
    ELSE
        -- No value provided, let database use its default (e.g., gen_random_uuid())
        INSERT INTO __mj_BizAppsReferrals."ProfessionalProfile"
            (
                "PersonID",
                "OrganizationID",
                "UserID",
                "DisplayName",
                "FirmName",
                "Email",
                "Phone",
                "LicenseNumber",
                "VerificationStatus",
                "AvailabilityStatus",
                "Bio",
                "YearsExperience",
                "Languages",
                "HourlyRateMin",
                "HourlyRateMax",
                "AcceptsProBono",
                "AcceptsContingency",
                "ActiveReferralCount",
                "MaxConcurrentReferrals",
                "AverageResponseHours",
                "AverageRating",
                "TotalAcceptedCount",
                "TotalCompletedCount",
                "IsActive",
                "ReadinessScore",
                "ReciprocityIndex",
                "ReadinessComputedAt"
            )
        VALUES
            (
                CASE WHEN p_PersonID_Clear = TRUE THEN NULL ELSE COALESCE(p_PersonID, NULL) END,
                CASE WHEN p_OrganizationID_Clear = TRUE THEN NULL ELSE COALESCE(p_OrganizationID, NULL) END,
                CASE WHEN p_UserID_Clear = TRUE THEN NULL ELSE COALESCE(p_UserID, NULL) END,
                p_DisplayName,
                CASE WHEN p_FirmName_Clear = TRUE THEN NULL ELSE COALESCE(p_FirmName, NULL) END,
                p_Email,
                CASE WHEN p_Phone_Clear = TRUE THEN NULL ELSE COALESCE(p_Phone, NULL) END,
                CASE WHEN p_LicenseNumber_Clear = TRUE THEN NULL ELSE COALESCE(p_LicenseNumber, NULL) END,
                COALESCE(p_VerificationStatus, 'Pending'),
                COALESCE(p_AvailabilityStatus, 'Available'),
                CASE WHEN p_Bio_Clear = TRUE THEN NULL ELSE COALESCE(p_Bio, NULL) END,
                COALESCE(p_YearsExperience, 0),
                CASE WHEN p_Languages_Clear = TRUE THEN NULL ELSE COALESCE(p_Languages, 'English') END,
                CASE WHEN p_HourlyRateMin_Clear = TRUE THEN NULL ELSE COALESCE(p_HourlyRateMin, NULL) END,
                CASE WHEN p_HourlyRateMax_Clear = TRUE THEN NULL ELSE COALESCE(p_HourlyRateMax, NULL) END,
                COALESCE(p_AcceptsProBono, FALSE),
                COALESCE(p_AcceptsContingency, FALSE),
                COALESCE(p_ActiveReferralCount, 0),
                COALESCE(p_MaxConcurrentReferrals, 10),
                CASE WHEN p_AverageResponseHours_Clear = TRUE THEN NULL ELSE COALESCE(p_AverageResponseHours, NULL) END,
                CASE WHEN p_AverageRating_Clear = TRUE THEN NULL ELSE COALESCE(p_AverageRating, NULL) END,
                COALESCE(p_TotalAcceptedCount, 0),
                COALESCE(p_TotalCompletedCount, 0),
                COALESCE(p_IsActive, TRUE),
                CASE WHEN p_ReadinessScore_Clear = TRUE THEN NULL ELSE COALESCE(p_ReadinessScore, NULL) END,
                CASE WHEN p_ReciprocityIndex_Clear = TRUE THEN NULL ELSE COALESCE(p_ReciprocityIndex, NULL) END,
                CASE WHEN p_ReadinessComputedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_ReadinessComputedAt, NULL) END
            );
    END IF;
    -- return the new record from the base view, which might have some calculated fields
    RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwProfessionalProfiles" WHERE "ID" = p_ID;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spUpdateProfessionalProfile'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalProfile"(
    IN p_ID UUID,
    IN p_PersonID_Clear BOOLEAN DEFAULT FALSE,
    IN p_PersonID UUID DEFAULT NULL,
    IN p_OrganizationID_Clear BOOLEAN DEFAULT FALSE,
    IN p_OrganizationID UUID DEFAULT NULL,
    IN p_UserID_Clear BOOLEAN DEFAULT FALSE,
    IN p_UserID UUID DEFAULT NULL,
    IN p_DisplayName VARCHAR(200) DEFAULT NULL,
    IN p_FirmName_Clear BOOLEAN DEFAULT FALSE,
    IN p_FirmName VARCHAR(200) DEFAULT NULL,
    IN p_Email VARCHAR(255) DEFAULT NULL,
    IN p_Phone_Clear BOOLEAN DEFAULT FALSE,
    IN p_Phone VARCHAR(50) DEFAULT NULL,
    IN p_LicenseNumber_Clear BOOLEAN DEFAULT FALSE,
    IN p_LicenseNumber VARCHAR(100) DEFAULT NULL,
    IN p_VerificationStatus VARCHAR(30) DEFAULT NULL,
    IN p_AvailabilityStatus VARCHAR(30) DEFAULT NULL,
    IN p_Bio_Clear BOOLEAN DEFAULT FALSE,
    IN p_Bio TEXT DEFAULT NULL,
    IN p_YearsExperience INTEGER DEFAULT NULL,
    IN p_Languages_Clear BOOLEAN DEFAULT FALSE,
    IN p_Languages VARCHAR(255) DEFAULT NULL,
    IN p_HourlyRateMin_Clear BOOLEAN DEFAULT FALSE,
    IN p_HourlyRateMin NUMERIC(10,2) DEFAULT NULL,
    IN p_HourlyRateMax_Clear BOOLEAN DEFAULT FALSE,
    IN p_HourlyRateMax NUMERIC(10,2) DEFAULT NULL,
    IN p_AcceptsProBono BOOLEAN DEFAULT NULL,
    IN p_AcceptsContingency BOOLEAN DEFAULT NULL,
    IN p_ActiveReferralCount INTEGER DEFAULT NULL,
    IN p_MaxConcurrentReferrals INTEGER DEFAULT NULL,
    IN p_AverageResponseHours_Clear BOOLEAN DEFAULT FALSE,
    IN p_AverageResponseHours NUMERIC(6,2) DEFAULT NULL,
    IN p_AverageRating_Clear BOOLEAN DEFAULT FALSE,
    IN p_AverageRating NUMERIC(3,2) DEFAULT NULL,
    IN p_TotalAcceptedCount INTEGER DEFAULT NULL,
    IN p_TotalCompletedCount INTEGER DEFAULT NULL,
    IN p_IsActive BOOLEAN DEFAULT NULL,
    IN p_ReadinessScore_Clear BOOLEAN DEFAULT FALSE,
    IN p_ReadinessScore NUMERIC(5,2) DEFAULT NULL,
    IN p_ReciprocityIndex_Clear BOOLEAN DEFAULT FALSE,
    IN p_ReciprocityIndex NUMERIC(6,3) DEFAULT NULL,
    IN p_ReadinessComputedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_ReadinessComputedAt TIMESTAMPTZ DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwProfessionalProfiles" AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
UPDATE
        __mj_BizAppsReferrals."ProfessionalProfile"
    SET
        "PersonID" = CASE WHEN p_PersonID_Clear = TRUE THEN NULL ELSE COALESCE(p_PersonID, "PersonID") END,
        "OrganizationID" = CASE WHEN p_OrganizationID_Clear = TRUE THEN NULL ELSE COALESCE(p_OrganizationID, "OrganizationID") END,
        "UserID" = CASE WHEN p_UserID_Clear = TRUE THEN NULL ELSE COALESCE(p_UserID, "UserID") END,
        "DisplayName" = COALESCE(p_DisplayName, "DisplayName"),
        "FirmName" = CASE WHEN p_FirmName_Clear = TRUE THEN NULL ELSE COALESCE(p_FirmName, "FirmName") END,
        "Email" = COALESCE(p_Email, "Email"),
        "Phone" = CASE WHEN p_Phone_Clear = TRUE THEN NULL ELSE COALESCE(p_Phone, "Phone") END,
        "LicenseNumber" = CASE WHEN p_LicenseNumber_Clear = TRUE THEN NULL ELSE COALESCE(p_LicenseNumber, "LicenseNumber") END,
        "VerificationStatus" = COALESCE(p_VerificationStatus, "VerificationStatus"),
        "AvailabilityStatus" = COALESCE(p_AvailabilityStatus, "AvailabilityStatus"),
        "Bio" = CASE WHEN p_Bio_Clear = TRUE THEN NULL ELSE COALESCE(p_Bio, "Bio") END,
        "YearsExperience" = COALESCE(p_YearsExperience, "YearsExperience"),
        "Languages" = CASE WHEN p_Languages_Clear = TRUE THEN NULL ELSE COALESCE(p_Languages, "Languages") END,
        "HourlyRateMin" = CASE WHEN p_HourlyRateMin_Clear = TRUE THEN NULL ELSE COALESCE(p_HourlyRateMin, "HourlyRateMin") END,
        "HourlyRateMax" = CASE WHEN p_HourlyRateMax_Clear = TRUE THEN NULL ELSE COALESCE(p_HourlyRateMax, "HourlyRateMax") END,
        "AcceptsProBono" = COALESCE(p_AcceptsProBono, "AcceptsProBono"),
        "AcceptsContingency" = COALESCE(p_AcceptsContingency, "AcceptsContingency"),
        "ActiveReferralCount" = COALESCE(p_ActiveReferralCount, "ActiveReferralCount"),
        "MaxConcurrentReferrals" = COALESCE(p_MaxConcurrentReferrals, "MaxConcurrentReferrals"),
        "AverageResponseHours" = CASE WHEN p_AverageResponseHours_Clear = TRUE THEN NULL ELSE COALESCE(p_AverageResponseHours, "AverageResponseHours") END,
        "AverageRating" = CASE WHEN p_AverageRating_Clear = TRUE THEN NULL ELSE COALESCE(p_AverageRating, "AverageRating") END,
        "TotalAcceptedCount" = COALESCE(p_TotalAcceptedCount, "TotalAcceptedCount"),
        "TotalCompletedCount" = COALESCE(p_TotalCompletedCount, "TotalCompletedCount"),
        "IsActive" = COALESCE(p_IsActive, "IsActive"),
        "ReadinessScore" = CASE WHEN p_ReadinessScore_Clear = TRUE THEN NULL ELSE COALESCE(p_ReadinessScore, "ReadinessScore") END,
        "ReciprocityIndex" = CASE WHEN p_ReciprocityIndex_Clear = TRUE THEN NULL ELSE COALESCE(p_ReciprocityIndex, "ReciprocityIndex") END,
        "ReadinessComputedAt" = CASE WHEN p_ReadinessComputedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_ReadinessComputedAt, "ReadinessComputedAt") END,
        "__mj_UpdatedAt" = NOW()
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwProfessionalProfiles" WHERE 1=0;
    ELSE
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwProfessionalProfiles" WHERE "ID" = p_ID;
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spDeleteProfessionalProfile'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalProfile"(
    IN p_ID UUID
)
RETURNS TABLE("_result_id" UUID) AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
DELETE FROM
        __mj_BizAppsReferrals."ProfessionalProfile"
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT NULL::UUID AS "_result_id";
    ELSE
        RETURN QUERY SELECT p_ID::UUID AS "_result_id";
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spCreateReciprocitySnapshot'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spCreateReciprocitySnapshot"(
    IN p_ID UUID DEFAULT NULL,
    IN p_ProfessionalProfileID UUID DEFAULT NULL,
    IN p_ComputedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_PeriodStart DATE DEFAULT NULL,
    IN p_PeriodEnd DATE DEFAULT NULL,
    IN p_ReferralsSent INTEGER DEFAULT NULL,
    IN p_ReferralsReceived INTEGER DEFAULT NULL,
    IN p_ReferralsAccepted INTEGER DEFAULT NULL,
    IN p_ReferralsResolved INTEGER DEFAULT NULL,
    IN p_SLABreachCount INTEGER DEFAULT NULL,
    IN p_AcceptanceRate NUMERIC(5,4) DEFAULT NULL,
    IN p_MedianResponseHours_Clear BOOLEAN DEFAULT FALSE,
    IN p_MedianResponseHours NUMERIC(8,2) DEFAULT NULL,
    IN p_ReciprocityIndex NUMERIC(6,3) DEFAULT NULL,
    IN p_AttributedFeeTotal NUMERIC(14,2) DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwReciprocitySnapshots" AS
$$
BEGIN
IF p_ID IS NOT NULL THEN
        -- User provided a value, use it
        INSERT INTO __mj_BizAppsReferrals."ReciprocitySnapshot"
            (
                "ID",
                "ProfessionalProfileID",
                "ComputedAt",
                "PeriodStart",
                "PeriodEnd",
                "ReferralsSent",
                "ReferralsReceived",
                "ReferralsAccepted",
                "ReferralsResolved",
                "SLABreachCount",
                "AcceptanceRate",
                "MedianResponseHours",
                "ReciprocityIndex",
                "AttributedFeeTotal"
            )
        VALUES
            (
                p_ID,
                p_ProfessionalProfileID,
                COALESCE(p_ComputedAt, NOW()),
                p_PeriodStart,
                p_PeriodEnd,
                COALESCE(p_ReferralsSent, 0),
                COALESCE(p_ReferralsReceived, 0),
                COALESCE(p_ReferralsAccepted, 0),
                COALESCE(p_ReferralsResolved, 0),
                COALESCE(p_SLABreachCount, 0),
                COALESCE(p_AcceptanceRate, 0),
                CASE WHEN p_MedianResponseHours_Clear = TRUE THEN NULL ELSE COALESCE(p_MedianResponseHours, NULL) END,
                COALESCE(p_ReciprocityIndex, 0),
                COALESCE(p_AttributedFeeTotal, 0)
            );
    ELSE
        -- No value provided, let database use its default (e.g., gen_random_uuid())
        INSERT INTO __mj_BizAppsReferrals."ReciprocitySnapshot"
            (
                "ProfessionalProfileID",
                "ComputedAt",
                "PeriodStart",
                "PeriodEnd",
                "ReferralsSent",
                "ReferralsReceived",
                "ReferralsAccepted",
                "ReferralsResolved",
                "SLABreachCount",
                "AcceptanceRate",
                "MedianResponseHours",
                "ReciprocityIndex",
                "AttributedFeeTotal"
            )
        VALUES
            (
                p_ProfessionalProfileID,
                COALESCE(p_ComputedAt, NOW()),
                p_PeriodStart,
                p_PeriodEnd,
                COALESCE(p_ReferralsSent, 0),
                COALESCE(p_ReferralsReceived, 0),
                COALESCE(p_ReferralsAccepted, 0),
                COALESCE(p_ReferralsResolved, 0),
                COALESCE(p_SLABreachCount, 0),
                COALESCE(p_AcceptanceRate, 0),
                CASE WHEN p_MedianResponseHours_Clear = TRUE THEN NULL ELSE COALESCE(p_MedianResponseHours, NULL) END,
                COALESCE(p_ReciprocityIndex, 0),
                COALESCE(p_AttributedFeeTotal, 0)
            );
    END IF;
    -- return the new record from the base view, which might have some calculated fields
    RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReciprocitySnapshots" WHERE "ID" = p_ID;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spUpdateReciprocitySnapshot'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spUpdateReciprocitySnapshot"(
    IN p_ID UUID,
    IN p_ProfessionalProfileID UUID DEFAULT NULL,
    IN p_ComputedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_PeriodStart DATE DEFAULT NULL,
    IN p_PeriodEnd DATE DEFAULT NULL,
    IN p_ReferralsSent INTEGER DEFAULT NULL,
    IN p_ReferralsReceived INTEGER DEFAULT NULL,
    IN p_ReferralsAccepted INTEGER DEFAULT NULL,
    IN p_ReferralsResolved INTEGER DEFAULT NULL,
    IN p_SLABreachCount INTEGER DEFAULT NULL,
    IN p_AcceptanceRate NUMERIC(5,4) DEFAULT NULL,
    IN p_MedianResponseHours_Clear BOOLEAN DEFAULT FALSE,
    IN p_MedianResponseHours NUMERIC(8,2) DEFAULT NULL,
    IN p_ReciprocityIndex NUMERIC(6,3) DEFAULT NULL,
    IN p_AttributedFeeTotal NUMERIC(14,2) DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwReciprocitySnapshots" AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
UPDATE
        __mj_BizAppsReferrals."ReciprocitySnapshot"
    SET
        "ProfessionalProfileID" = COALESCE(p_ProfessionalProfileID, "ProfessionalProfileID"),
        "ComputedAt" = COALESCE(p_ComputedAt, "ComputedAt"),
        "PeriodStart" = COALESCE(p_PeriodStart, "PeriodStart"),
        "PeriodEnd" = COALESCE(p_PeriodEnd, "PeriodEnd"),
        "ReferralsSent" = COALESCE(p_ReferralsSent, "ReferralsSent"),
        "ReferralsReceived" = COALESCE(p_ReferralsReceived, "ReferralsReceived"),
        "ReferralsAccepted" = COALESCE(p_ReferralsAccepted, "ReferralsAccepted"),
        "ReferralsResolved" = COALESCE(p_ReferralsResolved, "ReferralsResolved"),
        "SLABreachCount" = COALESCE(p_SLABreachCount, "SLABreachCount"),
        "AcceptanceRate" = COALESCE(p_AcceptanceRate, "AcceptanceRate"),
        "MedianResponseHours" = CASE WHEN p_MedianResponseHours_Clear = TRUE THEN NULL ELSE COALESCE(p_MedianResponseHours, "MedianResponseHours") END,
        "ReciprocityIndex" = COALESCE(p_ReciprocityIndex, "ReciprocityIndex"),
        "AttributedFeeTotal" = COALESCE(p_AttributedFeeTotal, "AttributedFeeTotal"),
        "__mj_UpdatedAt" = NOW()
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReciprocitySnapshots" WHERE 1=0;
    ELSE
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReciprocitySnapshots" WHERE "ID" = p_ID;
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spDeleteReciprocitySnapshot'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spDeleteReciprocitySnapshot"(
    IN p_ID UUID
)
RETURNS TABLE("_result_id" UUID) AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
DELETE FROM
        __mj_BizAppsReferrals."ReciprocitySnapshot"
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT NULL::UUID AS "_result_id";
    ELSE
        RETURN QUERY SELECT p_ID::UUID AS "_result_id";
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spCreateReferralAssignment'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spCreateReferralAssignment"(
    IN p_ID UUID DEFAULT NULL,
    IN p_ReferralRequestID UUID DEFAULT NULL,
    IN p_ProfessionalProfileID UUID DEFAULT NULL,
    IN p_CascadeOrder INTEGER DEFAULT NULL,
    IN p_MatchScore NUMERIC(5,2) DEFAULT NULL,
    IN p_ScoreBreakdownJSON_Clear BOOLEAN DEFAULT FALSE,
    IN p_ScoreBreakdownJSON TEXT DEFAULT NULL,
    IN p_ConflictStatus VARCHAR(30) DEFAULT NULL,
    IN p_ConflictReason_Clear BOOLEAN DEFAULT FALSE,
    IN p_ConflictReason TEXT DEFAULT NULL,
    IN p_Status VARCHAR(30) DEFAULT NULL,
    IN p_OfferedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_OfferedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_SLADeadlineAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_SLADeadlineAt TIMESTAMPTZ DEFAULT NULL,
    IN p_RespondedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_RespondedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_ResponseNotes_Clear BOOLEAN DEFAULT FALSE,
    IN p_ResponseNotes TEXT DEFAULT NULL,
    IN p_DeclineReason_Clear BOOLEAN DEFAULT FALSE,
    IN p_DeclineReason VARCHAR(255) DEFAULT NULL,
    IN p_SLAWarningSentAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_SLAWarningSentAt TIMESTAMPTZ DEFAULT NULL,
    IN p_ResponseHours_Clear BOOLEAN DEFAULT FALSE,
    IN p_ResponseHours NUMERIC(8,2) DEFAULT NULL,
    IN p_CompletedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_CompletedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_AIRationaleJSON_Clear BOOLEAN DEFAULT FALSE,
    IN p_AIRationaleJSON TEXT DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwReferralAssignments" AS
$$
BEGIN
IF p_ID IS NOT NULL THEN
        -- User provided a value, use it
        INSERT INTO __mj_BizAppsReferrals."ReferralAssignment"
            (
                "ID",
                "ReferralRequestID",
                "ProfessionalProfileID",
                "CascadeOrder",
                "MatchScore",
                "ScoreBreakdownJSON",
                "ConflictStatus",
                "ConflictReason",
                "Status",
                "OfferedAt",
                "SLADeadlineAt",
                "RespondedAt",
                "ResponseNotes",
                "DeclineReason",
                "SLAWarningSentAt",
                "ResponseHours",
                "CompletedAt",
                "AIRationaleJSON"
            )
        VALUES
            (
                p_ID,
                p_ReferralRequestID,
                p_ProfessionalProfileID,
                COALESCE(p_CascadeOrder, 1),
                COALESCE(p_MatchScore, 0.00),
                CASE WHEN p_ScoreBreakdownJSON_Clear = TRUE THEN NULL ELSE COALESCE(p_ScoreBreakdownJSON, NULL) END,
                COALESCE(p_ConflictStatus, 'Pending'),
                CASE WHEN p_ConflictReason_Clear = TRUE THEN NULL ELSE COALESCE(p_ConflictReason, NULL) END,
                COALESCE(p_Status, 'Queued'),
                CASE WHEN p_OfferedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_OfferedAt, NULL) END,
                CASE WHEN p_SLADeadlineAt_Clear = TRUE THEN NULL ELSE COALESCE(p_SLADeadlineAt, NULL) END,
                CASE WHEN p_RespondedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_RespondedAt, NULL) END,
                CASE WHEN p_ResponseNotes_Clear = TRUE THEN NULL ELSE COALESCE(p_ResponseNotes, NULL) END,
                CASE WHEN p_DeclineReason_Clear = TRUE THEN NULL ELSE COALESCE(p_DeclineReason, NULL) END,
                CASE WHEN p_SLAWarningSentAt_Clear = TRUE THEN NULL ELSE COALESCE(p_SLAWarningSentAt, NULL) END,
                CASE WHEN p_ResponseHours_Clear = TRUE THEN NULL ELSE COALESCE(p_ResponseHours, NULL) END,
                CASE WHEN p_CompletedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_CompletedAt, NULL) END,
                CASE WHEN p_AIRationaleJSON_Clear = TRUE THEN NULL ELSE COALESCE(p_AIRationaleJSON, NULL) END
            );
    ELSE
        -- No value provided, let database use its default (e.g., gen_random_uuid())
        INSERT INTO __mj_BizAppsReferrals."ReferralAssignment"
            (
                "ReferralRequestID",
                "ProfessionalProfileID",
                "CascadeOrder",
                "MatchScore",
                "ScoreBreakdownJSON",
                "ConflictStatus",
                "ConflictReason",
                "Status",
                "OfferedAt",
                "SLADeadlineAt",
                "RespondedAt",
                "ResponseNotes",
                "DeclineReason",
                "SLAWarningSentAt",
                "ResponseHours",
                "CompletedAt",
                "AIRationaleJSON"
            )
        VALUES
            (
                p_ReferralRequestID,
                p_ProfessionalProfileID,
                COALESCE(p_CascadeOrder, 1),
                COALESCE(p_MatchScore, 0.00),
                CASE WHEN p_ScoreBreakdownJSON_Clear = TRUE THEN NULL ELSE COALESCE(p_ScoreBreakdownJSON, NULL) END,
                COALESCE(p_ConflictStatus, 'Pending'),
                CASE WHEN p_ConflictReason_Clear = TRUE THEN NULL ELSE COALESCE(p_ConflictReason, NULL) END,
                COALESCE(p_Status, 'Queued'),
                CASE WHEN p_OfferedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_OfferedAt, NULL) END,
                CASE WHEN p_SLADeadlineAt_Clear = TRUE THEN NULL ELSE COALESCE(p_SLADeadlineAt, NULL) END,
                CASE WHEN p_RespondedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_RespondedAt, NULL) END,
                CASE WHEN p_ResponseNotes_Clear = TRUE THEN NULL ELSE COALESCE(p_ResponseNotes, NULL) END,
                CASE WHEN p_DeclineReason_Clear = TRUE THEN NULL ELSE COALESCE(p_DeclineReason, NULL) END,
                CASE WHEN p_SLAWarningSentAt_Clear = TRUE THEN NULL ELSE COALESCE(p_SLAWarningSentAt, NULL) END,
                CASE WHEN p_ResponseHours_Clear = TRUE THEN NULL ELSE COALESCE(p_ResponseHours, NULL) END,
                CASE WHEN p_CompletedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_CompletedAt, NULL) END,
                CASE WHEN p_AIRationaleJSON_Clear = TRUE THEN NULL ELSE COALESCE(p_AIRationaleJSON, NULL) END
            );
    END IF;
    -- return the new record from the base view, which might have some calculated fields
    RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralAssignments" WHERE "ID" = p_ID;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spUpdateReferralAssignment'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spUpdateReferralAssignment"(
    IN p_ID UUID,
    IN p_ReferralRequestID UUID DEFAULT NULL,
    IN p_ProfessionalProfileID UUID DEFAULT NULL,
    IN p_CascadeOrder INTEGER DEFAULT NULL,
    IN p_MatchScore NUMERIC(5,2) DEFAULT NULL,
    IN p_ScoreBreakdownJSON_Clear BOOLEAN DEFAULT FALSE,
    IN p_ScoreBreakdownJSON TEXT DEFAULT NULL,
    IN p_ConflictStatus VARCHAR(30) DEFAULT NULL,
    IN p_ConflictReason_Clear BOOLEAN DEFAULT FALSE,
    IN p_ConflictReason TEXT DEFAULT NULL,
    IN p_Status VARCHAR(30) DEFAULT NULL,
    IN p_OfferedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_OfferedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_SLADeadlineAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_SLADeadlineAt TIMESTAMPTZ DEFAULT NULL,
    IN p_RespondedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_RespondedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_ResponseNotes_Clear BOOLEAN DEFAULT FALSE,
    IN p_ResponseNotes TEXT DEFAULT NULL,
    IN p_DeclineReason_Clear BOOLEAN DEFAULT FALSE,
    IN p_DeclineReason VARCHAR(255) DEFAULT NULL,
    IN p_SLAWarningSentAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_SLAWarningSentAt TIMESTAMPTZ DEFAULT NULL,
    IN p_ResponseHours_Clear BOOLEAN DEFAULT FALSE,
    IN p_ResponseHours NUMERIC(8,2) DEFAULT NULL,
    IN p_CompletedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_CompletedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_AIRationaleJSON_Clear BOOLEAN DEFAULT FALSE,
    IN p_AIRationaleJSON TEXT DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwReferralAssignments" AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
UPDATE
        __mj_BizAppsReferrals."ReferralAssignment"
    SET
        "ReferralRequestID" = COALESCE(p_ReferralRequestID, "ReferralRequestID"),
        "ProfessionalProfileID" = COALESCE(p_ProfessionalProfileID, "ProfessionalProfileID"),
        "CascadeOrder" = COALESCE(p_CascadeOrder, "CascadeOrder"),
        "MatchScore" = COALESCE(p_MatchScore, "MatchScore"),
        "ScoreBreakdownJSON" = CASE WHEN p_ScoreBreakdownJSON_Clear = TRUE THEN NULL ELSE COALESCE(p_ScoreBreakdownJSON, "ScoreBreakdownJSON") END,
        "ConflictStatus" = COALESCE(p_ConflictStatus, "ConflictStatus"),
        "ConflictReason" = CASE WHEN p_ConflictReason_Clear = TRUE THEN NULL ELSE COALESCE(p_ConflictReason, "ConflictReason") END,
        "Status" = COALESCE(p_Status, "Status"),
        "OfferedAt" = CASE WHEN p_OfferedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_OfferedAt, "OfferedAt") END,
        "SLADeadlineAt" = CASE WHEN p_SLADeadlineAt_Clear = TRUE THEN NULL ELSE COALESCE(p_SLADeadlineAt, "SLADeadlineAt") END,
        "RespondedAt" = CASE WHEN p_RespondedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_RespondedAt, "RespondedAt") END,
        "ResponseNotes" = CASE WHEN p_ResponseNotes_Clear = TRUE THEN NULL ELSE COALESCE(p_ResponseNotes, "ResponseNotes") END,
        "DeclineReason" = CASE WHEN p_DeclineReason_Clear = TRUE THEN NULL ELSE COALESCE(p_DeclineReason, "DeclineReason") END,
        "SLAWarningSentAt" = CASE WHEN p_SLAWarningSentAt_Clear = TRUE THEN NULL ELSE COALESCE(p_SLAWarningSentAt, "SLAWarningSentAt") END,
        "ResponseHours" = CASE WHEN p_ResponseHours_Clear = TRUE THEN NULL ELSE COALESCE(p_ResponseHours, "ResponseHours") END,
        "CompletedAt" = CASE WHEN p_CompletedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_CompletedAt, "CompletedAt") END,
        "AIRationaleJSON" = CASE WHEN p_AIRationaleJSON_Clear = TRUE THEN NULL ELSE COALESCE(p_AIRationaleJSON, "AIRationaleJSON") END,
        "__mj_UpdatedAt" = NOW()
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralAssignments" WHERE 1=0;
    ELSE
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralAssignments" WHERE "ID" = p_ID;
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spDeleteReferralAssignment'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spDeleteReferralAssignment"(
    IN p_ID UUID
)
RETURNS TABLE("_result_id" UUID) AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
DELETE FROM
        __mj_BizAppsReferrals."ReferralAssignment"
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT NULL::UUID AS "_result_id";
    ELSE
        RETURN QUERY SELECT p_ID::UUID AS "_result_id";
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spCreateReferralEscalation'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spCreateReferralEscalation"(
    IN p_ID UUID DEFAULT NULL,
    IN p_ReferralRequestID UUID DEFAULT NULL,
    IN p_ReferralAssignmentID_Clear BOOLEAN DEFAULT FALSE,
    IN p_ReferralAssignmentID UUID DEFAULT NULL,
    IN p_EscalationLevel INTEGER DEFAULT NULL,
    IN p_TriggerType VARCHAR(30) DEFAULT NULL,
    IN p_Status VARCHAR(40) DEFAULT NULL,
    IN p_DedupKey VARCHAR(200) DEFAULT NULL,
    IN p_RecommendedAction_Clear BOOLEAN DEFAULT FALSE,
    IN p_RecommendedAction VARCHAR(40) DEFAULT NULL,
    IN p_NotifierKey_Clear BOOLEAN DEFAULT FALSE,
    IN p_NotifierKey VARCHAR(50) DEFAULT NULL,
    IN p_Notes_Clear BOOLEAN DEFAULT FALSE,
    IN p_Notes TEXT DEFAULT NULL,
    IN p_RaisedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_AcknowledgedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_AcknowledgedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_ResolvedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_ResolvedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_LinkedTaskID_Clear BOOLEAN DEFAULT FALSE,
    IN p_LinkedTaskID UUID DEFAULT NULL,
    IN p_AcknowledgedByPersonID_Clear BOOLEAN DEFAULT FALSE,
    IN p_AcknowledgedByPersonID UUID DEFAULT NULL,
    IN p_ResolvedByPersonID_Clear BOOLEAN DEFAULT FALSE,
    IN p_ResolvedByPersonID UUID DEFAULT NULL,
    IN p_ResolutionNotes_Clear BOOLEAN DEFAULT FALSE,
    IN p_ResolutionNotes TEXT DEFAULT NULL,
    IN p_AIRationaleJSON_Clear BOOLEAN DEFAULT FALSE,
    IN p_AIRationaleJSON TEXT DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwReferralEscalations" AS
$$
BEGIN
IF p_ID IS NOT NULL THEN
        -- User provided a value, use it
        INSERT INTO __mj_BizAppsReferrals."ReferralEscalation"
            (
                "ID",
                "ReferralRequestID",
                "ReferralAssignmentID",
                "EscalationLevel",
                "TriggerType",
                "Status",
                "DedupKey",
                "RecommendedAction",
                "NotifierKey",
                "Notes",
                "RaisedAt",
                "AcknowledgedAt",
                "ResolvedAt",
                "LinkedTaskID",
                "AcknowledgedByPersonID",
                "ResolvedByPersonID",
                "ResolutionNotes",
                "AIRationaleJSON"
            )
        VALUES
            (
                p_ID,
                p_ReferralRequestID,
                CASE WHEN p_ReferralAssignmentID_Clear = TRUE THEN NULL ELSE COALESCE(p_ReferralAssignmentID, NULL) END,
                COALESCE(p_EscalationLevel, 1),
                COALESCE(p_TriggerType, 'SLAWarning'),
                COALESCE(p_Status, 'Open'),
                p_DedupKey,
                CASE WHEN p_RecommendedAction_Clear = TRUE THEN NULL ELSE COALESCE(p_RecommendedAction, NULL) END,
                CASE WHEN p_NotifierKey_Clear = TRUE THEN NULL ELSE COALESCE(p_NotifierKey, NULL) END,
                CASE WHEN p_Notes_Clear = TRUE THEN NULL ELSE COALESCE(p_Notes, NULL) END,
                COALESCE(p_RaisedAt, NOW()),
                CASE WHEN p_AcknowledgedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_AcknowledgedAt, NULL) END,
                CASE WHEN p_ResolvedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_ResolvedAt, NULL) END,
                CASE WHEN p_LinkedTaskID_Clear = TRUE THEN NULL ELSE COALESCE(p_LinkedTaskID, NULL) END,
                CASE WHEN p_AcknowledgedByPersonID_Clear = TRUE THEN NULL ELSE COALESCE(p_AcknowledgedByPersonID, NULL) END,
                CASE WHEN p_ResolvedByPersonID_Clear = TRUE THEN NULL ELSE COALESCE(p_ResolvedByPersonID, NULL) END,
                CASE WHEN p_ResolutionNotes_Clear = TRUE THEN NULL ELSE COALESCE(p_ResolutionNotes, NULL) END,
                CASE WHEN p_AIRationaleJSON_Clear = TRUE THEN NULL ELSE COALESCE(p_AIRationaleJSON, NULL) END
            );
    ELSE
        -- No value provided, let database use its default (e.g., gen_random_uuid())
        INSERT INTO __mj_BizAppsReferrals."ReferralEscalation"
            (
                "ReferralRequestID",
                "ReferralAssignmentID",
                "EscalationLevel",
                "TriggerType",
                "Status",
                "DedupKey",
                "RecommendedAction",
                "NotifierKey",
                "Notes",
                "RaisedAt",
                "AcknowledgedAt",
                "ResolvedAt",
                "LinkedTaskID",
                "AcknowledgedByPersonID",
                "ResolvedByPersonID",
                "ResolutionNotes",
                "AIRationaleJSON"
            )
        VALUES
            (
                p_ReferralRequestID,
                CASE WHEN p_ReferralAssignmentID_Clear = TRUE THEN NULL ELSE COALESCE(p_ReferralAssignmentID, NULL) END,
                COALESCE(p_EscalationLevel, 1),
                COALESCE(p_TriggerType, 'SLAWarning'),
                COALESCE(p_Status, 'Open'),
                p_DedupKey,
                CASE WHEN p_RecommendedAction_Clear = TRUE THEN NULL ELSE COALESCE(p_RecommendedAction, NULL) END,
                CASE WHEN p_NotifierKey_Clear = TRUE THEN NULL ELSE COALESCE(p_NotifierKey, NULL) END,
                CASE WHEN p_Notes_Clear = TRUE THEN NULL ELSE COALESCE(p_Notes, NULL) END,
                COALESCE(p_RaisedAt, NOW()),
                CASE WHEN p_AcknowledgedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_AcknowledgedAt, NULL) END,
                CASE WHEN p_ResolvedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_ResolvedAt, NULL) END,
                CASE WHEN p_LinkedTaskID_Clear = TRUE THEN NULL ELSE COALESCE(p_LinkedTaskID, NULL) END,
                CASE WHEN p_AcknowledgedByPersonID_Clear = TRUE THEN NULL ELSE COALESCE(p_AcknowledgedByPersonID, NULL) END,
                CASE WHEN p_ResolvedByPersonID_Clear = TRUE THEN NULL ELSE COALESCE(p_ResolvedByPersonID, NULL) END,
                CASE WHEN p_ResolutionNotes_Clear = TRUE THEN NULL ELSE COALESCE(p_ResolutionNotes, NULL) END,
                CASE WHEN p_AIRationaleJSON_Clear = TRUE THEN NULL ELSE COALESCE(p_AIRationaleJSON, NULL) END
            );
    END IF;
    -- return the new record from the base view, which might have some calculated fields
    RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralEscalations" WHERE "ID" = p_ID;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spUpdateReferralEscalation'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spUpdateReferralEscalation"(
    IN p_ID UUID,
    IN p_ReferralRequestID UUID DEFAULT NULL,
    IN p_ReferralAssignmentID_Clear BOOLEAN DEFAULT FALSE,
    IN p_ReferralAssignmentID UUID DEFAULT NULL,
    IN p_EscalationLevel INTEGER DEFAULT NULL,
    IN p_TriggerType VARCHAR(30) DEFAULT NULL,
    IN p_Status VARCHAR(40) DEFAULT NULL,
    IN p_DedupKey VARCHAR(200) DEFAULT NULL,
    IN p_RecommendedAction_Clear BOOLEAN DEFAULT FALSE,
    IN p_RecommendedAction VARCHAR(40) DEFAULT NULL,
    IN p_NotifierKey_Clear BOOLEAN DEFAULT FALSE,
    IN p_NotifierKey VARCHAR(50) DEFAULT NULL,
    IN p_Notes_Clear BOOLEAN DEFAULT FALSE,
    IN p_Notes TEXT DEFAULT NULL,
    IN p_RaisedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_AcknowledgedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_AcknowledgedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_ResolvedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_ResolvedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_LinkedTaskID_Clear BOOLEAN DEFAULT FALSE,
    IN p_LinkedTaskID UUID DEFAULT NULL,
    IN p_AcknowledgedByPersonID_Clear BOOLEAN DEFAULT FALSE,
    IN p_AcknowledgedByPersonID UUID DEFAULT NULL,
    IN p_ResolvedByPersonID_Clear BOOLEAN DEFAULT FALSE,
    IN p_ResolvedByPersonID UUID DEFAULT NULL,
    IN p_ResolutionNotes_Clear BOOLEAN DEFAULT FALSE,
    IN p_ResolutionNotes TEXT DEFAULT NULL,
    IN p_AIRationaleJSON_Clear BOOLEAN DEFAULT FALSE,
    IN p_AIRationaleJSON TEXT DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwReferralEscalations" AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
UPDATE
        __mj_BizAppsReferrals."ReferralEscalation"
    SET
        "ReferralRequestID" = COALESCE(p_ReferralRequestID, "ReferralRequestID"),
        "ReferralAssignmentID" = CASE WHEN p_ReferralAssignmentID_Clear = TRUE THEN NULL ELSE COALESCE(p_ReferralAssignmentID, "ReferralAssignmentID") END,
        "EscalationLevel" = COALESCE(p_EscalationLevel, "EscalationLevel"),
        "TriggerType" = COALESCE(p_TriggerType, "TriggerType"),
        "Status" = COALESCE(p_Status, "Status"),
        "DedupKey" = COALESCE(p_DedupKey, "DedupKey"),
        "RecommendedAction" = CASE WHEN p_RecommendedAction_Clear = TRUE THEN NULL ELSE COALESCE(p_RecommendedAction, "RecommendedAction") END,
        "NotifierKey" = CASE WHEN p_NotifierKey_Clear = TRUE THEN NULL ELSE COALESCE(p_NotifierKey, "NotifierKey") END,
        "Notes" = CASE WHEN p_Notes_Clear = TRUE THEN NULL ELSE COALESCE(p_Notes, "Notes") END,
        "RaisedAt" = COALESCE(p_RaisedAt, "RaisedAt"),
        "AcknowledgedAt" = CASE WHEN p_AcknowledgedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_AcknowledgedAt, "AcknowledgedAt") END,
        "ResolvedAt" = CASE WHEN p_ResolvedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_ResolvedAt, "ResolvedAt") END,
        "LinkedTaskID" = CASE WHEN p_LinkedTaskID_Clear = TRUE THEN NULL ELSE COALESCE(p_LinkedTaskID, "LinkedTaskID") END,
        "AcknowledgedByPersonID" = CASE WHEN p_AcknowledgedByPersonID_Clear = TRUE THEN NULL ELSE COALESCE(p_AcknowledgedByPersonID, "AcknowledgedByPersonID") END,
        "ResolvedByPersonID" = CASE WHEN p_ResolvedByPersonID_Clear = TRUE THEN NULL ELSE COALESCE(p_ResolvedByPersonID, "ResolvedByPersonID") END,
        "ResolutionNotes" = CASE WHEN p_ResolutionNotes_Clear = TRUE THEN NULL ELSE COALESCE(p_ResolutionNotes, "ResolutionNotes") END,
        "AIRationaleJSON" = CASE WHEN p_AIRationaleJSON_Clear = TRUE THEN NULL ELSE COALESCE(p_AIRationaleJSON, "AIRationaleJSON") END,
        "__mj_UpdatedAt" = NOW()
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralEscalations" WHERE 1=0;
    ELSE
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralEscalations" WHERE "ID" = p_ID;
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spDeleteReferralEscalation'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spDeleteReferralEscalation"(
    IN p_ID UUID
)
RETURNS TABLE("_result_id" UUID) AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
DELETE FROM
        __mj_BizAppsReferrals."ReferralEscalation"
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT NULL::UUID AS "_result_id";
    ELSE
        RETURN QUERY SELECT p_ID::UUID AS "_result_id";
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spCreateReferralFeedback'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spCreateReferralFeedback"(
    IN p_ID UUID DEFAULT NULL,
    IN p_ReferralRequestID UUID DEFAULT NULL,
    IN p_ReferralAssignmentID_Clear BOOLEAN DEFAULT FALSE,
    IN p_ReferralAssignmentID UUID DEFAULT NULL,
    IN p_ProfessionalProfileID UUID DEFAULT NULL,
    IN p_SubmittedByType VARCHAR(20) DEFAULT NULL,
    IN p_Rating INTEGER DEFAULT NULL,
    IN p_OutcomeStatus VARCHAR(30) DEFAULT NULL,
    IN p_Comments_Clear BOOLEAN DEFAULT FALSE,
    IN p_Comments TEXT DEFAULT NULL,
    IN p_SubmittedAt TIMESTAMPTZ DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwReferralFeedbacks" AS
$$
BEGIN
IF p_ID IS NOT NULL THEN
        -- User provided a value, use it
        INSERT INTO __mj_BizAppsReferrals."ReferralFeedback"
            (
                "ID",
                "ReferralRequestID",
                "ReferralAssignmentID",
                "ProfessionalProfileID",
                "SubmittedByType",
                "Rating",
                "OutcomeStatus",
                "Comments",
                "SubmittedAt"
            )
        VALUES
            (
                p_ID,
                p_ReferralRequestID,
                CASE WHEN p_ReferralAssignmentID_Clear = TRUE THEN NULL ELSE COALESCE(p_ReferralAssignmentID, NULL) END,
                p_ProfessionalProfileID,
                COALESCE(p_SubmittedByType, 'Seeker'),
                p_Rating,
                COALESCE(p_OutcomeStatus, 'Engaged'),
                CASE WHEN p_Comments_Clear = TRUE THEN NULL ELSE COALESCE(p_Comments, NULL) END,
                COALESCE(p_SubmittedAt, NOW())
            );
    ELSE
        -- No value provided, let database use its default (e.g., gen_random_uuid())
        INSERT INTO __mj_BizAppsReferrals."ReferralFeedback"
            (
                "ReferralRequestID",
                "ReferralAssignmentID",
                "ProfessionalProfileID",
                "SubmittedByType",
                "Rating",
                "OutcomeStatus",
                "Comments",
                "SubmittedAt"
            )
        VALUES
            (
                p_ReferralRequestID,
                CASE WHEN p_ReferralAssignmentID_Clear = TRUE THEN NULL ELSE COALESCE(p_ReferralAssignmentID, NULL) END,
                p_ProfessionalProfileID,
                COALESCE(p_SubmittedByType, 'Seeker'),
                p_Rating,
                COALESCE(p_OutcomeStatus, 'Engaged'),
                CASE WHEN p_Comments_Clear = TRUE THEN NULL ELSE COALESCE(p_Comments, NULL) END,
                COALESCE(p_SubmittedAt, NOW())
            );
    END IF;
    -- return the new record from the base view, which might have some calculated fields
    RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralFeedbacks" WHERE "ID" = p_ID;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spUpdateReferralFeedback'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spUpdateReferralFeedback"(
    IN p_ID UUID,
    IN p_ReferralRequestID UUID DEFAULT NULL,
    IN p_ReferralAssignmentID_Clear BOOLEAN DEFAULT FALSE,
    IN p_ReferralAssignmentID UUID DEFAULT NULL,
    IN p_ProfessionalProfileID UUID DEFAULT NULL,
    IN p_SubmittedByType VARCHAR(20) DEFAULT NULL,
    IN p_Rating INTEGER DEFAULT NULL,
    IN p_OutcomeStatus VARCHAR(30) DEFAULT NULL,
    IN p_Comments_Clear BOOLEAN DEFAULT FALSE,
    IN p_Comments TEXT DEFAULT NULL,
    IN p_SubmittedAt TIMESTAMPTZ DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwReferralFeedbacks" AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
UPDATE
        __mj_BizAppsReferrals."ReferralFeedback"
    SET
        "ReferralRequestID" = COALESCE(p_ReferralRequestID, "ReferralRequestID"),
        "ReferralAssignmentID" = CASE WHEN p_ReferralAssignmentID_Clear = TRUE THEN NULL ELSE COALESCE(p_ReferralAssignmentID, "ReferralAssignmentID") END,
        "ProfessionalProfileID" = COALESCE(p_ProfessionalProfileID, "ProfessionalProfileID"),
        "SubmittedByType" = COALESCE(p_SubmittedByType, "SubmittedByType"),
        "Rating" = COALESCE(p_Rating, "Rating"),
        "OutcomeStatus" = COALESCE(p_OutcomeStatus, "OutcomeStatus"),
        "Comments" = CASE WHEN p_Comments_Clear = TRUE THEN NULL ELSE COALESCE(p_Comments, "Comments") END,
        "SubmittedAt" = COALESCE(p_SubmittedAt, "SubmittedAt"),
        "__mj_UpdatedAt" = NOW()
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralFeedbacks" WHERE 1=0;
    ELSE
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralFeedbacks" WHERE "ID" = p_ID;
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spDeleteReferralFeedback'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spDeleteReferralFeedback"(
    IN p_ID UUID
)
RETURNS TABLE("_result_id" UUID) AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
DELETE FROM
        __mj_BizAppsReferrals."ReferralFeedback"
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT NULL::UUID AS "_result_id";
    ELSE
        RETURN QUERY SELECT p_ID::UUID AS "_result_id";
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spCreateReferralOutcome'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spCreateReferralOutcome"(
    IN p_ID UUID DEFAULT NULL,
    IN p_ReferralRequestID UUID DEFAULT NULL,
    IN p_ReferralAssignmentID UUID DEFAULT NULL,
    IN p_ProfessionalProfileID UUID DEFAULT NULL,
    IN p_OutcomeStatus VARCHAR(60) DEFAULT NULL,
    IN p_EngagedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_EngagedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_ClosedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_ClosedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_EstimatedFeeAmount_Clear BOOLEAN DEFAULT FALSE,
    IN p_EstimatedFeeAmount NUMERIC(12,2) DEFAULT NULL,
    IN p_ReportedFeeAmount_Clear BOOLEAN DEFAULT FALSE,
    IN p_ReportedFeeAmount NUMERIC(12,2) DEFAULT NULL,
    IN p_CurrencyCode VARCHAR(3) DEFAULT NULL,
    IN p_ReportedByType_Clear BOOLEAN DEFAULT FALSE,
    IN p_ReportedByType VARCHAR(20) DEFAULT NULL,
    IN p_ReportedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_AttributionNotes_Clear BOOLEAN DEFAULT FALSE,
    IN p_AttributionNotes TEXT DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwReferralOutcomes" AS
$$
BEGIN
IF p_ID IS NOT NULL THEN
        -- User provided a value, use it
        INSERT INTO __mj_BizAppsReferrals."ReferralOutcome"
            (
                "ID",
                "ReferralRequestID",
                "ReferralAssignmentID",
                "ProfessionalProfileID",
                "OutcomeStatus",
                "EngagedAt",
                "ClosedAt",
                "EstimatedFeeAmount",
                "ReportedFeeAmount",
                "CurrencyCode",
                "ReportedByType",
                "ReportedAt",
                "AttributionNotes"
            )
        VALUES
            (
                p_ID,
                p_ReferralRequestID,
                p_ReferralAssignmentID,
                p_ProfessionalProfileID,
                COALESCE(p_OutcomeStatus, 'Resolved'),
                CASE WHEN p_EngagedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_EngagedAt, NULL) END,
                CASE WHEN p_ClosedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_ClosedAt, NULL) END,
                CASE WHEN p_EstimatedFeeAmount_Clear = TRUE THEN NULL ELSE COALESCE(p_EstimatedFeeAmount, NULL) END,
                CASE WHEN p_ReportedFeeAmount_Clear = TRUE THEN NULL ELSE COALESCE(p_ReportedFeeAmount, NULL) END,
                COALESCE(p_CurrencyCode, 'USD'),
                CASE WHEN p_ReportedByType_Clear = TRUE THEN NULL ELSE COALESCE(p_ReportedByType, NULL) END,
                COALESCE(p_ReportedAt, NOW()),
                CASE WHEN p_AttributionNotes_Clear = TRUE THEN NULL ELSE COALESCE(p_AttributionNotes, NULL) END
            );
    ELSE
        -- No value provided, let database use its default (e.g., gen_random_uuid())
        INSERT INTO __mj_BizAppsReferrals."ReferralOutcome"
            (
                "ReferralRequestID",
                "ReferralAssignmentID",
                "ProfessionalProfileID",
                "OutcomeStatus",
                "EngagedAt",
                "ClosedAt",
                "EstimatedFeeAmount",
                "ReportedFeeAmount",
                "CurrencyCode",
                "ReportedByType",
                "ReportedAt",
                "AttributionNotes"
            )
        VALUES
            (
                p_ReferralRequestID,
                p_ReferralAssignmentID,
                p_ProfessionalProfileID,
                COALESCE(p_OutcomeStatus, 'Resolved'),
                CASE WHEN p_EngagedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_EngagedAt, NULL) END,
                CASE WHEN p_ClosedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_ClosedAt, NULL) END,
                CASE WHEN p_EstimatedFeeAmount_Clear = TRUE THEN NULL ELSE COALESCE(p_EstimatedFeeAmount, NULL) END,
                CASE WHEN p_ReportedFeeAmount_Clear = TRUE THEN NULL ELSE COALESCE(p_ReportedFeeAmount, NULL) END,
                COALESCE(p_CurrencyCode, 'USD'),
                CASE WHEN p_ReportedByType_Clear = TRUE THEN NULL ELSE COALESCE(p_ReportedByType, NULL) END,
                COALESCE(p_ReportedAt, NOW()),
                CASE WHEN p_AttributionNotes_Clear = TRUE THEN NULL ELSE COALESCE(p_AttributionNotes, NULL) END
            );
    END IF;
    -- return the new record from the base view, which might have some calculated fields
    RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralOutcomes" WHERE "ID" = p_ID;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spUpdateReferralOutcome'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spUpdateReferralOutcome"(
    IN p_ID UUID,
    IN p_ReferralRequestID UUID DEFAULT NULL,
    IN p_ReferralAssignmentID UUID DEFAULT NULL,
    IN p_ProfessionalProfileID UUID DEFAULT NULL,
    IN p_OutcomeStatus VARCHAR(60) DEFAULT NULL,
    IN p_EngagedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_EngagedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_ClosedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_ClosedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_EstimatedFeeAmount_Clear BOOLEAN DEFAULT FALSE,
    IN p_EstimatedFeeAmount NUMERIC(12,2) DEFAULT NULL,
    IN p_ReportedFeeAmount_Clear BOOLEAN DEFAULT FALSE,
    IN p_ReportedFeeAmount NUMERIC(12,2) DEFAULT NULL,
    IN p_CurrencyCode VARCHAR(3) DEFAULT NULL,
    IN p_ReportedByType_Clear BOOLEAN DEFAULT FALSE,
    IN p_ReportedByType VARCHAR(20) DEFAULT NULL,
    IN p_ReportedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_AttributionNotes_Clear BOOLEAN DEFAULT FALSE,
    IN p_AttributionNotes TEXT DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwReferralOutcomes" AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
UPDATE
        __mj_BizAppsReferrals."ReferralOutcome"
    SET
        "ReferralRequestID" = COALESCE(p_ReferralRequestID, "ReferralRequestID"),
        "ReferralAssignmentID" = COALESCE(p_ReferralAssignmentID, "ReferralAssignmentID"),
        "ProfessionalProfileID" = COALESCE(p_ProfessionalProfileID, "ProfessionalProfileID"),
        "OutcomeStatus" = COALESCE(p_OutcomeStatus, "OutcomeStatus"),
        "EngagedAt" = CASE WHEN p_EngagedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_EngagedAt, "EngagedAt") END,
        "ClosedAt" = CASE WHEN p_ClosedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_ClosedAt, "ClosedAt") END,
        "EstimatedFeeAmount" = CASE WHEN p_EstimatedFeeAmount_Clear = TRUE THEN NULL ELSE COALESCE(p_EstimatedFeeAmount, "EstimatedFeeAmount") END,
        "ReportedFeeAmount" = CASE WHEN p_ReportedFeeAmount_Clear = TRUE THEN NULL ELSE COALESCE(p_ReportedFeeAmount, "ReportedFeeAmount") END,
        "CurrencyCode" = COALESCE(p_CurrencyCode, "CurrencyCode"),
        "ReportedByType" = CASE WHEN p_ReportedByType_Clear = TRUE THEN NULL ELSE COALESCE(p_ReportedByType, "ReportedByType") END,
        "ReportedAt" = COALESCE(p_ReportedAt, "ReportedAt"),
        "AttributionNotes" = CASE WHEN p_AttributionNotes_Clear = TRUE THEN NULL ELSE COALESCE(p_AttributionNotes, "AttributionNotes") END,
        "__mj_UpdatedAt" = NOW()
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralOutcomes" WHERE 1=0;
    ELSE
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralOutcomes" WHERE "ID" = p_ID;
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spDeleteReferralOutcome'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spDeleteReferralOutcome"(
    IN p_ID UUID
)
RETURNS TABLE("_result_id" UUID) AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
DELETE FROM
        __mj_BizAppsReferrals."ReferralOutcome"
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT NULL::UUID AS "_result_id";
    ELSE
        RETURN QUERY SELECT p_ID::UUID AS "_result_id";
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spCreateReferralRequest'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spCreateReferralRequest"(
    IN p_ID UUID DEFAULT NULL,
    IN p_RequestNumber VARCHAR(50) DEFAULT NULL,
    IN p_SeekerName VARCHAR(200) DEFAULT NULL,
    IN p_SeekerEmail VARCHAR(255) DEFAULT NULL,
    IN p_SeekerPhone_Clear BOOLEAN DEFAULT FALSE,
    IN p_SeekerPhone VARCHAR(50) DEFAULT NULL,
    IN p_SeekerCompany_Clear BOOLEAN DEFAULT FALSE,
    IN p_SeekerCompany VARCHAR(200) DEFAULT NULL,
    IN p_SeekerPersonID_Clear BOOLEAN DEFAULT FALSE,
    IN p_SeekerPersonID UUID DEFAULT NULL,
    IN p_PracticeAreaID UUID DEFAULT NULL,
    IN p_JurisdictionID UUID DEFAULT NULL,
    IN p_ReferralTierID UUID DEFAULT NULL,
    IN p_MatterTitle VARCHAR(255) DEFAULT NULL,
    IN p_MatterSummary TEXT DEFAULT NULL,
    IN p_UrgencyLevel VARCHAR(20) DEFAULT NULL,
    IN p_BudgetRange_Clear BOOLEAN DEFAULT FALSE,
    IN p_BudgetRange VARCHAR(100) DEFAULT NULL,
    IN p_PreferredLanguage_Clear BOOLEAN DEFAULT FALSE,
    IN p_PreferredLanguage VARCHAR(100) DEFAULT NULL,
    IN p_RequiresProBono BOOLEAN DEFAULT NULL,
    IN p_Status VARCHAR(30) DEFAULT NULL,
    IN p_AssignedProfessionalID_Clear BOOLEAN DEFAULT FALSE,
    IN p_AssignedProfessionalID UUID DEFAULT NULL,
    IN p_CurrentCascadeStep INTEGER DEFAULT NULL,
    IN p_SubmittedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_SubmittedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_AcceptedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_AcceptedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_CompletedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_CompletedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_SourceChannel VARCHAR(30) DEFAULT NULL,
    IN p_ReferringProfessionalID_Clear BOOLEAN DEFAULT FALSE,
    IN p_ReferringProfessionalID UUID DEFAULT NULL,
    IN p_EscalationLevel INTEGER DEFAULT NULL,
    IN p_LastEscalatedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_LastEscalatedAt TIMESTAMPTZ DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwReferralRequests" AS
$$
BEGIN
IF p_ID IS NOT NULL THEN
        -- User provided a value, use it
        INSERT INTO __mj_BizAppsReferrals."ReferralRequest"
            (
                "ID",
                "RequestNumber",
                "SeekerName",
                "SeekerEmail",
                "SeekerPhone",
                "SeekerCompany",
                "SeekerPersonID",
                "PracticeAreaID",
                "JurisdictionID",
                "ReferralTierID",
                "MatterTitle",
                "MatterSummary",
                "UrgencyLevel",
                "BudgetRange",
                "PreferredLanguage",
                "RequiresProBono",
                "Status",
                "AssignedProfessionalID",
                "CurrentCascadeStep",
                "SubmittedAt",
                "AcceptedAt",
                "CompletedAt",
                "SourceChannel",
                "ReferringProfessionalID",
                "EscalationLevel",
                "LastEscalatedAt"
            )
        VALUES
            (
                p_ID,
                p_RequestNumber,
                p_SeekerName,
                p_SeekerEmail,
                CASE WHEN p_SeekerPhone_Clear = TRUE THEN NULL ELSE COALESCE(p_SeekerPhone, NULL) END,
                CASE WHEN p_SeekerCompany_Clear = TRUE THEN NULL ELSE COALESCE(p_SeekerCompany, NULL) END,
                CASE WHEN p_SeekerPersonID_Clear = TRUE THEN NULL ELSE COALESCE(p_SeekerPersonID, NULL) END,
                p_PracticeAreaID,
                p_JurisdictionID,
                p_ReferralTierID,
                p_MatterTitle,
                p_MatterSummary,
                COALESCE(p_UrgencyLevel, 'Standard'),
                CASE WHEN p_BudgetRange_Clear = TRUE THEN NULL ELSE COALESCE(p_BudgetRange, NULL) END,
                CASE WHEN p_PreferredLanguage_Clear = TRUE THEN NULL ELSE COALESCE(p_PreferredLanguage, 'English') END,
                COALESCE(p_RequiresProBono, FALSE),
                COALESCE(p_Status, 'Draft'),
                CASE WHEN p_AssignedProfessionalID_Clear = TRUE THEN NULL ELSE COALESCE(p_AssignedProfessionalID, NULL) END,
                COALESCE(p_CurrentCascadeStep, 0),
                CASE WHEN p_SubmittedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_SubmittedAt, NULL) END,
                CASE WHEN p_AcceptedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_AcceptedAt, NULL) END,
                CASE WHEN p_CompletedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_CompletedAt, NULL) END,
                COALESCE(p_SourceChannel, 'SeekerIntake'),
                CASE WHEN p_ReferringProfessionalID_Clear = TRUE THEN NULL ELSE COALESCE(p_ReferringProfessionalID, NULL) END,
                COALESCE(p_EscalationLevel, 0),
                CASE WHEN p_LastEscalatedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_LastEscalatedAt, NULL) END
            );
    ELSE
        -- No value provided, let database use its default (e.g., gen_random_uuid())
        INSERT INTO __mj_BizAppsReferrals."ReferralRequest"
            (
                "RequestNumber",
                "SeekerName",
                "SeekerEmail",
                "SeekerPhone",
                "SeekerCompany",
                "SeekerPersonID",
                "PracticeAreaID",
                "JurisdictionID",
                "ReferralTierID",
                "MatterTitle",
                "MatterSummary",
                "UrgencyLevel",
                "BudgetRange",
                "PreferredLanguage",
                "RequiresProBono",
                "Status",
                "AssignedProfessionalID",
                "CurrentCascadeStep",
                "SubmittedAt",
                "AcceptedAt",
                "CompletedAt",
                "SourceChannel",
                "ReferringProfessionalID",
                "EscalationLevel",
                "LastEscalatedAt"
            )
        VALUES
            (
                p_RequestNumber,
                p_SeekerName,
                p_SeekerEmail,
                CASE WHEN p_SeekerPhone_Clear = TRUE THEN NULL ELSE COALESCE(p_SeekerPhone, NULL) END,
                CASE WHEN p_SeekerCompany_Clear = TRUE THEN NULL ELSE COALESCE(p_SeekerCompany, NULL) END,
                CASE WHEN p_SeekerPersonID_Clear = TRUE THEN NULL ELSE COALESCE(p_SeekerPersonID, NULL) END,
                p_PracticeAreaID,
                p_JurisdictionID,
                p_ReferralTierID,
                p_MatterTitle,
                p_MatterSummary,
                COALESCE(p_UrgencyLevel, 'Standard'),
                CASE WHEN p_BudgetRange_Clear = TRUE THEN NULL ELSE COALESCE(p_BudgetRange, NULL) END,
                CASE WHEN p_PreferredLanguage_Clear = TRUE THEN NULL ELSE COALESCE(p_PreferredLanguage, 'English') END,
                COALESCE(p_RequiresProBono, FALSE),
                COALESCE(p_Status, 'Draft'),
                CASE WHEN p_AssignedProfessionalID_Clear = TRUE THEN NULL ELSE COALESCE(p_AssignedProfessionalID, NULL) END,
                COALESCE(p_CurrentCascadeStep, 0),
                CASE WHEN p_SubmittedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_SubmittedAt, NULL) END,
                CASE WHEN p_AcceptedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_AcceptedAt, NULL) END,
                CASE WHEN p_CompletedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_CompletedAt, NULL) END,
                COALESCE(p_SourceChannel, 'SeekerIntake'),
                CASE WHEN p_ReferringProfessionalID_Clear = TRUE THEN NULL ELSE COALESCE(p_ReferringProfessionalID, NULL) END,
                COALESCE(p_EscalationLevel, 0),
                CASE WHEN p_LastEscalatedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_LastEscalatedAt, NULL) END
            );
    END IF;
    -- return the new record from the base view, which might have some calculated fields
    RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralRequests" WHERE "ID" = p_ID;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spUpdateReferralRequest'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spUpdateReferralRequest"(
    IN p_ID UUID,
    IN p_RequestNumber VARCHAR(50) DEFAULT NULL,
    IN p_SeekerName VARCHAR(200) DEFAULT NULL,
    IN p_SeekerEmail VARCHAR(255) DEFAULT NULL,
    IN p_SeekerPhone_Clear BOOLEAN DEFAULT FALSE,
    IN p_SeekerPhone VARCHAR(50) DEFAULT NULL,
    IN p_SeekerCompany_Clear BOOLEAN DEFAULT FALSE,
    IN p_SeekerCompany VARCHAR(200) DEFAULT NULL,
    IN p_SeekerPersonID_Clear BOOLEAN DEFAULT FALSE,
    IN p_SeekerPersonID UUID DEFAULT NULL,
    IN p_PracticeAreaID UUID DEFAULT NULL,
    IN p_JurisdictionID UUID DEFAULT NULL,
    IN p_ReferralTierID UUID DEFAULT NULL,
    IN p_MatterTitle VARCHAR(255) DEFAULT NULL,
    IN p_MatterSummary TEXT DEFAULT NULL,
    IN p_UrgencyLevel VARCHAR(20) DEFAULT NULL,
    IN p_BudgetRange_Clear BOOLEAN DEFAULT FALSE,
    IN p_BudgetRange VARCHAR(100) DEFAULT NULL,
    IN p_PreferredLanguage_Clear BOOLEAN DEFAULT FALSE,
    IN p_PreferredLanguage VARCHAR(100) DEFAULT NULL,
    IN p_RequiresProBono BOOLEAN DEFAULT NULL,
    IN p_Status VARCHAR(30) DEFAULT NULL,
    IN p_AssignedProfessionalID_Clear BOOLEAN DEFAULT FALSE,
    IN p_AssignedProfessionalID UUID DEFAULT NULL,
    IN p_CurrentCascadeStep INTEGER DEFAULT NULL,
    IN p_SubmittedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_SubmittedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_AcceptedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_AcceptedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_CompletedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_CompletedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_SourceChannel VARCHAR(30) DEFAULT NULL,
    IN p_ReferringProfessionalID_Clear BOOLEAN DEFAULT FALSE,
    IN p_ReferringProfessionalID UUID DEFAULT NULL,
    IN p_EscalationLevel INTEGER DEFAULT NULL,
    IN p_LastEscalatedAt_Clear BOOLEAN DEFAULT FALSE,
    IN p_LastEscalatedAt TIMESTAMPTZ DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwReferralRequests" AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
UPDATE
        __mj_BizAppsReferrals."ReferralRequest"
    SET
        "RequestNumber" = COALESCE(p_RequestNumber, "RequestNumber"),
        "SeekerName" = COALESCE(p_SeekerName, "SeekerName"),
        "SeekerEmail" = COALESCE(p_SeekerEmail, "SeekerEmail"),
        "SeekerPhone" = CASE WHEN p_SeekerPhone_Clear = TRUE THEN NULL ELSE COALESCE(p_SeekerPhone, "SeekerPhone") END,
        "SeekerCompany" = CASE WHEN p_SeekerCompany_Clear = TRUE THEN NULL ELSE COALESCE(p_SeekerCompany, "SeekerCompany") END,
        "SeekerPersonID" = CASE WHEN p_SeekerPersonID_Clear = TRUE THEN NULL ELSE COALESCE(p_SeekerPersonID, "SeekerPersonID") END,
        "PracticeAreaID" = COALESCE(p_PracticeAreaID, "PracticeAreaID"),
        "JurisdictionID" = COALESCE(p_JurisdictionID, "JurisdictionID"),
        "ReferralTierID" = COALESCE(p_ReferralTierID, "ReferralTierID"),
        "MatterTitle" = COALESCE(p_MatterTitle, "MatterTitle"),
        "MatterSummary" = COALESCE(p_MatterSummary, "MatterSummary"),
        "UrgencyLevel" = COALESCE(p_UrgencyLevel, "UrgencyLevel"),
        "BudgetRange" = CASE WHEN p_BudgetRange_Clear = TRUE THEN NULL ELSE COALESCE(p_BudgetRange, "BudgetRange") END,
        "PreferredLanguage" = CASE WHEN p_PreferredLanguage_Clear = TRUE THEN NULL ELSE COALESCE(p_PreferredLanguage, "PreferredLanguage") END,
        "RequiresProBono" = COALESCE(p_RequiresProBono, "RequiresProBono"),
        "Status" = COALESCE(p_Status, "Status"),
        "AssignedProfessionalID" = CASE WHEN p_AssignedProfessionalID_Clear = TRUE THEN NULL ELSE COALESCE(p_AssignedProfessionalID, "AssignedProfessionalID") END,
        "CurrentCascadeStep" = COALESCE(p_CurrentCascadeStep, "CurrentCascadeStep"),
        "SubmittedAt" = CASE WHEN p_SubmittedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_SubmittedAt, "SubmittedAt") END,
        "AcceptedAt" = CASE WHEN p_AcceptedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_AcceptedAt, "AcceptedAt") END,
        "CompletedAt" = CASE WHEN p_CompletedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_CompletedAt, "CompletedAt") END,
        "SourceChannel" = COALESCE(p_SourceChannel, "SourceChannel"),
        "ReferringProfessionalID" = CASE WHEN p_ReferringProfessionalID_Clear = TRUE THEN NULL ELSE COALESCE(p_ReferringProfessionalID, "ReferringProfessionalID") END,
        "EscalationLevel" = COALESCE(p_EscalationLevel, "EscalationLevel"),
        "LastEscalatedAt" = CASE WHEN p_LastEscalatedAt_Clear = TRUE THEN NULL ELSE COALESCE(p_LastEscalatedAt, "LastEscalatedAt") END,
        "__mj_UpdatedAt" = NOW()
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralRequests" WHERE 1=0;
    ELSE
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralRequests" WHERE "ID" = p_ID;
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spDeleteReferralRequest'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spDeleteReferralRequest"(
    IN p_ID UUID
)
RETURNS TABLE("_result_id" UUID) AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
DELETE FROM
        __mj_BizAppsReferrals."ReferralRequest"
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT NULL::UUID AS "_result_id";
    ELSE
        RETURN QUERY SELECT p_ID::UUID AS "_result_id";
    END IF;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spCreateReferralTier'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spCreateReferralTier"(
    IN p_ID UUID DEFAULT NULL,
    IN p_Name VARCHAR(100) DEFAULT NULL,
    IN p_Code VARCHAR(50) DEFAULT NULL,
    IN p_SLAResponseHours INTEGER DEFAULT NULL,
    IN p_MaxCascadeAttempts INTEGER DEFAULT NULL,
    IN p_PriorityWeight NUMERIC(5,2) DEFAULT NULL,
    IN p_RequireConflictCheck BOOLEAN DEFAULT NULL,
    IN p_Description_Clear BOOLEAN DEFAULT FALSE,
    IN p_Description TEXT DEFAULT NULL,
    IN p_IsActive BOOLEAN DEFAULT NULL,
    IN p_EscalationWarningPercent INTEGER DEFAULT NULL,
    IN p_MaxEscalationLevel INTEGER DEFAULT NULL,
    IN p_UrgentSLAMultiplier NUMERIC(4,2) DEFAULT NULL,
    IN p_EscalationActionType_Clear BOOLEAN DEFAULT FALSE,
    IN p_EscalationActionType VARCHAR(30) DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwReferralTiers" AS
$$
BEGIN
IF p_ID IS NOT NULL THEN
        -- User provided a value, use it
        INSERT INTO __mj_BizAppsReferrals."ReferralTier"
            (
                "ID",
                "Name",
                "Code",
                "SLAResponseHours",
                "MaxCascadeAttempts",
                "PriorityWeight",
                "RequireConflictCheck",
                "Description",
                "IsActive",
                "EscalationWarningPercent",
                "MaxEscalationLevel",
                "UrgentSLAMultiplier",
                "EscalationActionType"
            )
        VALUES
            (
                p_ID,
                p_Name,
                p_Code,
                COALESCE(p_SLAResponseHours, 24),
                COALESCE(p_MaxCascadeAttempts, 3),
                COALESCE(p_PriorityWeight, 1.00),
                COALESCE(p_RequireConflictCheck, TRUE),
                CASE WHEN p_Description_Clear = TRUE THEN NULL ELSE COALESCE(p_Description, NULL) END,
                COALESCE(p_IsActive, TRUE),
                COALESCE(p_EscalationWarningPercent, 75),
                COALESCE(p_MaxEscalationLevel, 2),
                COALESCE(p_UrgentSLAMultiplier, 0.50),
                CASE WHEN p_EscalationActionType_Clear = TRUE THEN NULL ELSE COALESCE(p_EscalationActionType, NULL) END
            );
    ELSE
        -- No value provided, let database use its default (e.g., gen_random_uuid())
        INSERT INTO __mj_BizAppsReferrals."ReferralTier"
            (
                "Name",
                "Code",
                "SLAResponseHours",
                "MaxCascadeAttempts",
                "PriorityWeight",
                "RequireConflictCheck",
                "Description",
                "IsActive",
                "EscalationWarningPercent",
                "MaxEscalationLevel",
                "UrgentSLAMultiplier",
                "EscalationActionType"
            )
        VALUES
            (
                p_Name,
                p_Code,
                COALESCE(p_SLAResponseHours, 24),
                COALESCE(p_MaxCascadeAttempts, 3),
                COALESCE(p_PriorityWeight, 1.00),
                COALESCE(p_RequireConflictCheck, TRUE),
                CASE WHEN p_Description_Clear = TRUE THEN NULL ELSE COALESCE(p_Description, NULL) END,
                COALESCE(p_IsActive, TRUE),
                COALESCE(p_EscalationWarningPercent, 75),
                COALESCE(p_MaxEscalationLevel, 2),
                COALESCE(p_UrgentSLAMultiplier, 0.50),
                CASE WHEN p_EscalationActionType_Clear = TRUE THEN NULL ELSE COALESCE(p_EscalationActionType, NULL) END
            );
    END IF;
    -- return the new record from the base view, which might have some calculated fields
    RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralTiers" WHERE "ID" = p_ID;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE r record;
BEGIN
  FOR r IN SELECT oid::regprocedure AS sig FROM pg_proc
           WHERE proname = 'spUpdateReferralTier'
             AND pronamespace = '__mj_BizAppsReferrals'::regnamespace
  LOOP EXECUTE 'DROP FUNCTION IF EXISTS ' || r.sig || ' CASCADE';
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spUpdateReferralTier"(
    IN p_ID UUID,
    IN p_Name VARCHAR(100) DEFAULT NULL,
    IN p_Code VARCHAR(50) DEFAULT NULL,
    IN p_SLAResponseHours INTEGER DEFAULT NULL,
    IN p_MaxCascadeAttempts INTEGER DEFAULT NULL,
    IN p_PriorityWeight NUMERIC(5,2) DEFAULT NULL,
    IN p_RequireConflictCheck BOOLEAN DEFAULT NULL,
    IN p_Description_Clear BOOLEAN DEFAULT FALSE,
    IN p_Description TEXT DEFAULT NULL,
    IN p_IsActive BOOLEAN DEFAULT NULL,
    IN p_EscalationWarningPercent INTEGER DEFAULT NULL,
    IN p_MaxEscalationLevel INTEGER DEFAULT NULL,
    IN p_UrgentSLAMultiplier NUMERIC(4,2) DEFAULT NULL,
    IN p_EscalationActionType_Clear BOOLEAN DEFAULT FALSE,
    IN p_EscalationActionType VARCHAR(30) DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwReferralTiers" AS
$$
DECLARE
    _v_row_count INTEGER;
BEGIN
UPDATE
        __mj_BizAppsReferrals."ReferralTier"
    SET
        "Name" = COALESCE(p_Name, "Name"),
        "Code" = COALESCE(p_Code, "Code"),
        "SLAResponseHours" = COALESCE(p_SLAResponseHours, "SLAResponseHours"),
        "MaxCascadeAttempts" = COALESCE(p_MaxCascadeAttempts, "MaxCascadeAttempts"),
        "PriorityWeight" = COALESCE(p_PriorityWeight, "PriorityWeight"),
        "RequireConflictCheck" = COALESCE(p_RequireConflictCheck, "RequireConflictCheck"),
        "Description" = CASE WHEN p_Description_Clear = TRUE THEN NULL ELSE COALESCE(p_Description, "Description") END,
        "IsActive" = COALESCE(p_IsActive, "IsActive"),
        "EscalationWarningPercent" = COALESCE(p_EscalationWarningPercent, "EscalationWarningPercent"),
        "MaxEscalationLevel" = COALESCE(p_MaxEscalationLevel, "MaxEscalationLevel"),
        "UrgentSLAMultiplier" = COALESCE(p_UrgentSLAMultiplier, "UrgentSLAMultiplier"),
        "EscalationActionType" = CASE WHEN p_EscalationActionType_Clear = TRUE THEN NULL ELSE COALESCE(p_EscalationActionType, "EscalationActionType") END,
        "__mj_UpdatedAt" = NOW()
    WHERE
        "ID" = p_ID;

    GET DIAGNOSTICS _v_row_count = ROW_COUNT;

    IF _v_row_count = 0 THEN
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralTiers" WHERE 1=0;
    ELSE
        RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralTiers" WHERE "ID" = p_ID;
    END IF;
END;
$$ LANGUAGE plpgsql;


-- ===================== Triggers =====================

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."trgUpdateConflictCheckParty_func"()
RETURNS TRIGGER AS $$
BEGIN
    NEW."__mj_UpdatedAt" = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS "trgUpdateConflictCheckParty" ON __mj_BizAppsReferrals."ConflictCheckParty";
CREATE TRIGGER "trgUpdateConflictCheckParty"
    BEFORE UPDATE ON __mj_BizAppsReferrals."ConflictCheckParty"
    FOR EACH ROW
    EXECUTE FUNCTION __mj_BizAppsReferrals."trgUpdateConflictCheckParty_func"();

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."trgUpdateProfessionalAvailabilityWindow_func"()
RETURNS TRIGGER AS $$
BEGIN
    NEW."__mj_UpdatedAt" = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS "trgUpdateProfessionalAvailabilityWindow" ON __mj_BizAppsReferrals."ProfessionalAvailabilityWindow";
CREATE TRIGGER "trgUpdateProfessionalAvailabilityWindow"
    BEFORE UPDATE ON __mj_BizAppsReferrals."ProfessionalAvailabilityWindow"
    FOR EACH ROW
    EXECUTE FUNCTION __mj_BizAppsReferrals."trgUpdateProfessionalAvailabilityWindow_func"();

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."trgUpdateProfessionalCredential_func"()
RETURNS TRIGGER AS $$
BEGIN
    NEW."__mj_UpdatedAt" = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS "trgUpdateProfessionalCredential" ON __mj_BizAppsReferrals."ProfessionalCredential";
CREATE TRIGGER "trgUpdateProfessionalCredential"
    BEFORE UPDATE ON __mj_BizAppsReferrals."ProfessionalCredential"
    FOR EACH ROW
    EXECUTE FUNCTION __mj_BizAppsReferrals."trgUpdateProfessionalCredential_func"();

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."trgUpdateProfessionalJurisdiction_func"()
RETURNS TRIGGER AS $$
BEGIN
    NEW."__mj_UpdatedAt" = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS "trgUpdateProfessionalJurisdiction" ON __mj_BizAppsReferrals."ProfessionalJurisdiction";
CREATE TRIGGER "trgUpdateProfessionalJurisdiction"
    BEFORE UPDATE ON __mj_BizAppsReferrals."ProfessionalJurisdiction"
    FOR EACH ROW
    EXECUTE FUNCTION __mj_BizAppsReferrals."trgUpdateProfessionalJurisdiction_func"();

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."trgUpdateProfessionalPracticeArea_func"()
RETURNS TRIGGER AS $$
BEGIN
    NEW."__mj_UpdatedAt" = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS "trgUpdateProfessionalPracticeArea" ON __mj_BizAppsReferrals."ProfessionalPracticeArea";
CREATE TRIGGER "trgUpdateProfessionalPracticeArea"
    BEFORE UPDATE ON __mj_BizAppsReferrals."ProfessionalPracticeArea"
    FOR EACH ROW
    EXECUTE FUNCTION __mj_BizAppsReferrals."trgUpdateProfessionalPracticeArea_func"();

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."trgUpdateProfessionalProfile_func"()
RETURNS TRIGGER AS $$
BEGIN
    NEW."__mj_UpdatedAt" = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS "trgUpdateProfessionalProfile" ON __mj_BizAppsReferrals."ProfessionalProfile";
CREATE TRIGGER "trgUpdateProfessionalProfile"
    BEFORE UPDATE ON __mj_BizAppsReferrals."ProfessionalProfile"
    FOR EACH ROW
    EXECUTE FUNCTION __mj_BizAppsReferrals."trgUpdateProfessionalProfile_func"();

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."trgUpdateReciprocitySnapshot_func"()
RETURNS TRIGGER AS $$
BEGIN
    NEW."__mj_UpdatedAt" = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS "trgUpdateReciprocitySnapshot" ON __mj_BizAppsReferrals."ReciprocitySnapshot";
CREATE TRIGGER "trgUpdateReciprocitySnapshot"
    BEFORE UPDATE ON __mj_BizAppsReferrals."ReciprocitySnapshot"
    FOR EACH ROW
    EXECUTE FUNCTION __mj_BizAppsReferrals."trgUpdateReciprocitySnapshot_func"();

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."trgUpdateReferralAssignment_func"()
RETURNS TRIGGER AS $$
BEGIN
    NEW."__mj_UpdatedAt" = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS "trgUpdateReferralAssignment" ON __mj_BizAppsReferrals."ReferralAssignment";
CREATE TRIGGER "trgUpdateReferralAssignment"
    BEFORE UPDATE ON __mj_BizAppsReferrals."ReferralAssignment"
    FOR EACH ROW
    EXECUTE FUNCTION __mj_BizAppsReferrals."trgUpdateReferralAssignment_func"();

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."trgUpdateReferralEscalation_func"()
RETURNS TRIGGER AS $$
BEGIN
    NEW."__mj_UpdatedAt" = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS "trgUpdateReferralEscalation" ON __mj_BizAppsReferrals."ReferralEscalation";
CREATE TRIGGER "trgUpdateReferralEscalation"
    BEFORE UPDATE ON __mj_BizAppsReferrals."ReferralEscalation"
    FOR EACH ROW
    EXECUTE FUNCTION __mj_BizAppsReferrals."trgUpdateReferralEscalation_func"();

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."trgUpdateReferralFeedback_func"()
RETURNS TRIGGER AS $$
BEGIN
    NEW."__mj_UpdatedAt" = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS "trgUpdateReferralFeedback" ON __mj_BizAppsReferrals."ReferralFeedback";
CREATE TRIGGER "trgUpdateReferralFeedback"
    BEFORE UPDATE ON __mj_BizAppsReferrals."ReferralFeedback"
    FOR EACH ROW
    EXECUTE FUNCTION __mj_BizAppsReferrals."trgUpdateReferralFeedback_func"();

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."trgUpdateReferralOutcome_func"()
RETURNS TRIGGER AS $$
BEGIN
    NEW."__mj_UpdatedAt" = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS "trgUpdateReferralOutcome" ON __mj_BizAppsReferrals."ReferralOutcome";
CREATE TRIGGER "trgUpdateReferralOutcome"
    BEFORE UPDATE ON __mj_BizAppsReferrals."ReferralOutcome"
    FOR EACH ROW
    EXECUTE FUNCTION __mj_BizAppsReferrals."trgUpdateReferralOutcome_func"();

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."trgUpdateReferralRequest_func"()
RETURNS TRIGGER AS $$
BEGIN
    NEW."__mj_UpdatedAt" = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS "trgUpdateReferralRequest" ON __mj_BizAppsReferrals."ReferralRequest";
CREATE TRIGGER "trgUpdateReferralRequest"
    BEFORE UPDATE ON __mj_BizAppsReferrals."ReferralRequest"
    FOR EACH ROW
    EXECUTE FUNCTION __mj_BizAppsReferrals."trgUpdateReferralRequest_func"();

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."trgUpdateReferralTier_func"()
RETURNS TRIGGER AS $$
BEGIN
    NEW."__mj_UpdatedAt" = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS "trgUpdateReferralTier" ON __mj_BizAppsReferrals."ReferralTier";
CREATE TRIGGER "trgUpdateReferralTier"
    BEFORE UPDATE ON __mj_BizAppsReferrals."ReferralTier"
    FOR EACH ROW
    EXECUTE FUNCTION __mj_BizAppsReferrals."trgUpdateReferralTier_func"();


-- ===================== Data (INSERT/UPDATE/DELETE) =====================

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '0e2d7f46-05ef-47c1-adc4-edb551db1674' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'DedupKey')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '0e2d7f46-05ef-47c1-adc4-edb551db1674',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'DedupKey',
        'Dedup Key',
        NULL,
        'nvarchar',
        400,
        0,
        0,
        FALSE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        TRUE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'f2c694c6-3815-440e-ae01-c82405f99574' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'NotifierKey')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        'f2c694c6-3815-440e-ae01-c82405f99574',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'NotifierKey',
        'Notifier Key',
        NULL,
        'nvarchar',
        100,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '4dd3ba6a-6f7e-4a33-9db8-2ff257ffbe34' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'RaisedAt')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '4dd3ba6a-6f7e-4a33-9db8-2ff257ffbe34',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'RaisedAt',
        'Raised At',
        NULL,
        'TIMESTAMPTZ',
        10,
        34,
        7,
        FALSE,
        'NOW()',
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '1f2428a3-a139-4251-857a-4905ca386c35' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'LinkedTaskID')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '1f2428a3-a139-4251-857a-4905ca386c35',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'LinkedTaskID',
        'Linked Task ID',
        NULL,
        'UUID',
        16,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '68f7655e-61c3-4700-b96d-06424bb8dbe5' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'AcknowledgedByPersonID')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '68f7655e-61c3-4700-b96d-06424bb8dbe5',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'AcknowledgedByPersonID',
        'Acknowledged By Person ID',
        NULL,
        'UUID',
        16,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        '7A94ADA9-7880-4FAE-97D8-DB0E934C3F5F',
        'ID',
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '1d24cb55-7963-4834-ab97-378302a03352' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'ResolvedByPersonID')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '1d24cb55-7963-4834-ab97-378302a03352',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'ResolvedByPersonID',
        'Resolved By Person ID',
        NULL,
        'UUID',
        16,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        '7A94ADA9-7880-4FAE-97D8-DB0E934C3F5F',
        'ID',
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'd9b00452-1cd9-4c96-9546-e9a2bf2f237b' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'ResolutionNotes')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        'd9b00452-1cd9-4c96-9546-e9a2bf2f237b',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'ResolutionNotes',
        'Resolution Notes',
        NULL,
        'nvarchar',
        -1,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '6647c952-5755-4c59-a8e2-28d7f22e75fe' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'AIRationaleJSON')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '6647c952-5755-4c59-a8e2-28d7f22e75fe',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'AIRationaleJSON',
        'AI Rationale JSON',
        NULL,
        'nvarchar',
        -1,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'f62126c7-810b-4fe4-99d3-bf749abf8469' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000002' AND "Name" = 'EngagedAt')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        'f62126c7-810b-4fe4-99d3-bf749abf8469',
        'A3000001-1111-4111-8111-000000000002', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Outcomes"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000002'),
        'EngagedAt',
        'Engaged At',
        NULL,
        'TIMESTAMPTZ',
        10,
        34,
        7,
        TRUE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '6aab6fdf-02b6-466c-b3cc-c8dae1db566b' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000002' AND "Name" = 'ClosedAt')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '6aab6fdf-02b6-466c-b3cc-c8dae1db566b',
        'A3000001-1111-4111-8111-000000000002', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Outcomes"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000002'),
        'ClosedAt',
        'Closed At',
        NULL,
        'TIMESTAMPTZ',
        10,
        34,
        7,
        TRUE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'e236bcff-d460-4146-9e7f-a2d9b3acfb34' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000002' AND "Name" = 'EstimatedFeeAmount')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        'e236bcff-d460-4146-9e7f-a2d9b3acfb34',
        'A3000001-1111-4111-8111-000000000002', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Outcomes"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000002'),
        'EstimatedFeeAmount',
        'Estimated Fee Amount',
        NULL,
        'decimal',
        9,
        12,
        2,
        TRUE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '97f0d111-3763-4288-a7b3-442eb7e274a0' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000002' AND "Name" = 'ReportedFeeAmount')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '97f0d111-3763-4288-a7b3-442eb7e274a0',
        'A3000001-1111-4111-8111-000000000002', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Outcomes"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000002'),
        'ReportedFeeAmount',
        'Reported Fee Amount',
        NULL,
        'decimal',
        9,
        12,
        2,
        TRUE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '3cd52ffc-9233-433f-878d-455640af4db2' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000002' AND "Name" = 'CurrencyCode')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '3cd52ffc-9233-433f-878d-455640af4db2',
        'A3000001-1111-4111-8111-000000000002', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Outcomes"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000002'),
        'CurrencyCode',
        'Currency Code',
        NULL,
        'nvarchar',
        6,
        0,
        0,
        FALSE,
        'USD',
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'ede069d5-653e-4b8a-a16c-f6d3b608dbad' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000002' AND "Name" = 'ReportedByType')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        'ede069d5-653e-4b8a-a16c-f6d3b608dbad',
        'A3000001-1111-4111-8111-000000000002', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Outcomes"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000002'),
        'ReportedByType',
        'Reported By Type',
        NULL,
        'nvarchar',
        40,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '2328b3db-b7bc-4877-8184-dff939621281' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000002' AND "Name" = 'ReportedAt')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '2328b3db-b7bc-4877-8184-dff939621281',
        'A3000001-1111-4111-8111-000000000002', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Outcomes"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000002'),
        'ReportedAt',
        'Reported At',
        NULL,
        'TIMESTAMPTZ',
        10,
        34,
        7,
        FALSE,
        'NOW()',
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '6e77869f-6a3e-4dca-82ca-6fd41d44a880' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000002' AND "Name" = 'AttributionNotes')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '6e77869f-6a3e-4dca-82ca-6fd41d44a880',
        'A3000001-1111-4111-8111-000000000002', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Outcomes"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000002'),
        'AttributionNotes',
        'Attribution Notes',
        NULL,
        'nvarchar',
        -1,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '7142b3c1-60ba-450c-88fe-71ed7036d84b' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000003' AND "Name" = 'StartsAt')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '7142b3c1-60ba-450c-88fe-71ed7036d84b',
        'A3000001-1111-4111-8111-000000000003', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Availability" "Windows"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000003'),
        'StartsAt',
        'Starts At',
        NULL,
        'TIMESTAMPTZ',
        10,
        34,
        7,
        FALSE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '576ae5d2-18ee-44c4-ba56-c1ad9d33dd52' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000003' AND "Name" = 'EndsAt')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '576ae5d2-18ee-44c4-ba56-c1ad9d33dd52',
        'A3000001-1111-4111-8111-000000000003', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Availability" "Windows"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000003'),
        'EndsAt',
        'Ends At',
        NULL,
        'TIMESTAMPTZ',
        10,
        34,
        7,
        FALSE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'c3d2ecac-3135-4ef5-b2d7-c042c4f9f4dd' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000003' AND "Name" = 'CapacityOverride')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        'c3d2ecac-3135-4ef5-b2d7-c042c4f9f4dd',
        'A3000001-1111-4111-8111-000000000003', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Availability" "Windows"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000003'),
        'CapacityOverride',
        'Capacity Override',
        NULL,
        'int',
        4,
        10,
        0,
        TRUE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'e4f37ea5-e5bb-4c37-9796-7ddf21800688' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000003' AND "Name" = 'Reason')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        'e4f37ea5-e5bb-4c37-9796-7ddf21800688',
        'A3000001-1111-4111-8111-000000000003', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Availability" "Windows"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000003'),
        'Reason',
        'Reason',
        NULL,
        'nvarchar',
        1000,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'a68a77df-4e71-4dff-8e04-0d67f62ee891' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000003' AND "Name" = 'IsActive')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        'a68a77df-4e71-4dff-8e04-0d67f62ee891',
        'A3000001-1111-4111-8111-000000000003', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Availability" "Windows"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000003'),
        'IsActive',
        'Is Active',
        NULL,
        'BOOLEAN',
        1,
        1,
        0,
        FALSE,
        '(1)',
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '63e2c3cc-20a7-4bc0-9c24-7935111c716d' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = 'ComputedAt')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '63e2c3cc-20a7-4bc0-9c24-7935111c716d',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        'ComputedAt',
        'Computed At',
        NULL,
        'TIMESTAMPTZ',
        10,
        34,
        7,
        FALSE,
        'NOW()',
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '5321c712-34e6-4764-bf6a-d74b38c2bfa9' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = 'PeriodStart')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '5321c712-34e6-4764-bf6a-d74b38c2bfa9',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        'PeriodStart',
        'Period Start',
        NULL,
        'date',
        3,
        10,
        0,
        FALSE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '31b4d92e-dc38-461a-a4a0-eed8147a83fa' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = 'PeriodEnd')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '31b4d92e-dc38-461a-a4a0-eed8147a83fa',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        'PeriodEnd',
        'Period End',
        NULL,
        'date',
        3,
        10,
        0,
        FALSE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'd7214958-930e-41c6-8b07-14f9b7d7c8b9' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = 'ReferralsSent')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        'd7214958-930e-41c6-8b07-14f9b7d7c8b9',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        'ReferralsSent',
        'Referrals Sent',
        NULL,
        'int',
        4,
        10,
        0,
        FALSE,
        '(0)',
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '808c8af4-92a7-4c71-bf50-f8d1192cd7c1' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = 'ReferralsReceived')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '808c8af4-92a7-4c71-bf50-f8d1192cd7c1',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        'ReferralsReceived',
        'Referrals Received',
        NULL,
        'int',
        4,
        10,
        0,
        FALSE,
        '(0)',
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '6787028f-d2a3-4e31-882d-c018ef6f3d75' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = 'ReferralsAccepted')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '6787028f-d2a3-4e31-882d-c018ef6f3d75',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        'ReferralsAccepted',
        'Referrals Accepted',
        NULL,
        'int',
        4,
        10,
        0,
        FALSE,
        '(0)',
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '836757c9-b666-49ad-878c-204a00eab2e4' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = 'ReferralsResolved')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '836757c9-b666-49ad-878c-204a00eab2e4',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        'ReferralsResolved',
        'Referrals Resolved',
        NULL,
        'int',
        4,
        10,
        0,
        FALSE,
        '(0)',
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'e303dacb-5d78-4b5d-9afc-cb6336763ff8' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = 'SLABreachCount')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        'e303dacb-5d78-4b5d-9afc-cb6336763ff8',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        'SLABreachCount',
        'SLA Breach Count',
        NULL,
        'int',
        4,
        10,
        0,
        FALSE,
        '(0)',
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '5be11904-3956-4594-893a-1c5110cafb99' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = 'AcceptanceRate')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '5be11904-3956-4594-893a-1c5110cafb99',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        'AcceptanceRate',
        'Acceptance Rate',
        NULL,
        'decimal',
        5,
        5,
        4,
        FALSE,
        '(0)',
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '90493586-bbed-4a89-b87e-b0763f76efa6' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = 'MedianResponseHours')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '90493586-bbed-4a89-b87e-b0763f76efa6',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        'MedianResponseHours',
        'Median Response Hours',
        NULL,
        'decimal',
        5,
        8,
        2,
        TRUE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'ce53c469-0199-4e95-9589-cccca9925c17' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = 'AttributedFeeTotal')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        'ce53c469-0199-4e95-9589-cccca9925c17',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        'AttributedFeeTotal',
        'Attributed Fee Total',
        NULL,
        'decimal',
        9,
        14,
        2,
        FALSE,
        '(0)',
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '999affe4-fc47-4075-b1c3-203115e30e51' OR ("EntityID" = 'D1000001-0000-0000-0000-000000000011' AND "Name" = 'ProfessionalProfile')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '999affe4-fc47-4075-b1c3-203115e30e51',
        'D1000001-0000-0000-0000-000000000011', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Credentials"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'D1000001-0000-0000-0000-000000000011'),
        'ProfessionalProfile',
        'Professional Profile',
        NULL,
        'nvarchar',
        400,
        0,
        0,
        FALSE,
        NULL,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '3b2462cd-6e82-4899-8db5-ba8ed9a4050c' OR ("EntityID" = 'D1000001-0000-0000-0000-000000000011' AND "Name" = 'Jurisdiction')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '3b2462cd-6e82-4899-8db5-ba8ed9a4050c',
        'D1000001-0000-0000-0000-000000000011', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Credentials"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'D1000001-0000-0000-0000-000000000011'),
        'Jurisdiction',
        'Jurisdiction',
        NULL,
        'nvarchar',
        300,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '9eb82e14-2c27-44b4-b7ad-b9b848f34b53' OR ("EntityID" = 'D1000001-0000-0000-0000-000000000011' AND "Name" = 'VerifiedByPerson')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '9eb82e14-2c27-44b4-b7ad-b9b848f34b53',
        'D1000001-0000-0000-0000-000000000011', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Credentials"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'D1000001-0000-0000-0000-000000000011'),
        'VerifiedByPerson',
        'Verified By Person',
        NULL,
        'nvarchar',
        500,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'f341fb3c-385a-4463-a1e6-e129b13e95c1' OR ("EntityID" = '7492A921-FFCF-4A3E-B59A-56C88D16DDE1' AND "Name" = 'ReadinessComputedAt')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        'f341fb3c-385a-4463-a1e6-e129b13e95c1',
        '7492A921-FFCF-4A3E-B59A-56C88D16DDE1', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Profiles"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = '7492A921-FFCF-4A3E-B59A-56C88D16DDE1'),
        'ReadinessComputedAt',
        'Readiness Computed At',
        NULL,
        'TIMESTAMPTZ',
        10,
        34,
        7,
        TRUE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityUniqueKey" WHERE "ID" = '37de98da-7d04-4987-895e-8a744bd8ffdf' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'UQ_ReferralEscalation_DedupKey')
    ) THEN
        INSERT INTO ${mjSchema}."EntityUniqueKey" ("ID", "EntityID", "Name", "FieldNames", "FilterDefinition") VALUES ('37de98da-7d04-4987-895e-8a744bd8ffdf', 'A3000001-1111-4111-8111-000000000001', 'UQ_ReferralEscalation_DedupKey', 'DedupKey', NULL);
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityUniqueKey" WHERE "ID" = 'd4ffddf8-9c95-4f44-a590-02472ef88dc0' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000002' AND "Name" = 'UQ_ReferralOutcome_ReferralRequest')
    ) THEN
        INSERT INTO ${mjSchema}."EntityUniqueKey" ("ID", "EntityID", "Name", "FieldNames", "FilterDefinition") VALUES ('d4ffddf8-9c95-4f44-a590-02472ef88dc0', 'A3000001-1111-4111-8111-000000000002', 'UQ_ReferralOutcome_ReferralRequest', 'ReferralRequestID', NULL);
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityUniqueKey" WHERE "ID" = '0d381347-b345-4656-9035-30209bd14a3c' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = 'UQ_ReciprocitySnapshot_Period')
    ) THEN
        INSERT INTO ${mjSchema}."EntityUniqueKey" ("ID", "EntityID", "Name", "FieldNames", "FilterDefinition") VALUES ('0d381347-b345-4656-9035-30209bd14a3c', 'A3000001-1111-4111-8111-000000000004', 'UQ_ReciprocitySnapshot_Period', 'ProfessionalProfileID,PeriodStart,PeriodEnd', NULL);
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '7d6eb952-e6cc-46d1-aa9f-e41ed4286b8d' OR ("EntityFieldID" = '5145C38F-47B5-4B27-83A4-B36D86FA4BA9' AND "Value" = 'AIRecommended')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('7d6eb952-e6cc-46d1-aa9f-e41ed4286b8d', '5145C38F-47B5-4B27-83A4-B36D86FA4BA9', 1, 'AIRecommended', 'AIRecommended', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '56409065-049a-48b8-9985-20e54949b2f4' OR ("EntityFieldID" = '5145C38F-47B5-4B27-83A4-B36D86FA4BA9' AND "Value" = 'CascadeExhausted')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('56409065-049a-48b8-9985-20e54949b2f4', '5145C38F-47B5-4B27-83A4-B36D86FA4BA9', 2, 'CascadeExhausted', 'CascadeExhausted', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '313e177f-525e-4005-9036-3238739a7418' OR ("EntityFieldID" = '5145C38F-47B5-4B27-83A4-B36D86FA4BA9' AND "Value" = 'Manual')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('313e177f-525e-4005-9036-3238739a7418', '5145C38F-47B5-4B27-83A4-B36D86FA4BA9', 3, 'Manual', 'Manual', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = 'e03353a0-b0e5-4ac7-b070-4aef2fe0439a' OR ("EntityFieldID" = '5145C38F-47B5-4B27-83A4-B36D86FA4BA9' AND "Value" = 'SLABreach')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('e03353a0-b0e5-4ac7-b070-4aef2fe0439a', '5145C38F-47B5-4B27-83A4-B36D86FA4BA9', 4, 'SLABreach', 'SLABreach', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = 'bcea4ce7-c34b-4661-930e-4692f9b38fcf' OR ("EntityFieldID" = '5145C38F-47B5-4B27-83A4-B36D86FA4BA9' AND "Value" = 'SLAWarning')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('bcea4ce7-c34b-4661-930e-4692f9b38fcf', '5145C38F-47B5-4B27-83A4-B36D86FA4BA9', 5, 'SLAWarning', 'SLAWarning', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '97e3b49e-1404-4dbc-9249-8db6b34b9e81' OR ("EntityFieldID" = '5145C38F-47B5-4B27-83A4-B36D86FA4BA9' AND "Value" = 'UrgentUnassigned')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('97e3b49e-1404-4dbc-9249-8db6b34b9e81', '5145C38F-47B5-4B27-83A4-B36D86FA4BA9', 6, 'UrgentUnassigned', 'UrgentUnassigned', 'Check', NOW(), NOW());
    END IF;
END $$;

UPDATE ${mjSchema}."EntityField" SET "ValueListType"='List' WHERE "ID"='5145C38F-47B5-4B27-83A4-B36D86FA4BA9';

/* SQL text to sync 4 entity field value row(s) for entity field ID 5229AE3F-76B1-428D-A8C9-3A87C0C1337E */

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = 'bcb8208b-ae99-486c-9ce1-4f2c8807ea86' OR ("EntityFieldID" = '5229AE3F-76B1-428D-A8C9-3A87C0C1337E' AND "Value" = 'Acknowledged')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('bcb8208b-ae99-486c-9ce1-4f2c8807ea86', '5229AE3F-76B1-428D-A8C9-3A87C0C1337E', 1, 'Acknowledged', 'Acknowledged', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '44840876-319b-49ad-836c-ea694df257e7' OR ("EntityFieldID" = '5229AE3F-76B1-428D-A8C9-3A87C0C1337E' AND "Value" = 'Dismissed')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('44840876-319b-49ad-836c-ea694df257e7', '5229AE3F-76B1-428D-A8C9-3A87C0C1337E', 2, 'Dismissed', 'Dismissed', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = 'bc9887e0-8267-41f2-bb1f-b825fe810c32' OR ("EntityFieldID" = '5229AE3F-76B1-428D-A8C9-3A87C0C1337E' AND "Value" = 'Open')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('bc9887e0-8267-41f2-bb1f-b825fe810c32', '5229AE3F-76B1-428D-A8C9-3A87C0C1337E', 3, 'Open', 'Open', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '837a24d6-e155-4998-9825-3208c58d6914' OR ("EntityFieldID" = '5229AE3F-76B1-428D-A8C9-3A87C0C1337E' AND "Value" = 'Resolved')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('837a24d6-e155-4998-9825-3208c58d6914', '5229AE3F-76B1-428D-A8C9-3A87C0C1337E', 4, 'Resolved', 'Resolved', 'Check', NOW(), NOW());
    END IF;
END $$;

UPDATE ${mjSchema}."EntityField" SET "ValueListType"='List' WHERE "ID"='5229AE3F-76B1-428D-A8C9-3A87C0C1337E';

/* SQL text to sync 5 entity field value row(s) for entity field ID A75011FD-A5D5-4217-B3F8-CE38AD87C1A2 */

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '3b2ce11f-4dec-4f53-aec6-668a1a35f8ac' OR ("EntityFieldID" = 'A75011FD-A5D5-4217-B3F8-CE38AD87C1A2' AND "Value" = 'CloseAsExhausted')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('3b2ce11f-4dec-4f53-aec6-668a1a35f8ac', 'A75011FD-A5D5-4217-B3F8-CE38AD87C1A2', 1, 'CloseAsExhausted', 'CloseAsExhausted', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = 'e3317652-1daf-48e1-9206-162bd038bfbf' OR ("EntityFieldID" = 'A75011FD-A5D5-4217-B3F8-CE38AD87C1A2' AND "Value" = 'ContactSeeker')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('e3317652-1daf-48e1-9206-162bd038bfbf', 'A75011FD-A5D5-4217-B3F8-CE38AD87C1A2', 2, 'ContactSeeker', 'ContactSeeker', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = 'b6d021f4-f283-4fb1-9775-90b94e73d13f' OR ("EntityFieldID" = 'A75011FD-A5D5-4217-B3F8-CE38AD87C1A2' AND "Value" = 'ExpandPracticeArea')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('b6d021f4-f283-4fb1-9775-90b94e73d13f', 'A75011FD-A5D5-4217-B3F8-CE38AD87C1A2', 3, 'ExpandPracticeArea', 'ExpandPracticeArea', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '4dcfd4c5-bf99-4b02-a230-2071ce41749f' OR ("EntityFieldID" = 'A75011FD-A5D5-4217-B3F8-CE38AD87C1A2' AND "Value" = 'ExtendSLA')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('4dcfd4c5-bf99-4b02-a230-2071ce41749f', 'A75011FD-A5D5-4217-B3F8-CE38AD87C1A2', 4, 'ExtendSLA', 'ExtendSLA', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '2f044ef6-000d-4e59-b1a4-5c5cd2c5f277' OR ("EntityFieldID" = 'A75011FD-A5D5-4217-B3F8-CE38AD87C1A2' AND "Value" = 'ReassignNextCandidate')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('2f044ef6-000d-4e59-b1a4-5c5cd2c5f277', 'A75011FD-A5D5-4217-B3F8-CE38AD87C1A2', 5, 'ReassignNextCandidate', 'ReassignNextCandidate', 'Check', NOW(), NOW());
    END IF;
END $$;

UPDATE ${mjSchema}."EntityField" SET "ValueListType"='List' WHERE "ID"='A75011FD-A5D5-4217-B3F8-CE38AD87C1A2';

/* SQL text to sync 5 entity field value row(s) for entity field ID 852291C8-F813-4672-9B2B-66C38CDF45F4 */

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '0d9d2206-3dcc-45dd-8945-01daba5c081e' OR ("EntityFieldID" = '852291C8-F813-4672-9B2B-66C38CDF45F4' AND "Value" = 'Engaged')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('0d9d2206-3dcc-45dd-8945-01daba5c081e', '852291C8-F813-4672-9B2B-66C38CDF45F4', 1, 'Engaged', 'Engaged', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '35a6cf4d-3b5a-48bd-97ab-0a206f89c9f0' OR ("EntityFieldID" = '852291C8-F813-4672-9B2B-66C38CDF45F4' AND "Value" = 'Lost')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('35a6cf4d-3b5a-48bd-97ab-0a206f89c9f0', '852291C8-F813-4672-9B2B-66C38CDF45F4', 2, 'Lost', 'Lost', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '0d41bec4-14ba-4a73-9714-bd69200df808' OR ("EntityFieldID" = '852291C8-F813-4672-9B2B-66C38CDF45F4' AND "Value" = 'NoEngagement')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('0d41bec4-14ba-4a73-9714-bd69200df808', '852291C8-F813-4672-9B2B-66C38CDF45F4', 3, 'NoEngagement', 'NoEngagement', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '0465511f-76fb-46c4-8325-bd46be51e04a' OR ("EntityFieldID" = '852291C8-F813-4672-9B2B-66C38CDF45F4' AND "Value" = 'Resolved')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('0465511f-76fb-46c4-8325-bd46be51e04a', '852291C8-F813-4672-9B2B-66C38CDF45F4', 4, 'Resolved', 'Resolved', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '318ac92e-9264-4c3d-b221-ca6d51312db0' OR ("EntityFieldID" = '852291C8-F813-4672-9B2B-66C38CDF45F4' AND "Value" = 'Withdrawn')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('318ac92e-9264-4c3d-b221-ca6d51312db0', '852291C8-F813-4672-9B2B-66C38CDF45F4', 5, 'Withdrawn', 'Withdrawn', 'Check', NOW(), NOW());
    END IF;
END $$;

UPDATE ${mjSchema}."EntityField" SET "ValueListType"='List' WHERE "ID"='852291C8-F813-4672-9B2B-66C38CDF45F4';

/* SQL text to sync 3 entity field value row(s) for entity field ID EDE069D5-653E-4B8A-A16C-F6D3B608DBAD */

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '2b254985-9749-4407-a98c-eea5ca4fed35' OR ("EntityFieldID" = 'EDE069D5-653E-4B8A-A16C-F6D3B608DBAD' AND "Value" = 'Operator')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('2b254985-9749-4407-a98c-eea5ca4fed35', 'EDE069D5-653E-4B8A-A16C-F6D3B608DBAD', 1, 'Operator', 'Operator', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = 'd2326b78-c962-4f9f-8acb-a39d304d6cf9' OR ("EntityFieldID" = 'EDE069D5-653E-4B8A-A16C-F6D3B608DBAD' AND "Value" = 'Professional')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('d2326b78-c962-4f9f-8acb-a39d304d6cf9', 'EDE069D5-653E-4B8A-A16C-F6D3B608DBAD', 2, 'Professional', 'Professional', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '8d912aa2-e000-449c-98d2-f7ae6581b45d' OR ("EntityFieldID" = 'EDE069D5-653E-4B8A-A16C-F6D3B608DBAD' AND "Value" = 'Seeker')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('8d912aa2-e000-449c-98d2-f7ae6581b45d', 'EDE069D5-653E-4B8A-A16C-F6D3B608DBAD', 3, 'Seeker', 'Seeker', 'Check', NOW(), NOW());
    END IF;
END $$;

UPDATE ${mjSchema}."EntityField" SET "ValueListType"='List' WHERE "ID"='EDE069D5-653E-4B8A-A16C-F6D3B608DBAD';

/* SQL text to sync 3 entity field value row(s) for entity field ID BAE2CEBD-839D-4C88-B16E-C94A9B2EB995 */

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '16dea1f2-ce7e-42f9-b687-512be715c773' OR ("EntityFieldID" = 'BAE2CEBD-839D-4C88-B16E-C94A9B2EB995' AND "Value" = 'OnLeave')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('16dea1f2-ce7e-42f9-b687-512be715c773', 'BAE2CEBD-839D-4C88-B16E-C94A9B2EB995', 1, 'OnLeave', 'OnLeave', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '623de67f-c2c9-4ab7-877a-440df8bcbee1' OR ("EntityFieldID" = 'BAE2CEBD-839D-4C88-B16E-C94A9B2EB995' AND "Value" = 'Paused')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('623de67f-c2c9-4ab7-877a-440df8bcbee1', 'BAE2CEBD-839D-4C88-B16E-C94A9B2EB995', 2, 'Paused', 'Paused', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '4911c190-6d36-44e5-9640-7a3ada5dd177' OR ("EntityFieldID" = 'BAE2CEBD-839D-4C88-B16E-C94A9B2EB995' AND "Value" = 'ReducedCapacity')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('4911c190-6d36-44e5-9640-7a3ada5dd177', 'BAE2CEBD-839D-4C88-B16E-C94A9B2EB995', 3, 'ReducedCapacity', 'ReducedCapacity', 'Check', NOW(), NOW());
    END IF;
END $$;

UPDATE ${mjSchema}."EntityField" SET "ValueListType"='List' WHERE "ID"='BAE2CEBD-839D-4C88-B16E-C94A9B2EB995';

/* SQL text to sync 5 entity field value row(s) for ProfessionalCredential.VerificationStatus (resolved dynamically; created via NEWID() in V202611141200) */
-- @CredVerStatusEFID (T-SQL batch variable) is inlined below as its SELECT

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 WHERE (SELECT "TOP" 1 "ID" FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'D1000001-0000-0000-0000-000000000011' AND "Name" = 'VerificationStatus') IS NULL
    ) THEN
        IF NOT EXISTS (SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = 'ac29bf4b-3034-4305-877f-541ddda242cb' OR ("EntityFieldID" = (SELECT "TOP" 1 "ID" FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'D1000001-0000-0000-0000-000000000011' AND "Name" = 'VerificationStatus') AND "Value" = 'Expired'))
        INSERT INTO ${mjSchema}."EntityFieldValue" ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt") VALUES ('ac29bf4b-3034-4305-877f-541ddda242cb', (SELECT "TOP" 1 "ID" FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'D1000001-0000-0000-0000-000000000011' AND "Name" = 'VerificationStatus'), 1, 'Expired', 'Expired', 'Check', NOW(), NOW());
        IF NOT EXISTS (SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '4c04a4c3-db13-480e-986c-5880d363cb8d' OR ("EntityFieldID" = (SELECT "TOP" 1 "ID" FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'D1000001-0000-0000-0000-000000000011' AND "Name" = 'VerificationStatus') AND "Value" = 'Pending'))
        INSERT INTO ${mjSchema}."EntityFieldValue" ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt") VALUES ('4c04a4c3-db13-480e-986c-5880d363cb8d', (SELECT "TOP" 1 "ID" FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'D1000001-0000-0000-0000-000000000011' AND "Name" = 'VerificationStatus'), 2, 'Pending', 'Pending', 'Check', NOW(), NOW());
        IF NOT EXISTS (SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = 'e3598b7a-8af1-418a-a905-6cd9946aa35a' OR ("EntityFieldID" = (SELECT "TOP" 1 "ID" FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'D1000001-0000-0000-0000-000000000011' AND "Name" = 'VerificationStatus') AND "Value" = 'Rejected'))
        INSERT INTO ${mjSchema}."EntityFieldValue" ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt") VALUES ('e3598b7a-8af1-418a-a905-6cd9946aa35a', (SELECT "TOP" 1 "ID" FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'D1000001-0000-0000-0000-000000000011' AND "Name" = 'VerificationStatus'), 3, 'Rejected', 'Rejected', 'Check', NOW(), NOW());
        IF NOT EXISTS (SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = 'bd434b77-8b43-4073-94d2-8e2a688dcc37' OR ("EntityFieldID" = (SELECT "TOP" 1 "ID" FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'D1000001-0000-0000-0000-000000000011' AND "Name" = 'VerificationStatus') AND "Value" = 'Revoked'))
        INSERT INTO ${mjSchema}."EntityFieldValue" ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt") VALUES ('bd434b77-8b43-4073-94d2-8e2a688dcc37', (SELECT "TOP" 1 "ID" FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'D1000001-0000-0000-0000-000000000011' AND "Name" = 'VerificationStatus'), 4, 'Revoked', 'Revoked', 'Check', NOW(), NOW());
        IF NOT EXISTS (SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '182427ef-62d2-4679-8090-c8440c3c1cd8' OR ("EntityFieldID" = (SELECT "TOP" 1 "ID" FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'D1000001-0000-0000-0000-000000000011' AND "Name" = 'VerificationStatus') AND "Value" = 'Verified'))
        INSERT INTO ${mjSchema}."EntityFieldValue" ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt") VALUES ('182427ef-62d2-4679-8090-c8440c3c1cd8', (SELECT "TOP" 1 "ID" FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'D1000001-0000-0000-0000-000000000011' AND "Name" = 'VerificationStatus'), 5, 'Verified', 'Verified', 'Check', NOW(), NOW());
        UPDATE ${mjSchema}."EntityField" SET "ValueListType"='List' WHERE "ID" = (SELECT "TOP" 1 "ID" FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'D1000001-0000-0000-0000-000000000011' AND "Name" = 'VerificationStatus');
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '204c41a9-c874-4055-a8b2-767a729dbc13' OR ("EntityFieldID" = 'B2E89257-885D-430D-8B33-6384A5BB8C62' AND "Value" = 'Concierge')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('204c41a9-c874-4055-a8b2-767a729dbc13', 'B2E89257-885D-430D-8B33-6384A5BB8C62', 1, 'Concierge', 'Concierge', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '458d3c40-a759-4d11-9b19-191d2b9d616d' OR ("EntityFieldID" = 'B2E89257-885D-430D-8B33-6384A5BB8C62' AND "Value" = 'FinderWidget')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('458d3c40-a759-4d11-9b19-191d2b9d616d', 'B2E89257-885D-430D-8B33-6384A5BB8C62', 2, 'FinderWidget', 'FinderWidget', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = '9ded6e6e-3e1a-4062-9c43-26bc632b84a4' OR ("EntityFieldID" = 'B2E89257-885D-430D-8B33-6384A5BB8C62' AND "Value" = 'OperatorManual')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('9ded6e6e-3e1a-4062-9c43-26bc632b84a4', 'B2E89257-885D-430D-8B33-6384A5BB8C62', 3, 'OperatorManual', 'OperatorManual', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = 'ed1fdd74-0e6e-4b73-ad19-9178be476e02' OR ("EntityFieldID" = 'B2E89257-885D-430D-8B33-6384A5BB8C62' AND "Value" = 'ProReferral')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('ed1fdd74-0e6e-4b73-ad19-9178be476e02', 'B2E89257-885D-430D-8B33-6384A5BB8C62', 4, 'ProReferral', 'ProReferral', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = 'e23ed970-cff5-4ba0-bd04-ea8ddeefb585' OR ("EntityFieldID" = 'B2E89257-885D-430D-8B33-6384A5BB8C62' AND "Value" = 'SeekerIntake')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('e23ed970-cff5-4ba0-bd04-ea8ddeefb585', 'B2E89257-885D-430D-8B33-6384A5BB8C62', 5, 'SeekerIntake', 'SeekerIntake', 'Check', NOW(), NOW());
    END IF;
END $$;

UPDATE ${mjSchema}."EntityField" SET "ValueListType"='List' WHERE "ID"='B2E89257-885D-430D-8B33-6384A5BB8C62';

/* SQL text to sync 8 entity field value row(s) for entity field ID 39FA22AE-02FA-4C9A-8592-95C9D1ADF13F */

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = 'b5032ce1-6516-4cb4-ab34-8fb951a9a85a' OR ("EntityFieldID" = '39FA22AE-02FA-4C9A-8592-95C9D1ADF13F' AND "Value" = 'Completed')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('b5032ce1-6516-4cb4-ab34-8fb951a9a85a', '39FA22AE-02FA-4C9A-8592-95C9D1ADF13F', 2, 'Completed', 'Completed', 'Check', NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityFieldValue" WHERE "ID" = 'df6c6b75-5a8b-44ad-be27-bf19c2e85fdb' OR ("EntityFieldID" = '39FA22AE-02FA-4C9A-8592-95C9D1ADF13F' AND "Value" = 'InProgress')
    ) THEN
        INSERT INTO ${mjSchema}."EntityFieldValue"
        ("ID", "EntityFieldID", "Sequence", "Value", "Code", "Source", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES
        ('df6c6b75-5a8b-44ad-be27-bf19c2e85fdb', '39FA22AE-02FA-4C9A-8592-95C9D1ADF13F', 6, 'InProgress', 'InProgress', 'Check', NOW(), NOW());
    END IF;
END $$;

UPDATE ${mjSchema}."EntityFieldValue" SET "Sequence"=3 WHERE "ID"='96352D48-F2E2-4D73-9FDE-D47395FD4990';

UPDATE ${mjSchema}."EntityFieldValue" SET "Sequence"=4 WHERE "ID"='6EA8FAFA-2CA6-4495-8D61-A126752D92AE';

UPDATE ${mjSchema}."EntityFieldValue" SET "Sequence"=5 WHERE "ID"='B99DA870-AFD8-4D11-ADBF-3E45E5F71C97';

UPDATE ${mjSchema}."EntityFieldValue" SET "Sequence"=7 WHERE "ID"='542FE463-55F4-4289-A7DC-557CB4B3016E';

UPDATE ${mjSchema}."EntityFieldValue" SET "Sequence"=8 WHERE "ID"='162C4A77-5744-4583-8702-2AD902601B9C';

UPDATE ${mjSchema}."EntityFieldValue" SET "Sequence"=9 WHERE "ID"='F701EB72-0D6E-4810-98DD-C74316F5DC8A';

/* Deterministic search-flag hygiene — clear AllowUserSearchAPI */

UPDATE ${mjSchema}."Entity"
         SET "AllowUserSearchAPI" = FALSE
         WHERE "ID" IN (
            SELECT e."ID"
            FROM ${mjSchema}."Entity" e
            WHERE e."AllowUserSearchAPI" = TRUE
              AND e."AutoUpdateAllowUserSearchAPI" = TRUE
              AND e."VirtualEntity" = FALSE
              AND COALESCE(e."FullTextSearchEnabled", 0) = 0
              AND e."SchemaName" = '__mj_BizAppsReferrals'
              AND NOT EXISTS (
               SELECT 1 FROM ${mjSchema}."EntityField" f2
               WHERE f2."EntityID" = e."ID"
                 AND f2."IncludeInUserSearchAPI" = TRUE
            )
         );


/* Create Entity Relationship: MJ_BizApps_Referrals: Professional Profiles -> MJ_BizApps_Referrals: Referral Outcomes (One To Many via ProfessionalProfileID) */

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityRelationship" WHERE "ID" = '964f00b5-d5f9-4ba1-af29-021dfe73611c' OR ("EntityID" = '7492A921-FFCF-4A3E-B59A-56C88D16DDE1' AND "RelatedEntityID" = 'A3000001-1111-4111-8111-000000000002' AND "RelatedEntityJoinField" = 'ProfessionalProfileID')
    ) THEN
        INSERT INTO ${mjSchema}."EntityRelationship" ("ID", "EntityID", "RelatedEntityID", "RelatedEntityJoinField", "Type", "BundleInAPI", "DisplayInForm", "Sequence", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES ('964f00b5-d5f9-4ba1-af29-021dfe73611c', '7492A921-FFCF-4A3E-B59A-56C88D16DDE1', 'A3000001-1111-4111-8111-000000000002', 'ProfessionalProfileID', 'One To Many', TRUE, TRUE, 6, NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityRelationship" WHERE "ID" = 'e42dfe52-6761-4eeb-88a7-5182e4b75980' OR ("EntityID" = '7492A921-FFCF-4A3E-B59A-56C88D16DDE1' AND "RelatedEntityID" = 'A3000001-1111-4111-8111-000000000003' AND "RelatedEntityJoinField" = 'ProfessionalProfileID')
    ) THEN
        INSERT INTO ${mjSchema}."EntityRelationship" ("ID", "EntityID", "RelatedEntityID", "RelatedEntityJoinField", "Type", "BundleInAPI", "DisplayInForm", "Sequence", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES ('e42dfe52-6761-4eeb-88a7-5182e4b75980', '7492A921-FFCF-4A3E-B59A-56C88D16DDE1', 'A3000001-1111-4111-8111-000000000003', 'ProfessionalProfileID', 'One To Many', TRUE, TRUE, 7, NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityRelationship" WHERE "ID" = 'a814ef7e-c6f1-432a-a41f-1af4d28e5ccb' OR ("EntityID" = '7492A921-FFCF-4A3E-B59A-56C88D16DDE1' AND "RelatedEntityID" = 'A3000001-1111-4111-8111-000000000004' AND "RelatedEntityJoinField" = 'ProfessionalProfileID')
    ) THEN
        INSERT INTO ${mjSchema}."EntityRelationship" ("ID", "EntityID", "RelatedEntityID", "RelatedEntityJoinField", "Type", "BundleInAPI", "DisplayInForm", "Sequence", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES ('a814ef7e-c6f1-432a-a41f-1af4d28e5ccb', '7492A921-FFCF-4A3E-B59A-56C88D16DDE1', 'A3000001-1111-4111-8111-000000000004', 'ProfessionalProfileID', 'One To Many', TRUE, TRUE, 8, NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityRelationship" WHERE "ID" = '9af5dcf8-1cf5-46f4-9b18-3261f0e7e893' OR ("EntityID" = '7492A921-FFCF-4A3E-B59A-56C88D16DDE1' AND "RelatedEntityID" = 'D1000001-0000-0000-0000-000000000011' AND "RelatedEntityJoinField" = 'ProfessionalProfileID')
    ) THEN
        INSERT INTO ${mjSchema}."EntityRelationship" ("ID", "EntityID", "RelatedEntityID", "RelatedEntityJoinField", "Type", "BundleInAPI", "DisplayInForm", "Sequence", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES ('9af5dcf8-1cf5-46f4-9b18-3261f0e7e893', '7492A921-FFCF-4A3E-B59A-56C88D16DDE1', 'D1000001-0000-0000-0000-000000000011', 'ProfessionalProfileID', 'One To Many', TRUE, TRUE, 9, NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityRelationship" WHERE "ID" = 'dfea46ef-cfbb-4593-b8ee-17bb16e1568b' OR ("EntityID" = '7492A921-FFCF-4A3E-B59A-56C88D16DDE1' AND "RelatedEntityID" = 'C1CEBBE7-15E6-4134-B303-96F38D585F65' AND "RelatedEntityJoinField" = 'ReferringProfessionalID')
    ) THEN
        INSERT INTO ${mjSchema}."EntityRelationship" ("ID", "EntityID", "RelatedEntityID", "RelatedEntityJoinField", "Type", "BundleInAPI", "DisplayInForm", "Sequence", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES ('dfea46ef-cfbb-4593-b8ee-17bb16e1568b', '7492A921-FFCF-4A3E-B59A-56C88D16DDE1', 'C1CEBBE7-15E6-4134-B303-96F38D585F65', 'ReferringProfessionalID', 'One To Many', TRUE, TRUE, 10, NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityRelationship" WHERE "ID" = '737487df-c1cd-451c-b1e5-3a242228668d' OR ("EntityID" = '7EB379C8-6C97-4640-B0AA-94F0874F4182' AND "RelatedEntityID" = 'A3000001-1111-4111-8111-000000000001' AND "RelatedEntityJoinField" = 'ReferralAssignmentID')
    ) THEN
        INSERT INTO ${mjSchema}."EntityRelationship" ("ID", "EntityID", "RelatedEntityID", "RelatedEntityJoinField", "Type", "BundleInAPI", "DisplayInForm", "Sequence", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES ('737487df-c1cd-451c-b1e5-3a242228668d', '7EB379C8-6C97-4640-B0AA-94F0874F4182', 'A3000001-1111-4111-8111-000000000001', 'ReferralAssignmentID', 'One To Many', TRUE, TRUE, 2, NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityRelationship" WHERE "ID" = 'e830e22b-964e-43a6-854d-1b4552bb21df' OR ("EntityID" = '7EB379C8-6C97-4640-B0AA-94F0874F4182' AND "RelatedEntityID" = 'A3000001-1111-4111-8111-000000000002' AND "RelatedEntityJoinField" = 'ReferralAssignmentID')
    ) THEN
        INSERT INTO ${mjSchema}."EntityRelationship" ("ID", "EntityID", "RelatedEntityID", "RelatedEntityJoinField", "Type", "BundleInAPI", "DisplayInForm", "Sequence", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES ('e830e22b-964e-43a6-854d-1b4552bb21df', '7EB379C8-6C97-4640-B0AA-94F0874F4182', 'A3000001-1111-4111-8111-000000000002', 'ReferralAssignmentID', 'One To Many', TRUE, TRUE, 3, NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityRelationship" WHERE "ID" = '7a789d63-840b-4700-9ad5-21c632b27784' OR ("EntityID" = 'C1CEBBE7-15E6-4134-B303-96F38D585F65' AND "RelatedEntityID" = 'A3000001-1111-4111-8111-000000000001' AND "RelatedEntityJoinField" = 'ReferralRequestID')
    ) THEN
        INSERT INTO ${mjSchema}."EntityRelationship" ("ID", "EntityID", "RelatedEntityID", "RelatedEntityJoinField", "Type", "BundleInAPI", "DisplayInForm", "Sequence", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES ('7a789d63-840b-4700-9ad5-21c632b27784', 'C1CEBBE7-15E6-4134-B303-96F38D585F65', 'A3000001-1111-4111-8111-000000000001', 'ReferralRequestID', 'One To Many', TRUE, TRUE, 4, NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityRelationship" WHERE "ID" = '01db2d79-7e62-41e8-aff1-b3c9c0832f11' OR ("EntityID" = 'C1CEBBE7-15E6-4134-B303-96F38D585F65' AND "RelatedEntityID" = 'A3000001-1111-4111-8111-000000000002' AND "RelatedEntityJoinField" = 'ReferralRequestID')
    ) THEN
        INSERT INTO ${mjSchema}."EntityRelationship" ("ID", "EntityID", "RelatedEntityID", "RelatedEntityJoinField", "Type", "BundleInAPI", "DisplayInForm", "Sequence", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES ('01db2d79-7e62-41e8-aff1-b3c9c0832f11', 'C1CEBBE7-15E6-4134-B303-96F38D585F65', 'A3000001-1111-4111-8111-000000000002', 'ReferralRequestID', 'One To Many', TRUE, TRUE, 5, NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityRelationship" WHERE "ID" = '64992aaf-bf6d-4783-8d63-25b726f70089' OR ("EntityID" = 'B6923104-236C-4100-BA23-C4AC354B47A8' AND "RelatedEntityID" = 'D1000001-0000-0000-0000-000000000011' AND "RelatedEntityJoinField" = 'JurisdictionID')
    ) THEN
        INSERT INTO ${mjSchema}."EntityRelationship" ("ID", "EntityID", "RelatedEntityID", "RelatedEntityJoinField", "Type", "BundleInAPI", "DisplayInForm", "Sequence", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES ('64992aaf-bf6d-4783-8d63-25b726f70089', 'B6923104-236C-4100-BA23-C4AC354B47A8', 'D1000001-0000-0000-0000-000000000011', 'JurisdictionID', 'One To Many', TRUE, TRUE, 4, NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityRelationship" WHERE "ID" = 'adad2c80-f91d-4747-bd37-fc73acb0764e' OR ("EntityID" = '7A94ADA9-7880-4FAE-97D8-DB0E934C3F5F' AND "RelatedEntityID" = 'A3000001-1111-4111-8111-000000000001' AND "RelatedEntityJoinField" = 'AcknowledgedByPersonID')
    ) THEN
        INSERT INTO ${mjSchema}."EntityRelationship" ("ID", "EntityID", "RelatedEntityID", "RelatedEntityJoinField", "Type", "BundleInAPI", "DisplayInForm", "Sequence", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES ('adad2c80-f91d-4747-bd37-fc73acb0764e', '7A94ADA9-7880-4FAE-97D8-DB0E934C3F5F', 'A3000001-1111-4111-8111-000000000001', 'AcknowledgedByPersonID', 'One To Many', TRUE, TRUE, 32, NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityRelationship" WHERE "ID" = '85e9656c-9a6e-4972-b3c7-e85a326f2500' OR ("EntityID" = '7A94ADA9-7880-4FAE-97D8-DB0E934C3F5F' AND "RelatedEntityID" = 'A3000001-1111-4111-8111-000000000001' AND "RelatedEntityJoinField" = 'ResolvedByPersonID')
    ) THEN
        INSERT INTO ${mjSchema}."EntityRelationship" ("ID", "EntityID", "RelatedEntityID", "RelatedEntityJoinField", "Type", "BundleInAPI", "DisplayInForm", "Sequence", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES ('85e9656c-9a6e-4972-b3c7-e85a326f2500', '7A94ADA9-7880-4FAE-97D8-DB0E934C3F5F', 'A3000001-1111-4111-8111-000000000001', 'ResolvedByPersonID', 'One To Many', TRUE, TRUE, 33, NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityRelationship" WHERE "ID" = 'a1f4b6af-8abf-4ddb-8e22-6727a22e3b60' OR ("EntityID" = '7A94ADA9-7880-4FAE-97D8-DB0E934C3F5F' AND "RelatedEntityID" = 'D1000001-0000-0000-0000-000000000011' AND "RelatedEntityJoinField" = 'VerifiedByPersonID')
    ) THEN
        INSERT INTO ${mjSchema}."EntityRelationship" ("ID", "EntityID", "RelatedEntityID", "RelatedEntityJoinField", "Type", "BundleInAPI", "DisplayInForm", "Sequence", "__mj_CreatedAt", "__mj_UpdatedAt")
        VALUES ('a1f4b6af-8abf-4ddb-8e22-6727a22e3b60', '7A94ADA9-7880-4FAE-97D8-DB0E934C3F5F', 'D1000001-0000-0000-0000-000000000011', 'VerifiedByPersonID', 'One To Many', TRUE, TRUE, 34, NOW(), NOW());
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '229729c8-9c97-4f5c-8cd1-de2cbc2112b7' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'ReferralRequest')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '229729c8-9c97-4f5c-8cd1-de2cbc2112b7',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'ReferralRequest',
        'Referral Request',
        NULL,
        'nvarchar',
        100,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'fbaaf7bb-9762-4e2f-8e7c-25faff4af034' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'AcknowledgedByPerson')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        'fbaaf7bb-9762-4e2f-8e7c-25faff4af034',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'AcknowledgedByPerson',
        'Acknowledged By Person',
        NULL,
        'nvarchar',
        500,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'd9ca7b5b-d49d-481d-819d-52eea2a04c2b' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'ResolvedByPerson')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        'd9ca7b5b-d49d-481d-819d-52eea2a04c2b',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'ResolvedByPerson',
        'Resolved By Person',
        NULL,
        'nvarchar',
        500,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '55f32818-7346-4752-aca7-5697ae816954' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000002' AND "Name" = 'ReferralRequest')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '55f32818-7346-4752-aca7-5697ae816954',
        'A3000001-1111-4111-8111-000000000002', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Outcomes"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000002'),
        'ReferralRequest',
        'Referral Request',
        NULL,
        'nvarchar',
        100,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '2dec9fc1-c840-4801-a4b5-9b64f471a505' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000002' AND "Name" = 'ProfessionalProfile')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '2dec9fc1-c840-4801-a4b5-9b64f471a505',
        'A3000001-1111-4111-8111-000000000002', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Outcomes"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000002'),
        'ProfessionalProfile',
        'Professional Profile',
        NULL,
        'nvarchar',
        400,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '7091779f-e82f-4048-b45c-2e3a538d344e' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000003' AND "Name" = 'ProfessionalProfile')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '7091779f-e82f-4048-b45c-2e3a538d344e',
        'A3000001-1111-4111-8111-000000000003', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Availability" "Windows"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000003'),
        'ProfessionalProfile',
        'Professional Profile',
        NULL,
        'nvarchar',
        400,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'cf23a36b-63ea-44e5-8cf7-16698f087fb5' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = 'ProfessionalProfile')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        'cf23a36b-63ea-44e5-8cf7-16698f087fb5',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        'ProfessionalProfile',
        'Professional Profile',
        NULL,
        'nvarchar',
        400,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '60d5effe-1fda-4ad4-a868-ab21916192c8' OR ("EntityID" = '21B34F7D-822B-4BA5-985C-52215D3DDB9D' AND "Name" = 'ReferralRequest')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '60d5effe-1fda-4ad4-a868-ab21916192c8',
        '21B34F7D-822B-4BA5-985C-52215D3DDB9D', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Feedbacks"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = '21B34F7D-822B-4BA5-985C-52215D3DDB9D'),
        'ReferralRequest',
        'Referral Request',
        NULL,
        'nvarchar',
        100,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '50c71a55-3547-46a7-9dbf-9fb021e5a705' OR ("EntityID" = '21B34F7D-822B-4BA5-985C-52215D3DDB9D' AND "Name" = 'ProfessionalProfile')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '50c71a55-3547-46a7-9dbf-9fb021e5a705',
        '21B34F7D-822B-4BA5-985C-52215D3DDB9D', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Feedbacks"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = '21B34F7D-822B-4BA5-985C-52215D3DDB9D'),
        'ProfessionalProfile',
        'Professional Profile',
        NULL,
        'nvarchar',
        400,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '07b5494e-66a5-4b71-8a93-1b1335cd36ca' OR ("EntityID" = '9210D51B-1131-4C40-80DF-62DC5799AFFB' AND "Name" = 'ProfessionalProfile')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '07b5494e-66a5-4b71-8a93-1b1335cd36ca',
        '9210D51B-1131-4C40-80DF-62DC5799AFFB', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Jurisdictions"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = '9210D51B-1131-4C40-80DF-62DC5799AFFB'),
        'ProfessionalProfile',
        'Professional Profile',
        NULL,
        'nvarchar',
        400,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '009952b8-32fa-4928-a3ec-35a06ab045fb' OR ("EntityID" = 'FBE2E751-72F9-4136-9B77-755C1D192185' AND "Name" = 'ProfessionalProfile')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '009952b8-32fa-4928-a3ec-35a06ab045fb',
        'FBE2E751-72F9-4136-9B77-755C1D192185', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Practice" "Areas"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'FBE2E751-72F9-4136-9B77-755C1D192185'),
        'ProfessionalProfile',
        'Professional Profile',
        NULL,
        'nvarchar',
        400,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '725a7f37-a8ac-4d34-a592-74f8079fb3fa' OR ("EntityID" = '7EB379C8-6C97-4640-B0AA-94F0874F4182' AND "Name" = 'ReferralRequest')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '725a7f37-a8ac-4d34-a592-74f8079fb3fa',
        '7EB379C8-6C97-4640-B0AA-94F0874F4182', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Assignments"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = '7EB379C8-6C97-4640-B0AA-94F0874F4182'),
        'ReferralRequest',
        'Referral Request',
        NULL,
        'nvarchar',
        100,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '0966a67d-ef07-4c51-9455-30ade3282e97' OR ("EntityID" = '7EB379C8-6C97-4640-B0AA-94F0874F4182' AND "Name" = 'ProfessionalProfile')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '0966a67d-ef07-4c51-9455-30ade3282e97',
        '7EB379C8-6C97-4640-B0AA-94F0874F4182', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Assignments"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = '7EB379C8-6C97-4640-B0AA-94F0874F4182'),
        'ProfessionalProfile',
        'Professional Profile',
        NULL,
        'nvarchar',
        400,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '3cf5534f-d138-4aa0-8f10-8ae86a2d1480' OR ("EntityID" = 'C1CEBBE7-15E6-4134-B303-96F38D585F65' AND "Name" = 'AssignedProfessional')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '3cf5534f-d138-4aa0-8f10-8ae86a2d1480',
        'C1CEBBE7-15E6-4134-B303-96F38D585F65', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Requests"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'C1CEBBE7-15E6-4134-B303-96F38D585F65'),
        'AssignedProfessional',
        'Assigned Professional',
        NULL,
        'nvarchar',
        400,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '923b6d63-dc4f-4423-a360-488b89322f0c' OR ("EntityID" = 'C1CEBBE7-15E6-4134-B303-96F38D585F65' AND "Name" = 'ReferringProfessional')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        '923b6d63-dc4f-4423-a360-488b89322f0c',
        'C1CEBBE7-15E6-4134-B303-96F38D585F65', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Requests"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'C1CEBBE7-15E6-4134-B303-96F38D585F65'),
        'ReferringProfessional',
        'Referring Professional',
        NULL,
        'nvarchar',
        400,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'feed4720-4046-4bca-8058-aed27581218a' OR ("EntityID" = 'B932CD45-C00E-4C73-A21F-FAE50020AF94' AND "Name" = 'ReferralRequest')
    ) THEN
        INSERT INTO ${mjSchema}."EntityField"
        (
        "ID",
        "EntityID",
        "Sequence",
        "Name",
        "DisplayName",
        "Description",
        "Type",
        "Length",
        "Precision",
        "Scale",
        "AllowsNull",
        "DefaultValue",
        "AutoIncrement",
        "AllowUpdateAPI",
        "IsVirtual",
        "IsComputed",
        "RelatedEntityID",
        "RelatedEntityFieldName",
        "IsNameField",
        "IncludeInUserSearchAPI",
        "IncludeRelatedEntityNameFieldInBaseView",
        "DefaultInView",
        "IsPrimaryKey",
        "IsUnique",
        "RelatedEntityDisplayType",
        "__mj_CreatedAt",
        "__mj_UpdatedAt"
        )
        VALUES
        (
        'feed4720-4046-4bca-8058-aed27581218a',
        'B932CD45-C00E-4C73-A21F-FAE50020AF94', -- "Entity": "MJ_BizApps_Referrals": "Conflict" Check "Parties"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'B932CD45-C00E-4C73-A21F-FAE50020AF94'),
        'ReferralRequest',
        'Referral Request',
        NULL,
        'nvarchar',
        100,
        0,
        0,
        TRUE,
        NULL,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        'Search',
        NOW(),
        NOW()
        );
    END IF;
END $$;


-- ===================== Grants =====================

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwConflictCheckParties" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwConflictCheckParties" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwConflictCheckParties" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwConflictCheckParties" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Base View Permissions SQL for MJ_BizApps_Referrals: Conflict Check Parties */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Conflict Check Parties
-- Item: Permissions for vwConflictCheckParties
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwConflictCheckParties" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwConflictCheckParties" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwConflictCheckParties" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwConflictCheckParties" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate SQL for MJ_BizApps_Referrals: Conflict Check Parties */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Conflict Check Parties
-- Item: spCreateConflictCheckParty
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- CREATE PROCEDURE FOR ConflictCheckParty
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateConflictCheckParty" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateConflictCheckParty" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateConflictCheckParty" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate Permissions for MJ_BizApps_Referrals: Conflict Check Parties */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateConflictCheckParty" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateConflictCheckParty" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateConflictCheckParty" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spUpdate SQL for MJ_BizApps_Referrals: Conflict Check Parties */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Conflict Check Parties
-- Item: spUpdateConflictCheckParty
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- UPDATE PROCEDURE FOR ConflictCheckParty
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateConflictCheckParty" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateConflictCheckParty" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateConflictCheckParty" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateConflictCheckParty" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateConflictCheckParty" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateConflictCheckParty" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete SQL for MJ_BizApps_Referrals: Conflict Check Parties */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Conflict Check Parties
-- Item: spDeleteConflictCheckParty
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- DELETE PROCEDURE FOR ConflictCheckParty
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteConflictCheckParty" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteConflictCheckParty" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteConflictCheckParty" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete Permissions for MJ_BizApps_Referrals: Conflict Check Parties */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteConflictCheckParty" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteConflictCheckParty" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteConflictCheckParty" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Index for Foreign Keys for ProfessionalAvailabilityWindow */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Availability Windows
-- Item: Index for Foreign Keys
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------;

/* Base View SQL for MJ_BizApps_Referrals: Professional Availability Windows */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Availability Windows
-- Item: vwProfessionalAvailabilityWindows
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- BASE VIEW FOR ENTITY:      MJ_BizApps_Referrals: Professional Availability Windows
-----               SCHEMA:      __mj_BizAppsReferrals
-----               BASE TABLE:  ProfessionalAvailabilityWindow
-----               PRIMARY KEY: ID
------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalAvailabilityWindows" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalAvailabilityWindows" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalAvailabilityWindows" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwProfessionalAvailabilityWindows" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Base View Permissions SQL for MJ_BizApps_Referrals: Professional Availability Windows */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Availability Windows
-- Item: Permissions for vwProfessionalAvailabilityWindows
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalAvailabilityWindows" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalAvailabilityWindows" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalAvailabilityWindows" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwProfessionalAvailabilityWindows" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate SQL for MJ_BizApps_Referrals: Professional Availability Windows */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Availability Windows
-- Item: spCreateProfessionalAvailabilityWindow
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- CREATE PROCEDURE FOR ProfessionalAvailabilityWindow
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalAvailabilityWindow" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalAvailabilityWindow" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalAvailabilityWindow" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate Permissions for MJ_BizApps_Referrals: Professional Availability Windows */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalAvailabilityWindow" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalAvailabilityWindow" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalAvailabilityWindow" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spUpdate SQL for MJ_BizApps_Referrals: Professional Availability Windows */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Availability Windows
-- Item: spUpdateProfessionalAvailabilityWindow
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- UPDATE PROCEDURE FOR ProfessionalAvailabilityWindow
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalAvailabilityWindow" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalAvailabilityWindow" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalAvailabilityWindow" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalAvailabilityWindow" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalAvailabilityWindow" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalAvailabilityWindow" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete SQL for MJ_BizApps_Referrals: Professional Availability Windows */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Availability Windows
-- Item: spDeleteProfessionalAvailabilityWindow
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- DELETE PROCEDURE FOR ProfessionalAvailabilityWindow
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalAvailabilityWindow" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalAvailabilityWindow" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalAvailabilityWindow" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete Permissions for MJ_BizApps_Referrals: Professional Availability Windows */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalAvailabilityWindow" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalAvailabilityWindow" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalAvailabilityWindow" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Index for Foreign Keys for ProfessionalCredential */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Credentials
-- Item: Index for Foreign Keys
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------;

/* Base View SQL for MJ_BizApps_Referrals: Professional Credentials */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Credentials
-- Item: vwProfessionalCredentials
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- BASE VIEW FOR ENTITY:      MJ_BizApps_Referrals: Professional Credentials
-----               SCHEMA:      __mj_BizAppsReferrals
-----               BASE TABLE:  ProfessionalCredential
-----               PRIMARY KEY: ID
------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalCredentials" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalCredentials" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalCredentials" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
/* Base View Permissions SQL for MJ_BizApps_Referrals: Professional Credentials */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Credentials
-- Item: Permissions for vwProfessionalCredentials
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalCredentials" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalCredentials" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalCredentials" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate SQL for MJ_BizApps_Referrals: Professional Credentials */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Credentials
-- Item: spCreateProfessionalCredential
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- CREATE PROCEDURE FOR ProfessionalCredential
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalCredential" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalCredential" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate Permissions for MJ_BizApps_Referrals: Professional Credentials */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalCredential" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalCredential" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spUpdate SQL for MJ_BizApps_Referrals: Professional Credentials */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Credentials
-- Item: spUpdateProfessionalCredential
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- UPDATE PROCEDURE FOR ProfessionalCredential
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalCredential" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalCredential" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalCredential" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalCredential" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete SQL for MJ_BizApps_Referrals: Professional Credentials */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Credentials
-- Item: spDeleteProfessionalCredential
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- DELETE PROCEDURE FOR ProfessionalCredential
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalCredential" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalCredential" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete Permissions for MJ_BizApps_Referrals: Professional Credentials */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalCredential" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalCredential" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Base View SQL for MJ_BizApps_Referrals: Professional Jurisdictions */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Jurisdictions
-- Item: vwProfessionalJurisdictions
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- BASE VIEW FOR ENTITY:      MJ_BizApps_Referrals: Professional Jurisdictions
-----               SCHEMA:      __mj_BizAppsReferrals
-----               BASE TABLE:  ProfessionalJurisdiction
-----               PRIMARY KEY: ID
------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalJurisdictions" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalJurisdictions" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalJurisdictions" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwProfessionalJurisdictions" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Base View Permissions SQL for MJ_BizApps_Referrals: Professional Jurisdictions */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Jurisdictions
-- Item: Permissions for vwProfessionalJurisdictions
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalJurisdictions" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalJurisdictions" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalJurisdictions" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwProfessionalJurisdictions" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate SQL for MJ_BizApps_Referrals: Professional Jurisdictions */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Jurisdictions
-- Item: spCreateProfessionalJurisdiction
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- CREATE PROCEDURE FOR ProfessionalJurisdiction
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalJurisdiction" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalJurisdiction" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalJurisdiction" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate Permissions for MJ_BizApps_Referrals: Professional Jurisdictions */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalJurisdiction" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalJurisdiction" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalJurisdiction" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spUpdate SQL for MJ_BizApps_Referrals: Professional Jurisdictions */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Jurisdictions
-- Item: spUpdateProfessionalJurisdiction
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- UPDATE PROCEDURE FOR ProfessionalJurisdiction
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalJurisdiction" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalJurisdiction" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalJurisdiction" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalJurisdiction" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalJurisdiction" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalJurisdiction" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete SQL for MJ_BizApps_Referrals: Professional Jurisdictions */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Jurisdictions
-- Item: spDeleteProfessionalJurisdiction
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- DELETE PROCEDURE FOR ProfessionalJurisdiction
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalJurisdiction" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalJurisdiction" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalJurisdiction" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete Permissions for MJ_BizApps_Referrals: Professional Jurisdictions */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalJurisdiction" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalJurisdiction" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalJurisdiction" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Base View SQL for MJ_BizApps_Referrals: Professional Practice Areas */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Practice Areas
-- Item: vwProfessionalPracticeAreas
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- BASE VIEW FOR ENTITY:      MJ_BizApps_Referrals: Professional Practice Areas
-----               SCHEMA:      __mj_BizAppsReferrals
-----               BASE TABLE:  ProfessionalPracticeArea
-----               PRIMARY KEY: ID
------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalPracticeAreas" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalPracticeAreas" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalPracticeAreas" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwProfessionalPracticeAreas" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Base View Permissions SQL for MJ_BizApps_Referrals: Professional Practice Areas */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Practice Areas
-- Item: Permissions for vwProfessionalPracticeAreas
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalPracticeAreas" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalPracticeAreas" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalPracticeAreas" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwProfessionalPracticeAreas" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate SQL for MJ_BizApps_Referrals: Professional Practice Areas */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Practice Areas
-- Item: spCreateProfessionalPracticeArea
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- CREATE PROCEDURE FOR ProfessionalPracticeArea
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalPracticeArea" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalPracticeArea" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalPracticeArea" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate Permissions for MJ_BizApps_Referrals: Professional Practice Areas */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalPracticeArea" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalPracticeArea" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalPracticeArea" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spUpdate SQL for MJ_BizApps_Referrals: Professional Practice Areas */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Practice Areas
-- Item: spUpdateProfessionalPracticeArea
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- UPDATE PROCEDURE FOR ProfessionalPracticeArea
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalPracticeArea" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalPracticeArea" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalPracticeArea" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalPracticeArea" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalPracticeArea" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalPracticeArea" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete SQL for MJ_BizApps_Referrals: Professional Practice Areas */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Practice Areas
-- Item: spDeleteProfessionalPracticeArea
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- DELETE PROCEDURE FOR ProfessionalPracticeArea
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalPracticeArea" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalPracticeArea" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalPracticeArea" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete Permissions for MJ_BizApps_Referrals: Professional Practice Areas */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalPracticeArea" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalPracticeArea" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalPracticeArea" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Index for Foreign Keys for ProfessionalProfile */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Profiles
-- Item: Index for Foreign Keys
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------;

/* Base View SQL for MJ_BizApps_Referrals: Professional Profiles */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Profiles
-- Item: vwProfessionalProfiles
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- BASE VIEW FOR ENTITY:      MJ_BizApps_Referrals: Professional Profiles
-----               SCHEMA:      __mj_BizAppsReferrals
-----               BASE TABLE:  ProfessionalProfile
-----               PRIMARY KEY: ID
------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalProfiles" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalProfiles" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalProfiles" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwProfessionalProfiles" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Base View Permissions SQL for MJ_BizApps_Referrals: Professional Profiles */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Profiles
-- Item: Permissions for vwProfessionalProfiles
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalProfiles" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalProfiles" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwProfessionalProfiles" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwProfessionalProfiles" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate SQL for MJ_BizApps_Referrals: Professional Profiles */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Profiles
-- Item: spCreateProfessionalProfile
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- CREATE PROCEDURE FOR ProfessionalProfile
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalProfile" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalProfile" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalProfile" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate Permissions for MJ_BizApps_Referrals: Professional Profiles */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalProfile" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalProfile" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalProfile" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spUpdate SQL for MJ_BizApps_Referrals: Professional Profiles */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Profiles
-- Item: spUpdateProfessionalProfile
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- UPDATE PROCEDURE FOR ProfessionalProfile
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalProfile" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalProfile" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalProfile" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalProfile" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalProfile" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalProfile" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete SQL for MJ_BizApps_Referrals: Professional Profiles */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Professional Profiles
-- Item: spDeleteProfessionalProfile
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- DELETE PROCEDURE FOR ProfessionalProfile
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalProfile" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalProfile" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalProfile" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete Permissions for MJ_BizApps_Referrals: Professional Profiles */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalProfile" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalProfile" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalProfile" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* SQL text to update entity field related entity name field map for entity field ID 372DE663-CB5D-445A-B5C6-4162D9BF51F2 */

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReciprocitySnapshots" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReciprocitySnapshots" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReciprocitySnapshots" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwReciprocitySnapshots" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Base View Permissions SQL for MJ_BizApps_Referrals: Reciprocity Snapshots */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Reciprocity Snapshots
-- Item: Permissions for vwReciprocitySnapshots
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReciprocitySnapshots" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReciprocitySnapshots" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReciprocitySnapshots" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwReciprocitySnapshots" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate SQL for MJ_BizApps_Referrals: Reciprocity Snapshots */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Reciprocity Snapshots
-- Item: spCreateReciprocitySnapshot
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- CREATE PROCEDURE FOR ReciprocitySnapshot
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReciprocitySnapshot" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReciprocitySnapshot" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReciprocitySnapshot" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate Permissions for MJ_BizApps_Referrals: Reciprocity Snapshots */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReciprocitySnapshot" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReciprocitySnapshot" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReciprocitySnapshot" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spUpdate SQL for MJ_BizApps_Referrals: Reciprocity Snapshots */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Reciprocity Snapshots
-- Item: spUpdateReciprocitySnapshot
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- UPDATE PROCEDURE FOR ReciprocitySnapshot
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReciprocitySnapshot" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReciprocitySnapshot" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReciprocitySnapshot" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReciprocitySnapshot" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReciprocitySnapshot" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReciprocitySnapshot" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete SQL for MJ_BizApps_Referrals: Reciprocity Snapshots */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Reciprocity Snapshots
-- Item: spDeleteReciprocitySnapshot
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- DELETE PROCEDURE FOR ReciprocitySnapshot
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReciprocitySnapshot" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReciprocitySnapshot" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReciprocitySnapshot" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete Permissions for MJ_BizApps_Referrals: Reciprocity Snapshots */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReciprocitySnapshot" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReciprocitySnapshot" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReciprocitySnapshot" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Index for Foreign Keys for ReferralAssignment */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Assignments
-- Item: Index for Foreign Keys
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------;

/* Base View SQL for MJ_BizApps_Referrals: Referral Assignments */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Assignments
-- Item: vwReferralAssignments
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- BASE VIEW FOR ENTITY:      MJ_BizApps_Referrals: Referral Assignments
-----               SCHEMA:      __mj_BizAppsReferrals
-----               BASE TABLE:  ReferralAssignment
-----               PRIMARY KEY: ID
------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralAssignments" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralAssignments" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralAssignments" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwReferralAssignments" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Base View Permissions SQL for MJ_BizApps_Referrals: Referral Assignments */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Assignments
-- Item: Permissions for vwReferralAssignments
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralAssignments" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralAssignments" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralAssignments" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwReferralAssignments" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate SQL for MJ_BizApps_Referrals: Referral Assignments */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Assignments
-- Item: spCreateReferralAssignment
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- CREATE PROCEDURE FOR ReferralAssignment
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralAssignment" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralAssignment" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralAssignment" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate Permissions for MJ_BizApps_Referrals: Referral Assignments */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralAssignment" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralAssignment" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralAssignment" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spUpdate SQL for MJ_BizApps_Referrals: Referral Assignments */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Assignments
-- Item: spUpdateReferralAssignment
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- UPDATE PROCEDURE FOR ReferralAssignment
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralAssignment" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralAssignment" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralAssignment" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralAssignment" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralAssignment" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralAssignment" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete SQL for MJ_BizApps_Referrals: Referral Assignments */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Assignments
-- Item: spDeleteReferralAssignment
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- DELETE PROCEDURE FOR ReferralAssignment
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralAssignment" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralAssignment" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralAssignment" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete Permissions for MJ_BizApps_Referrals: Referral Assignments */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralAssignment" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralAssignment" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralAssignment" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Index for Foreign Keys for ReferralEscalation */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Escalations
-- Item: Index for Foreign Keys
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------;

/* Base View SQL for MJ_BizApps_Referrals: Referral Escalations */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Escalations
-- Item: vwReferralEscalations
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- BASE VIEW FOR ENTITY:      MJ_BizApps_Referrals: Referral Escalations
-----               SCHEMA:      __mj_BizAppsReferrals
-----               BASE TABLE:  ReferralEscalation
-----               PRIMARY KEY: ID
------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralEscalations" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralEscalations" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralEscalations" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwReferralEscalations" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Base View Permissions SQL for MJ_BizApps_Referrals: Referral Escalations */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Escalations
-- Item: Permissions for vwReferralEscalations
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralEscalations" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralEscalations" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralEscalations" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwReferralEscalations" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate SQL for MJ_BizApps_Referrals: Referral Escalations */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Escalations
-- Item: spCreateReferralEscalation
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- CREATE PROCEDURE FOR ReferralEscalation
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralEscalation" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralEscalation" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralEscalation" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate Permissions for MJ_BizApps_Referrals: Referral Escalations */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralEscalation" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralEscalation" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralEscalation" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spUpdate SQL for MJ_BizApps_Referrals: Referral Escalations */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Escalations
-- Item: spUpdateReferralEscalation
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- UPDATE PROCEDURE FOR ReferralEscalation
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralEscalation" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralEscalation" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralEscalation" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralEscalation" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralEscalation" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralEscalation" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete SQL for MJ_BizApps_Referrals: Referral Escalations */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Escalations
-- Item: spDeleteReferralEscalation
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- DELETE PROCEDURE FOR ReferralEscalation
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralEscalation" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralEscalation" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralEscalation" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete Permissions for MJ_BizApps_Referrals: Referral Escalations */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralEscalation" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralEscalation" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralEscalation" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Base View SQL for MJ_BizApps_Referrals: Referral Feedbacks */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Feedbacks
-- Item: vwReferralFeedbacks
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- BASE VIEW FOR ENTITY:      MJ_BizApps_Referrals: Referral Feedbacks
-----               SCHEMA:      __mj_BizAppsReferrals
-----               BASE TABLE:  ReferralFeedback
-----               PRIMARY KEY: ID
------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralFeedbacks" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralFeedbacks" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralFeedbacks" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwReferralFeedbacks" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Base View Permissions SQL for MJ_BizApps_Referrals: Referral Feedbacks */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Feedbacks
-- Item: Permissions for vwReferralFeedbacks
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralFeedbacks" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralFeedbacks" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralFeedbacks" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwReferralFeedbacks" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate SQL for MJ_BizApps_Referrals: Referral Feedbacks */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Feedbacks
-- Item: spCreateReferralFeedback
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- CREATE PROCEDURE FOR ReferralFeedback
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralFeedback" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralFeedback" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralFeedback" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate Permissions for MJ_BizApps_Referrals: Referral Feedbacks */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralFeedback" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralFeedback" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralFeedback" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spUpdate SQL for MJ_BizApps_Referrals: Referral Feedbacks */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Feedbacks
-- Item: spUpdateReferralFeedback
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- UPDATE PROCEDURE FOR ReferralFeedback
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralFeedback" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralFeedback" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralFeedback" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralFeedback" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralFeedback" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralFeedback" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete SQL for MJ_BizApps_Referrals: Referral Feedbacks */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Feedbacks
-- Item: spDeleteReferralFeedback
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- DELETE PROCEDURE FOR ReferralFeedback
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralFeedback" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralFeedback" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralFeedback" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete Permissions for MJ_BizApps_Referrals: Referral Feedbacks */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralFeedback" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralFeedback" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralFeedback" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Index for Foreign Keys for ReferralOutcome */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Outcomes
-- Item: Index for Foreign Keys
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------;

/* Base View SQL for MJ_BizApps_Referrals: Referral Outcomes */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Outcomes
-- Item: vwReferralOutcomes
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- BASE VIEW FOR ENTITY:      MJ_BizApps_Referrals: Referral Outcomes
-----               SCHEMA:      __mj_BizAppsReferrals
-----               BASE TABLE:  ReferralOutcome
-----               PRIMARY KEY: ID
------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralOutcomes" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralOutcomes" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralOutcomes" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwReferralOutcomes" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Base View Permissions SQL for MJ_BizApps_Referrals: Referral Outcomes */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Outcomes
-- Item: Permissions for vwReferralOutcomes
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralOutcomes" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralOutcomes" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralOutcomes" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwReferralOutcomes" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate SQL for MJ_BizApps_Referrals: Referral Outcomes */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Outcomes
-- Item: spCreateReferralOutcome
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- CREATE PROCEDURE FOR ReferralOutcome
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralOutcome" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralOutcome" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralOutcome" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate Permissions for MJ_BizApps_Referrals: Referral Outcomes */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralOutcome" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralOutcome" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralOutcome" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spUpdate SQL for MJ_BizApps_Referrals: Referral Outcomes */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Outcomes
-- Item: spUpdateReferralOutcome
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- UPDATE PROCEDURE FOR ReferralOutcome
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralOutcome" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralOutcome" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralOutcome" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralOutcome" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralOutcome" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralOutcome" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete SQL for MJ_BizApps_Referrals: Referral Outcomes */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Outcomes
-- Item: spDeleteReferralOutcome
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- DELETE PROCEDURE FOR ReferralOutcome
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralOutcome" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralOutcome" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralOutcome" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete Permissions for MJ_BizApps_Referrals: Referral Outcomes */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralOutcome" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralOutcome" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralOutcome" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Index for Foreign Keys for ReferralRequest */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Requests
-- Item: Index for Foreign Keys
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------;

/* Base View SQL for MJ_BizApps_Referrals: Referral Requests */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Requests
-- Item: vwReferralRequests
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- BASE VIEW FOR ENTITY:      MJ_BizApps_Referrals: Referral Requests
-----               SCHEMA:      __mj_BizAppsReferrals
-----               BASE TABLE:  ReferralRequest
-----               PRIMARY KEY: ID
------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralRequests" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralRequests" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralRequests" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwReferralRequests" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Base View Permissions SQL for MJ_BizApps_Referrals: Referral Requests */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Requests
-- Item: Permissions for vwReferralRequests
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralRequests" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralRequests" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralRequests" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwReferralRequests" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate SQL for MJ_BizApps_Referrals: Referral Requests */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Requests
-- Item: spCreateReferralRequest
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- CREATE PROCEDURE FOR ReferralRequest
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralRequest" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralRequest" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralRequest" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate Permissions for MJ_BizApps_Referrals: Referral Requests */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralRequest" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralRequest" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralRequest" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spUpdate SQL for MJ_BizApps_Referrals: Referral Requests */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Requests
-- Item: spUpdateReferralRequest
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- UPDATE PROCEDURE FOR ReferralRequest
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralRequest" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralRequest" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralRequest" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralRequest" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralRequest" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralRequest" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete SQL for MJ_BizApps_Referrals: Referral Requests */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Requests
-- Item: spDeleteReferralRequest
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- DELETE PROCEDURE FOR ReferralRequest
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralRequest" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralRequest" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralRequest" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spDelete Permissions for MJ_BizApps_Referrals: Referral Requests */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralRequest" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralRequest" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralRequest" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* Base View SQL for MJ_BizApps_Referrals: Referral Tiers */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Tiers
-- Item: vwReferralTiers
--
-- Refreshed to expose additive Wave 3 columns on ReferralTier.
-----------------------------------------------------------------;

DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralTiers" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralTiers" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE SELECT ON __mj_BizAppsReferrals."vwReferralTiers" FROM "cdp_UI"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwReferralTiers" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralTier" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralTier" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralTier" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spCreate Permissions for MJ_BizApps_Referrals: Referral Tiers */

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralTier" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralTier" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralTier" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* spUpdate SQL for MJ_BizApps_Referrals: Referral Tiers */
-----------------------------------------------------------------
-- SQL Code Generation
-- Entity: MJ_BizApps_Referrals: Referral Tiers
-- Item: spUpdateReferralTier
--
-- This was generated by the MemberJunction CodeGen tool.
-- This file should NOT be edited by hand.
-----------------------------------------------------------------

------------------------------------------------------------
----- UPDATE PROCEDURE FOR ReferralTier
------------------------------------------------------------;

DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralTier" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralTier" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralTier" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralTier" FROM "cdp_Developer"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN REVOKE EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralTier" FROM "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralTier" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
/* SQL text to insert 16 new entity field(s) */


-- ===================== Other =====================

-- =============================================================================
-- BizApps Referrals - Regenerate Wave 3 Procs, Views & EntityField Metadata
-- =============================================================================
-- Backfills missing EntityField, EntityUniqueKey, EntityFieldValue, and
-- EntityRelationship metadata left out by V202611151000, and regenerates
-- base views and CRUD stored procedures (including vwReferralTiers,
-- spCreateReferralTier, spUpdateReferralTier, and companion Wave 3 entities)
-- using MJ@next CodeGen templates.
-- =============================================================================
-- GENERATED BY MemberJunction CodeGen — DO NOT EDIT BY HAND
-- =============================================================================
/* SQL text to insert 36 new entity field(s) */

/* spUpdate Permissions for MJ_BizApps_Referrals: Conflict Check Parties */

/* spUpdate Permissions for MJ_BizApps_Referrals: Professional Availability Windows */

/* spUpdate Permissions for MJ_BizApps_Referrals: Professional Credentials */

/* spUpdate Permissions for MJ_BizApps_Referrals: Professional Jurisdictions */

/* spUpdate Permissions for MJ_BizApps_Referrals: Professional Practice Areas */

/* spUpdate Permissions for MJ_BizApps_Referrals: Professional Profiles */

/* spUpdate Permissions for MJ_BizApps_Referrals: Reciprocity Snapshots */

/* spUpdate Permissions for MJ_BizApps_Referrals: Referral Assignments */

/* spUpdate Permissions for MJ_BizApps_Referrals: Referral Escalations */

/* spUpdate Permissions for MJ_BizApps_Referrals: Referral Feedbacks */

/* spUpdate Permissions for MJ_BizApps_Referrals: Referral Outcomes */

/* spUpdate Permissions for MJ_BizApps_Referrals: Referral Requests */

/* spUpdate Permissions for MJ_BizApps_Referrals: Referral Tiers */
