-- ============================================================================
-- MemberJunction PostgreSQL Migration
-- BizApps Referrals - Wave 3: SLA Escalation, Outcomes & Readiness (v1.2.0)
-- Consolidated per Spec SS2.1 (exactly one migration per dialect): sections 8a-8d
-- below were folded in from the former v1.2.1 migration
-- (V202611152000__v1.2.1__Escalation_Lifecycle_And_Reciprocity_Fields.pg.sql),
-- which has been removed. Remediation Round 2 (Spec SS2.2/SS2.3) further
-- consolidated every two-step "add then widen" ALTER sequence into a single
-- final-shape statement, since no deployed database has applied this migration.
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS "pgcrypto";
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

CREATE SCHEMA IF NOT EXISTS __mj_BizAppsReferrals;
SET search_path TO __mj_BizAppsReferrals, public;
SET standard_conforming_strings = on;

-- -----------------------------------------------------------------------------
-- 1. Additive columns on "ReferralTier": escalation policy configuration
-- -----------------------------------------------------------------------------
ALTER TABLE __mj_BizAppsReferrals."ReferralTier"
    ADD COLUMN IF NOT EXISTS "EscalationWarningPercent" INT NOT NULL DEFAULT 75;
ALTER TABLE __mj_BizAppsReferrals."ReferralTier"
    ADD COLUMN IF NOT EXISTS "MaxEscalationLevel" INT NOT NULL DEFAULT 2;
ALTER TABLE __mj_BizAppsReferrals."ReferralTier"
    ADD COLUMN IF NOT EXISTS "UrgentSLAMultiplier" NUMERIC(4,2) NOT NULL DEFAULT 0.50;
-- "EscalationActionType" is intentionally kept nullable with NO CHECK constraint
-- (non-spec/optional per Spec SS2.2) so that pre-existing seed metadata
-- (metadata/referral-tiers/.referrals-tiers.json) using legacy values is never
-- rejected by a constraint violation.
ALTER TABLE __mj_BizAppsReferrals."ReferralTier"
    ADD COLUMN IF NOT EXISTS "EscalationActionType" VARCHAR(30) NULL;

DO $$ BEGIN
    IF EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'CK_ReferralTier_EscalationActionType') THEN
        ALTER TABLE __mj_BizAppsReferrals."ReferralTier" DROP CONSTRAINT "CK_ReferralTier_EscalationActionType";
    END IF;
    ALTER TABLE __mj_BizAppsReferrals."ReferralTier" ALTER COLUMN "EscalationActionType" DROP DEFAULT;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'CK_ReferralTier_EscalationWarningPercent') THEN
        ALTER TABLE __mj_BizAppsReferrals."ReferralTier" ADD CONSTRAINT "CK_ReferralTier_EscalationWarningPercent" CHECK ("EscalationWarningPercent" BETWEEN 1 AND 99);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'CK_ReferralTier_MaxEscalationLevel') THEN
        ALTER TABLE __mj_BizAppsReferrals."ReferralTier" ADD CONSTRAINT "CK_ReferralTier_MaxEscalationLevel" CHECK ("MaxEscalationLevel" BETWEEN 1 AND 3);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'CK_ReferralTier_UrgentSLAMultiplier') THEN
        ALTER TABLE __mj_BizAppsReferrals."ReferralTier" ADD CONSTRAINT "CK_ReferralTier_UrgentSLAMultiplier" CHECK ("UrgentSLAMultiplier" > 0 AND "UrgentSLAMultiplier" <= 1);
    END IF;
END $$;

-- -----------------------------------------------------------------------------
-- 2. Additive columns on "ReferralRequest": source attribution & escalation state
--    (Note: "CompletedAt" already exists on this table from the v1.0.x schema.)
-- -----------------------------------------------------------------------------
ALTER TABLE __mj_BizAppsReferrals."ReferralRequest"
    ADD COLUMN IF NOT EXISTS "SourceChannel" VARCHAR(30) NOT NULL DEFAULT 'SeekerIntake';
ALTER TABLE __mj_BizAppsReferrals."ReferralRequest"
    ADD COLUMN IF NOT EXISTS "ReferringProfessionalID" UUID NULL;
ALTER TABLE __mj_BizAppsReferrals."ReferralRequest"
    ADD COLUMN IF NOT EXISTS "EscalationLevel" INT NOT NULL DEFAULT 0;
ALTER TABLE __mj_BizAppsReferrals."ReferralRequest"
    ADD COLUMN IF NOT EXISTS "LastEscalatedAt" TIMESTAMPTZ NULL;

DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'FK_ReferralRequest_ReferringProfessional') THEN
        ALTER TABLE __mj_BizAppsReferrals."ReferralRequest"
            ADD CONSTRAINT "FK_ReferralRequest_ReferringProfessional" FOREIGN KEY ("ReferringProfessionalID")
                REFERENCES __mj_BizAppsReferrals."ProfessionalProfile" ("ID");
    END IF;
    IF EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'CK_ReferralRequest_SourceChannel') THEN
        ALTER TABLE __mj_BizAppsReferrals."ReferralRequest" DROP CONSTRAINT "CK_ReferralRequest_SourceChannel";
    END IF;
    ALTER TABLE __mj_BizAppsReferrals."ReferralRequest" ADD CONSTRAINT "CK_ReferralRequest_SourceChannel" CHECK ("SourceChannel" IN (
        'SeekerIntake', 'FinderWidget', 'ProReferral', 'Concierge', 'OperatorManual'
    ));
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'CK_ReferralRequest_EscalationLevel') THEN
        ALTER TABLE __mj_BizAppsReferrals."ReferralRequest" ADD CONSTRAINT "CK_ReferralRequest_EscalationLevel" CHECK ("EscalationLevel" >= 0);
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS "IX_ReferralRequest_ReferringProfessionalID"
    ON __mj_BizAppsReferrals."ReferralRequest" ("ReferringProfessionalID")
    WHERE "ReferringProfessionalID" IS NOT NULL;

-- -----------------------------------------------------------------------------
-- 3. Additive columns on "ReferralAssignment": lifecycle completion & SLA warning
-- -----------------------------------------------------------------------------
ALTER TABLE __mj_BizAppsReferrals."ReferralAssignment"
    ADD COLUMN IF NOT EXISTS "SLAWarningSentAt" TIMESTAMPTZ NULL;
ALTER TABLE __mj_BizAppsReferrals."ReferralAssignment"
    ADD COLUMN IF NOT EXISTS "ResponseHours" NUMERIC(8,2) NULL;
ALTER TABLE __mj_BizAppsReferrals."ReferralAssignment"
    ADD COLUMN IF NOT EXISTS "CompletedAt" TIMESTAMPTZ NULL;
ALTER TABLE __mj_BizAppsReferrals."ReferralAssignment"
    ADD COLUMN IF NOT EXISTS "AIRationaleJSON" TEXT NULL;

DO $$ BEGIN
    IF EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'CK_ReferralAssignment_Status') THEN
        ALTER TABLE __mj_BizAppsReferrals."ReferralAssignment" DROP CONSTRAINT "CK_ReferralAssignment_Status";
    END IF;
    ALTER TABLE __mj_BizAppsReferrals."ReferralAssignment" ADD CONSTRAINT "CK_ReferralAssignment_Status" CHECK ("Status" IN (
        'Queued', 'Offered', 'Accepted', 'InProgress', 'Completed', 'Declined', 'ConflictRejected', 'Expired', 'Withdrawn'
    ));
END $$;

-- -----------------------------------------------------------------------------
-- 4. Additive columns on "ProfessionalProfile": readiness & reciprocity
-- -----------------------------------------------------------------------------
ALTER TABLE __mj_BizAppsReferrals."ProfessionalProfile"
    ADD COLUMN IF NOT EXISTS "ReadinessScore" NUMERIC(5,2) NULL;
ALTER TABLE __mj_BizAppsReferrals."ProfessionalProfile"
    ADD COLUMN IF NOT EXISTS "ReciprocityIndex" NUMERIC(6,3) NULL;
ALTER TABLE __mj_BizAppsReferrals."ProfessionalProfile"
    ADD COLUMN IF NOT EXISTS "ReadinessComputedAt" TIMESTAMPTZ NULL;

DO $$ BEGIN
    IF EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'CK_ProfessionalProfile_ReadinessScore') THEN
        ALTER TABLE __mj_BizAppsReferrals."ProfessionalProfile" DROP CONSTRAINT "CK_ProfessionalProfile_ReadinessScore";
    END IF;
    ALTER TABLE __mj_BizAppsReferrals."ProfessionalProfile" ADD CONSTRAINT "CK_ProfessionalProfile_ReadinessScore" CHECK ("ReadinessScore" IS NULL OR "ReadinessScore" BETWEEN 0 AND 100);
    ALTER TABLE __mj_BizAppsReferrals."ProfessionalProfile" ALTER COLUMN "ReadinessScore" DROP DEFAULT;
    ALTER TABLE __mj_BizAppsReferrals."ProfessionalProfile" ALTER COLUMN "ReciprocityIndex" TYPE NUMERIC(6,3);
END $$;

-- -----------------------------------------------------------------------------
-- 5. New table: "ReferralEscalation" (final shape per Spec SS2.2/SS2.3)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS __mj_BizAppsReferrals."ReferralEscalation" (
    "ID" UUID NOT NULL DEFAULT gen_random_uuid(),
    "ReferralRequestID" UUID NOT NULL,
    "ReferralAssignmentID" UUID NULL,
    "EscalationLevel" INT NOT NULL DEFAULT 1,
    "TriggerType" VARCHAR(30) NOT NULL DEFAULT 'SLAWarning',
    "Status" VARCHAR(40) NOT NULL DEFAULT 'Open',
    "DedupKey" VARCHAR(200) NOT NULL,
    "RecommendedAction" VARCHAR(40) NULL,
    "NotifierKey" VARCHAR(50) NULL,
    "Notes" TEXT NULL,
    "RaisedAt" TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    "AcknowledgedAt" TIMESTAMPTZ NULL,
    "ResolvedAt" TIMESTAMPTZ NULL,
    "LinkedTaskID" UUID NULL,
    "AcknowledgedByPersonID" UUID NULL,
    "ResolvedByPersonID" UUID NULL,
    "ResolutionNotes" TEXT NULL,
    "AIRationaleJSON" TEXT NULL,
    "__mj_CreatedAt" TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    "__mj_UpdatedAt" TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT "PK_ReferralEscalation" PRIMARY KEY ("ID"),
    CONSTRAINT "UQ_ReferralEscalation_DedupKey" UNIQUE ("DedupKey"),
    CONSTRAINT "FK_ReferralEscalation_Request" FOREIGN KEY ("ReferralRequestID")
        REFERENCES __mj_BizAppsReferrals."ReferralRequest" ("ID"),
    CONSTRAINT "FK_ReferralEscalation_Assignment" FOREIGN KEY ("ReferralAssignmentID")
        REFERENCES __mj_BizAppsReferrals."ReferralAssignment" ("ID"),
    CONSTRAINT "FK_ReferralEscalation_AcknowledgedByPerson" FOREIGN KEY ("AcknowledgedByPersonID")
        REFERENCES __mj_BizAppsCommon."Person" ("ID"),
    CONSTRAINT "FK_ReferralEscalation_ResolvedByPerson" FOREIGN KEY ("ResolvedByPersonID")
        REFERENCES __mj_BizAppsCommon."Person" ("ID"),
    CONSTRAINT "CK_ReferralEscalation_EscalationLevel" CHECK ("EscalationLevel" BETWEEN 1 AND 3),
    CONSTRAINT "CK_ReferralEscalation_TriggerType" CHECK ("TriggerType" IN ('SLAWarning', 'SLABreach', 'CascadeExhausted', 'UrgentUnassigned', 'Manual', 'AIRecommended')),
    CONSTRAINT "CK_ReferralEscalation_Status" CHECK ("Status" IN ('Open', 'Acknowledged', 'Resolved', 'Dismissed')),
    CONSTRAINT "CK_ReferralEscalation_RecommendedAction" CHECK ("RecommendedAction" IS NULL OR "RecommendedAction" IN ('ReassignNextCandidate', 'ExpandPracticeArea', 'ExtendSLA', 'ContactSeeker', 'CloseAsExhausted'))
);

-- Defensive replay-safety: if "ReferralEscalation" already existed from an older
-- shape of this migration, backfill any columns it may be missing (CR-23: a
-- second run on a populated database must be a true no-op, never a DROP).
DO $$ BEGIN
    ALTER TABLE __mj_BizAppsReferrals."ReferralEscalation" ADD COLUMN IF NOT EXISTS "DedupKey" VARCHAR(200);
    ALTER TABLE __mj_BizAppsReferrals."ReferralEscalation" ADD COLUMN IF NOT EXISTS "RecommendedAction" VARCHAR(40);
    ALTER TABLE __mj_BizAppsReferrals."ReferralEscalation" ADD COLUMN IF NOT EXISTS "NotifierKey" VARCHAR(50);
    ALTER TABLE __mj_BizAppsReferrals."ReferralEscalation" ADD COLUMN IF NOT EXISTS "RaisedAt" TIMESTAMPTZ NOT NULL DEFAULT NOW();
    ALTER TABLE __mj_BizAppsReferrals."ReferralEscalation" ADD COLUMN IF NOT EXISTS "LinkedTaskID" UUID;
    ALTER TABLE __mj_BizAppsReferrals."ReferralEscalation" ADD COLUMN IF NOT EXISTS "AcknowledgedByPersonID" UUID;
    ALTER TABLE __mj_BizAppsReferrals."ReferralEscalation" ADD COLUMN IF NOT EXISTS "ResolvedByPersonID" UUID;
    ALTER TABLE __mj_BizAppsReferrals."ReferralEscalation" ADD COLUMN IF NOT EXISTS "ResolutionNotes" TEXT;
    ALTER TABLE __mj_BizAppsReferrals."ReferralEscalation" ADD COLUMN IF NOT EXISTS "AIRationaleJSON" TEXT;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'UQ_ReferralEscalation_DedupKey') THEN
        ALTER TABLE __mj_BizAppsReferrals."ReferralEscalation" ADD CONSTRAINT "UQ_ReferralEscalation_DedupKey" UNIQUE ("DedupKey");
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS "IX_ReferralEscalation_Request" ON __mj_BizAppsReferrals."ReferralEscalation" ("ReferralRequestID");
CREATE INDEX IF NOT EXISTS "IX_ReferralEscalation_Assignment" ON __mj_BizAppsReferrals."ReferralEscalation" ("ReferralAssignmentID");
CREATE INDEX IF NOT EXISTS "IX_ReferralEscalation_Status" ON __mj_BizAppsReferrals."ReferralEscalation" ("Status");

COMMENT ON TABLE __mj_BizAppsReferrals."ReferralEscalation" IS
    'SLA warning/breach escalation events raised against a ReferralRequest or ReferralAssignment.';

-- -----------------------------------------------------------------------------
-- 6. New table: "ReferralOutcome" (final shape per Spec SS2.2/SS2.3)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS __mj_BizAppsReferrals."ReferralOutcome" (
    "ID" UUID NOT NULL DEFAULT gen_random_uuid(),
    "ReferralRequestID" UUID NOT NULL,
    "ReferralAssignmentID" UUID NOT NULL,
    "ProfessionalProfileID" UUID NOT NULL,
    "OutcomeStatus" VARCHAR(60) NOT NULL DEFAULT 'Resolved',
    "EngagedAt" TIMESTAMPTZ NULL,
    "ClosedAt" TIMESTAMPTZ NULL,
    "EstimatedFeeAmount" NUMERIC(12,2) NULL,
    "ReportedFeeAmount" NUMERIC(12,2) NULL,
    "CurrencyCode" VARCHAR(3) NOT NULL DEFAULT 'USD',
    "ReportedByType" VARCHAR(20) NULL,
    "ReportedAt" TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    "AttributionNotes" TEXT NULL,
    "__mj_CreatedAt" TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    "__mj_UpdatedAt" TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT "PK_ReferralOutcome" PRIMARY KEY ("ID"),
    CONSTRAINT "UQ_ReferralOutcome_ReferralRequest" UNIQUE ("ReferralRequestID"),
    CONSTRAINT "FK_ReferralOutcome_Request" FOREIGN KEY ("ReferralRequestID")
        REFERENCES __mj_BizAppsReferrals."ReferralRequest" ("ID"),
    CONSTRAINT "FK_ReferralOutcome_Assignment" FOREIGN KEY ("ReferralAssignmentID")
        REFERENCES __mj_BizAppsReferrals."ReferralAssignment" ("ID"),
    CONSTRAINT "FK_ReferralOutcome_Profile" FOREIGN KEY ("ProfessionalProfileID")
        REFERENCES __mj_BizAppsReferrals."ProfessionalProfile" ("ID"),
    CONSTRAINT "CK_ReferralOutcome_OutcomeStatus" CHECK ("OutcomeStatus" IN ('Engaged', 'Resolved', 'Withdrawn', 'NoEngagement', 'Lost')),
    CONSTRAINT "CK_ReferralOutcome_EstimatedFeeAmount" CHECK ("EstimatedFeeAmount" IS NULL OR "EstimatedFeeAmount" >= 0),
    CONSTRAINT "CK_ReferralOutcome_ReportedFeeAmount" CHECK ("ReportedFeeAmount" IS NULL OR "ReportedFeeAmount" >= 0),
    CONSTRAINT "CK_ReferralOutcome_ReportedByType" CHECK ("ReportedByType" IS NULL OR "ReportedByType" IN ('Professional', 'Operator', 'Seeker')),
    CONSTRAINT "CK_ReferralOutcome_Dates" CHECK ("ClosedAt" IS NULL OR "EngagedAt" IS NULL OR "ClosedAt" >= "EngagedAt")
);

-- Defensive replay-safety (CR-23): backfill any columns a pre-existing
-- "ReferralOutcome" table from an older migration shape may be missing.
DO $$ BEGIN
    ALTER TABLE __mj_BizAppsReferrals."ReferralOutcome" ADD COLUMN IF NOT EXISTS "EngagedAt" TIMESTAMPTZ;
    ALTER TABLE __mj_BizAppsReferrals."ReferralOutcome" ADD COLUMN IF NOT EXISTS "ClosedAt" TIMESTAMPTZ;
    ALTER TABLE __mj_BizAppsReferrals."ReferralOutcome" ADD COLUMN IF NOT EXISTS "EstimatedFeeAmount" NUMERIC(12,2);
    ALTER TABLE __mj_BizAppsReferrals."ReferralOutcome" ADD COLUMN IF NOT EXISTS "ReportedFeeAmount" NUMERIC(12,2);
    ALTER TABLE __mj_BizAppsReferrals."ReferralOutcome" ADD COLUMN IF NOT EXISTS "CurrencyCode" VARCHAR(3) NOT NULL DEFAULT 'USD';
    ALTER TABLE __mj_BizAppsReferrals."ReferralOutcome" ADD COLUMN IF NOT EXISTS "ReportedByType" VARCHAR(20);
    ALTER TABLE __mj_BizAppsReferrals."ReferralOutcome" ADD COLUMN IF NOT EXISTS "ReportedAt" TIMESTAMPTZ NOT NULL DEFAULT NOW();
    ALTER TABLE __mj_BizAppsReferrals."ReferralOutcome" ADD COLUMN IF NOT EXISTS "AttributionNotes" TEXT;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'UQ_ReferralOutcome_ReferralRequest') THEN
        ALTER TABLE __mj_BizAppsReferrals."ReferralOutcome" ADD CONSTRAINT "UQ_ReferralOutcome_ReferralRequest" UNIQUE ("ReferralRequestID");
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS "IX_ReferralOutcome_Request" ON __mj_BizAppsReferrals."ReferralOutcome" ("ReferralRequestID");
CREATE INDEX IF NOT EXISTS "IX_ReferralOutcome_Profile" ON __mj_BizAppsReferrals."ReferralOutcome" ("ProfessionalProfileID");

COMMENT ON TABLE __mj_BizAppsReferrals."ReferralOutcome" IS
    'Terminal outcome recorded when a ReferralAssignment is marked complete.';

-- -----------------------------------------------------------------------------
-- 7. New table: "ProfessionalAvailabilityWindow" (final shape per Spec SS2.2/SS2.3)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS __mj_BizAppsReferrals."ProfessionalAvailabilityWindow" (
    "ID" UUID NOT NULL DEFAULT gen_random_uuid(),
    "ProfessionalProfileID" UUID NOT NULL,
    "WindowType" VARCHAR(40) NOT NULL DEFAULT 'Paused',
    "StartsAt" TIMESTAMPTZ NOT NULL,
    "EndsAt" TIMESTAMPTZ NOT NULL,
    "CapacityOverride" INT NULL,
    "Reason" VARCHAR(500) NULL,
    "IsActive" BOOLEAN NOT NULL DEFAULT TRUE,
    "__mj_CreatedAt" TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    "__mj_UpdatedAt" TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT "PK_ProfessionalAvailabilityWindow" PRIMARY KEY ("ID"),
    CONSTRAINT "FK_ProfessionalAvailabilityWindow_Profile" FOREIGN KEY ("ProfessionalProfileID")
        REFERENCES __mj_BizAppsReferrals."ProfessionalProfile" ("ID"),
    CONSTRAINT "CK_ProfessionalAvailabilityWindow_WindowType" CHECK ("WindowType" IN ('OnLeave', 'Paused', 'ReducedCapacity')),
    CONSTRAINT "CK_ProfessionalAvailabilityWindow_CapacityOverride" CHECK ("CapacityOverride" IS NULL OR "CapacityOverride" >= 0),
    CONSTRAINT "CK_ProfessionalAvailabilityWindow_Dates" CHECK ("EndsAt" > "StartsAt")
);

-- Defensive replay-safety (CR-23): backfill any columns a pre-existing
-- "ProfessionalAvailabilityWindow" table from an older migration shape may be
-- missing. Added nullable here (rather than NOT NULL) so this path never
-- fails against a populated table; the CHECK/NOT NULL constraints above apply
-- to rows inserted after this migration reaches its final shape.
DO $$ BEGIN
    ALTER TABLE __mj_BizAppsReferrals."ProfessionalAvailabilityWindow" ADD COLUMN IF NOT EXISTS "StartsAt" TIMESTAMPTZ;
    ALTER TABLE __mj_BizAppsReferrals."ProfessionalAvailabilityWindow" ADD COLUMN IF NOT EXISTS "EndsAt" TIMESTAMPTZ;
    ALTER TABLE __mj_BizAppsReferrals."ProfessionalAvailabilityWindow" ADD COLUMN IF NOT EXISTS "CapacityOverride" INT;
    ALTER TABLE __mj_BizAppsReferrals."ProfessionalAvailabilityWindow" ADD COLUMN IF NOT EXISTS "Reason" VARCHAR(500);
    ALTER TABLE __mj_BizAppsReferrals."ProfessionalAvailabilityWindow" ADD COLUMN IF NOT EXISTS "IsActive" BOOLEAN NOT NULL DEFAULT TRUE;
END $$;

CREATE INDEX IF NOT EXISTS "IX_ProfessionalAvailabilityWindow_Profile" ON __mj_BizAppsReferrals."ProfessionalAvailabilityWindow" ("ProfessionalProfileID");

COMMENT ON TABLE __mj_BizAppsReferrals."ProfessionalAvailabilityWindow" IS
    'OnLeave, Paused, or ReducedCapacity availability windows for a ProfessionalProfile.';

-- -----------------------------------------------------------------------------
-- 8. New table: "ReciprocitySnapshot" (final shape per Spec SS2.2/SS2.3)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS __mj_BizAppsReferrals."ReciprocitySnapshot" (
    "ID" UUID NOT NULL DEFAULT gen_random_uuid(),
    "ProfessionalProfileID" UUID NOT NULL,
    "ComputedAt" TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    "PeriodStart" DATE NOT NULL,
    "PeriodEnd" DATE NOT NULL,
    "ReferralsSent" INT NOT NULL DEFAULT 0,
    "ReferralsReceived" INT NOT NULL DEFAULT 0,
    "ReferralsAccepted" INT NOT NULL DEFAULT 0,
    "ReferralsResolved" INT NOT NULL DEFAULT 0,
    "SLABreachCount" INT NOT NULL DEFAULT 0,
    "AcceptanceRate" NUMERIC(5,4) NOT NULL DEFAULT 0,
    "MedianResponseHours" NUMERIC(8,2) NULL,
    "ReciprocityIndex" NUMERIC(6,3) NOT NULL DEFAULT 0,
    "AttributedFeeTotal" NUMERIC(14,2) NOT NULL DEFAULT 0,
    "__mj_CreatedAt" TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    "__mj_UpdatedAt" TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT "PK_ReciprocitySnapshot" PRIMARY KEY ("ID"),
    CONSTRAINT "UQ_ReciprocitySnapshot_Period" UNIQUE ("ProfessionalProfileID", "PeriodStart", "PeriodEnd"),
    CONSTRAINT "FK_ReciprocitySnapshot_Profile" FOREIGN KEY ("ProfessionalProfileID")
        REFERENCES __mj_BizAppsReferrals."ProfessionalProfile" ("ID"),
    CONSTRAINT "CK_ReciprocitySnapshot_ReferralsSent" CHECK ("ReferralsSent" >= 0),
    CONSTRAINT "CK_ReciprocitySnapshot_ReferralsReceived" CHECK ("ReferralsReceived" >= 0)
);

-- Defensive replay-safety (CR-23): backfill any columns a pre-existing
-- "ReciprocitySnapshot" table from an older migration shape may be missing.
DO $$ BEGIN
    ALTER TABLE __mj_BizAppsReferrals."ReciprocitySnapshot" ADD COLUMN IF NOT EXISTS "ComputedAt" TIMESTAMPTZ NOT NULL DEFAULT NOW();
    ALTER TABLE __mj_BizAppsReferrals."ReciprocitySnapshot" ADD COLUMN IF NOT EXISTS "PeriodStart" DATE;
    ALTER TABLE __mj_BizAppsReferrals."ReciprocitySnapshot" ADD COLUMN IF NOT EXISTS "PeriodEnd" DATE;
    ALTER TABLE __mj_BizAppsReferrals."ReciprocitySnapshot" ADD COLUMN IF NOT EXISTS "ReferralsSent" INT NOT NULL DEFAULT 0;
    ALTER TABLE __mj_BizAppsReferrals."ReciprocitySnapshot" ADD COLUMN IF NOT EXISTS "ReferralsReceived" INT NOT NULL DEFAULT 0;
    ALTER TABLE __mj_BizAppsReferrals."ReciprocitySnapshot" ADD COLUMN IF NOT EXISTS "ReferralsAccepted" INT NOT NULL DEFAULT 0;
    ALTER TABLE __mj_BizAppsReferrals."ReciprocitySnapshot" ADD COLUMN IF NOT EXISTS "ReferralsResolved" INT NOT NULL DEFAULT 0;
    ALTER TABLE __mj_BizAppsReferrals."ReciprocitySnapshot" ADD COLUMN IF NOT EXISTS "SLABreachCount" INT NOT NULL DEFAULT 0;
    ALTER TABLE __mj_BizAppsReferrals."ReciprocitySnapshot" ADD COLUMN IF NOT EXISTS "AcceptanceRate" NUMERIC(5,4) NOT NULL DEFAULT 0;
    ALTER TABLE __mj_BizAppsReferrals."ReciprocitySnapshot" ADD COLUMN IF NOT EXISTS "MedianResponseHours" NUMERIC(8,2);
    ALTER TABLE __mj_BizAppsReferrals."ReciprocitySnapshot" ADD COLUMN IF NOT EXISTS "ReciprocityIndex" NUMERIC(6,3) NOT NULL DEFAULT 0;
    ALTER TABLE __mj_BizAppsReferrals."ReciprocitySnapshot" ADD COLUMN IF NOT EXISTS "AttributedFeeTotal" NUMERIC(14,2) NOT NULL DEFAULT 0;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'UQ_ReciprocitySnapshot_Period') THEN
        ALTER TABLE __mj_BizAppsReferrals."ReciprocitySnapshot" ADD CONSTRAINT "UQ_ReciprocitySnapshot_Period" UNIQUE ("ProfessionalProfileID", "PeriodStart", "PeriodEnd");
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS "IX_ReciprocitySnapshot_Profile_Period" ON __mj_BizAppsReferrals."ReciprocitySnapshot" ("ProfessionalProfileID", "PeriodStart", "PeriodEnd");

COMMENT ON TABLE __mj_BizAppsReferrals."ReciprocitySnapshot" IS
    'Periodic snapshot of a ProfessionalProfile referral give/receive balance used to compute ReciprocityIndex.';

-- -----------------------------------------------------------------------------
-- 9. Base views & CRUD functions for the 4 new Wave 3 Slice 1 tables
--    (Hand-authored to mirror the exact MJ CodeGen PostgreSQL output pattern,
--    consistent with the Wave 2 "ProfessionalCredential" precedent in this file.)
-- -----------------------------------------------------------------------------

CREATE OR REPLACE VIEW __mj_BizAppsReferrals."vwReferralEscalations" AS
SELECT c.* FROM __mj_BizAppsReferrals."ReferralEscalation" AS c;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwReferralEscalations" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spCreateReferralEscalation"(
    IN p_ID UUID DEFAULT NULL,
    IN p_ReferralRequestID UUID DEFAULT NULL,
    IN p_ReferralAssignmentID UUID DEFAULT NULL,
    IN p_EscalationLevel INT DEFAULT NULL,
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
    v_new_id UUID;
BEGIN
    v_new_id := COALESCE(p_ID, gen_random_uuid());
    INSERT INTO __mj_BizAppsReferrals."ReferralEscalation" (
        "ID", "ReferralRequestID", "ReferralAssignmentID", "EscalationLevel", "TriggerType",
        "Status", "DedupKey", "RecommendedAction", "NotifierKey", "Notes", "RaisedAt",
        "AcknowledgedAt", "ResolvedAt", "LinkedTaskID", "AcknowledgedByPersonID",
        "ResolvedByPersonID", "ResolutionNotes", "AIRationaleJSON"
    ) VALUES (
        v_new_id,
        p_ReferralRequestID,
        p_ReferralAssignmentID,
        COALESCE(p_EscalationLevel, 1),
        COALESCE(p_TriggerType, 'SLAWarning'),
        COALESCE(p_Status, 'Open'),
        p_DedupKey,
        CASE WHEN p_RecommendedAction_Clear THEN NULL ELSE p_RecommendedAction END,
        CASE WHEN p_NotifierKey_Clear THEN NULL ELSE p_NotifierKey END,
        CASE WHEN p_Notes_Clear THEN NULL ELSE p_Notes END,
        COALESCE(p_RaisedAt, NOW()),
        CASE WHEN p_AcknowledgedAt_Clear THEN NULL ELSE p_AcknowledgedAt END,
        CASE WHEN p_ResolvedAt_Clear THEN NULL ELSE p_ResolvedAt END,
        CASE WHEN p_LinkedTaskID_Clear THEN NULL ELSE p_LinkedTaskID END,
        CASE WHEN p_AcknowledgedByPersonID_Clear THEN NULL ELSE p_AcknowledgedByPersonID END,
        CASE WHEN p_ResolvedByPersonID_Clear THEN NULL ELSE p_ResolvedByPersonID END,
        CASE WHEN p_ResolutionNotes_Clear THEN NULL ELSE p_ResolutionNotes END,
        CASE WHEN p_AIRationaleJSON_Clear THEN NULL ELSE p_AIRationaleJSON END
    );
    RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralEscalations" WHERE "ID" = v_new_id;
END;
$$ LANGUAGE plpgsql;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralEscalation" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spUpdateReferralEscalation"(
    IN p_ID UUID,
    IN p_ReferralRequestID UUID DEFAULT NULL,
    IN p_ReferralAssignmentID_Clear BOOLEAN DEFAULT FALSE,
    IN p_ReferralAssignmentID UUID DEFAULT NULL,
    IN p_EscalationLevel INT DEFAULT NULL,
    IN p_TriggerType VARCHAR(30) DEFAULT NULL,
    IN p_Status VARCHAR(40) DEFAULT NULL,
    IN p_DedupKey VARCHAR(200) DEFAULT NULL,
    IN p_RecommendedAction_Clear BOOLEAN DEFAULT FALSE,
    IN p_RecommendedAction VARCHAR(40) DEFAULT NULL,
    IN p_NotifierKey_Clear BOOLEAN DEFAULT FALSE,
    IN p_NotifierKey VARCHAR(50) DEFAULT NULL,
    IN p_Notes_Clear BOOLEAN DEFAULT FALSE,
    IN p_Notes TEXT DEFAULT NULL,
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
    UPDATE __mj_BizAppsReferrals."ReferralEscalation" SET
        "ReferralRequestID" = COALESCE(p_ReferralRequestID, "ReferralRequestID"),
        "ReferralAssignmentID" = CASE WHEN p_ReferralAssignmentID_Clear THEN NULL ELSE COALESCE(p_ReferralAssignmentID, "ReferralAssignmentID") END,
        "EscalationLevel" = COALESCE(p_EscalationLevel, "EscalationLevel"),
        "TriggerType" = COALESCE(p_TriggerType, "TriggerType"),
        "Status" = COALESCE(p_Status, "Status"),
        "DedupKey" = COALESCE(p_DedupKey, "DedupKey"),
        "RecommendedAction" = CASE WHEN p_RecommendedAction_Clear THEN NULL ELSE COALESCE(p_RecommendedAction, "RecommendedAction") END,
        "NotifierKey" = CASE WHEN p_NotifierKey_Clear THEN NULL ELSE COALESCE(p_NotifierKey, "NotifierKey") END,
        "Notes" = CASE WHEN p_Notes_Clear THEN NULL ELSE COALESCE(p_Notes, "Notes") END,
        "AcknowledgedAt" = CASE WHEN p_AcknowledgedAt_Clear THEN NULL ELSE COALESCE(p_AcknowledgedAt, "AcknowledgedAt") END,
        "ResolvedAt" = CASE WHEN p_ResolvedAt_Clear THEN NULL ELSE COALESCE(p_ResolvedAt, "ResolvedAt") END,
        "LinkedTaskID" = CASE WHEN p_LinkedTaskID_Clear THEN NULL ELSE COALESCE(p_LinkedTaskID, "LinkedTaskID") END,
        "AcknowledgedByPersonID" = CASE WHEN p_AcknowledgedByPersonID_Clear THEN NULL ELSE COALESCE(p_AcknowledgedByPersonID, "AcknowledgedByPersonID") END,
        "ResolvedByPersonID" = CASE WHEN p_ResolvedByPersonID_Clear THEN NULL ELSE COALESCE(p_ResolvedByPersonID, "ResolvedByPersonID") END,
        "ResolutionNotes" = CASE WHEN p_ResolutionNotes_Clear THEN NULL ELSE COALESCE(p_ResolutionNotes, "ResolutionNotes") END,
        "AIRationaleJSON" = CASE WHEN p_AIRationaleJSON_Clear THEN NULL ELSE COALESCE(p_AIRationaleJSON, "AIRationaleJSON") END,
        "__mj_UpdatedAt" = NOW()
    WHERE "ID" = p_ID;
    RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralEscalations" WHERE "ID" = p_ID;
END;
$$ LANGUAGE plpgsql;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralEscalation" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spDeleteReferralEscalation"(IN p_ID UUID)
RETURNS TABLE("ID" UUID) AS
$$
BEGIN
    DELETE FROM __mj_BizAppsReferrals."ReferralEscalation" WHERE "ID" = p_ID;
    IF FOUND THEN
        RETURN QUERY SELECT p_ID;
    END IF;
END;
$$ LANGUAGE plpgsql;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralEscalation" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;


CREATE OR REPLACE VIEW __mj_BizAppsReferrals."vwReferralOutcomes" AS
SELECT c.* FROM __mj_BizAppsReferrals."ReferralOutcome" AS c;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwReferralOutcomes" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;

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
DECLARE
    v_new_id UUID;
BEGIN
    v_new_id := COALESCE(p_ID, gen_random_uuid());
    INSERT INTO __mj_BizAppsReferrals."ReferralOutcome" (
        "ID", "ReferralRequestID", "ReferralAssignmentID", "ProfessionalProfileID",
        "OutcomeStatus", "EngagedAt", "ClosedAt", "EstimatedFeeAmount", "ReportedFeeAmount",
        "CurrencyCode", "ReportedByType", "ReportedAt", "AttributionNotes"
    ) VALUES (
        v_new_id,
        p_ReferralRequestID,
        p_ReferralAssignmentID,
        p_ProfessionalProfileID,
        COALESCE(p_OutcomeStatus, 'Resolved'),
        CASE WHEN p_EngagedAt_Clear THEN NULL ELSE p_EngagedAt END,
        CASE WHEN p_ClosedAt_Clear THEN NULL ELSE p_ClosedAt END,
        CASE WHEN p_EstimatedFeeAmount_Clear THEN NULL ELSE p_EstimatedFeeAmount END,
        CASE WHEN p_ReportedFeeAmount_Clear THEN NULL ELSE p_ReportedFeeAmount END,
        COALESCE(p_CurrencyCode, 'USD'),
        CASE WHEN p_ReportedByType_Clear THEN NULL ELSE p_ReportedByType END,
        COALESCE(p_ReportedAt, NOW()),
        CASE WHEN p_AttributionNotes_Clear THEN NULL ELSE p_AttributionNotes END
    );
    RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralOutcomes" WHERE "ID" = v_new_id;
END;
$$ LANGUAGE plpgsql;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralOutcome" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;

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
    IN p_AttributionNotes_Clear BOOLEAN DEFAULT FALSE,
    IN p_AttributionNotes TEXT DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwReferralOutcomes" AS
$$
BEGIN
    UPDATE __mj_BizAppsReferrals."ReferralOutcome" SET
        "ReferralRequestID" = COALESCE(p_ReferralRequestID, "ReferralRequestID"),
        "ReferralAssignmentID" = COALESCE(p_ReferralAssignmentID, "ReferralAssignmentID"),
        "ProfessionalProfileID" = COALESCE(p_ProfessionalProfileID, "ProfessionalProfileID"),
        "OutcomeStatus" = COALESCE(p_OutcomeStatus, "OutcomeStatus"),
        "EngagedAt" = CASE WHEN p_EngagedAt_Clear THEN NULL ELSE COALESCE(p_EngagedAt, "EngagedAt") END,
        "ClosedAt" = CASE WHEN p_ClosedAt_Clear THEN NULL ELSE COALESCE(p_ClosedAt, "ClosedAt") END,
        "EstimatedFeeAmount" = CASE WHEN p_EstimatedFeeAmount_Clear THEN NULL ELSE COALESCE(p_EstimatedFeeAmount, "EstimatedFeeAmount") END,
        "ReportedFeeAmount" = CASE WHEN p_ReportedFeeAmount_Clear THEN NULL ELSE COALESCE(p_ReportedFeeAmount, "ReportedFeeAmount") END,
        "CurrencyCode" = COALESCE(p_CurrencyCode, "CurrencyCode"),
        "ReportedByType" = CASE WHEN p_ReportedByType_Clear THEN NULL ELSE COALESCE(p_ReportedByType, "ReportedByType") END,
        "AttributionNotes" = CASE WHEN p_AttributionNotes_Clear THEN NULL ELSE COALESCE(p_AttributionNotes, "AttributionNotes") END,
        "__mj_UpdatedAt" = NOW()
    WHERE "ID" = p_ID;
    RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReferralOutcomes" WHERE "ID" = p_ID;
END;
$$ LANGUAGE plpgsql;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralOutcome" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spDeleteReferralOutcome"(IN p_ID UUID)
RETURNS TABLE("ID" UUID) AS
$$
BEGIN
    DELETE FROM __mj_BizAppsReferrals."ReferralOutcome" WHERE "ID" = p_ID;
    IF FOUND THEN
        RETURN QUERY SELECT p_ID;
    END IF;
END;
$$ LANGUAGE plpgsql;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralOutcome" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;


CREATE OR REPLACE VIEW __mj_BizAppsReferrals."vwProfessionalAvailabilityWindows" AS
SELECT c.* FROM __mj_BizAppsReferrals."ProfessionalAvailabilityWindow" AS c;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwProfessionalAvailabilityWindows" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spCreateProfessionalAvailabilityWindow"(
    IN p_ID UUID DEFAULT NULL,
    IN p_ProfessionalProfileID UUID DEFAULT NULL,
    IN p_WindowType VARCHAR(40) DEFAULT NULL,
    IN p_StartsAt TIMESTAMPTZ DEFAULT NULL,
    IN p_EndsAt TIMESTAMPTZ DEFAULT NULL,
    IN p_CapacityOverride_Clear BOOLEAN DEFAULT FALSE,
    IN p_CapacityOverride INT DEFAULT NULL,
    IN p_Reason_Clear BOOLEAN DEFAULT FALSE,
    IN p_Reason VARCHAR(500) DEFAULT NULL,
    IN p_IsActive BOOLEAN DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwProfessionalAvailabilityWindows" AS
$$
DECLARE
    v_new_id UUID;
BEGIN
    v_new_id := COALESCE(p_ID, gen_random_uuid());
    INSERT INTO __mj_BizAppsReferrals."ProfessionalAvailabilityWindow" (
        "ID", "ProfessionalProfileID", "WindowType", "StartsAt", "EndsAt",
        "CapacityOverride", "Reason", "IsActive"
    ) VALUES (
        v_new_id,
        p_ProfessionalProfileID,
        COALESCE(p_WindowType, 'Paused'),
        p_StartsAt,
        p_EndsAt,
        CASE WHEN p_CapacityOverride_Clear THEN NULL ELSE p_CapacityOverride END,
        CASE WHEN p_Reason_Clear THEN NULL ELSE p_Reason END,
        COALESCE(p_IsActive, TRUE)
    );
    RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwProfessionalAvailabilityWindows" WHERE "ID" = v_new_id;
END;
$$ LANGUAGE plpgsql;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalAvailabilityWindow" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalAvailabilityWindow"(
    IN p_ID UUID,
    IN p_ProfessionalProfileID UUID DEFAULT NULL,
    IN p_WindowType VARCHAR(40) DEFAULT NULL,
    IN p_StartsAt TIMESTAMPTZ DEFAULT NULL,
    IN p_EndsAt TIMESTAMPTZ DEFAULT NULL,
    IN p_CapacityOverride_Clear BOOLEAN DEFAULT FALSE,
    IN p_CapacityOverride INT DEFAULT NULL,
    IN p_Reason_Clear BOOLEAN DEFAULT FALSE,
    IN p_Reason VARCHAR(500) DEFAULT NULL,
    IN p_IsActive BOOLEAN DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwProfessionalAvailabilityWindows" AS
$$
BEGIN
    UPDATE __mj_BizAppsReferrals."ProfessionalAvailabilityWindow" SET
        "ProfessionalProfileID" = COALESCE(p_ProfessionalProfileID, "ProfessionalProfileID"),
        "WindowType" = COALESCE(p_WindowType, "WindowType"),
        "StartsAt" = COALESCE(p_StartsAt, "StartsAt"),
        "EndsAt" = COALESCE(p_EndsAt, "EndsAt"),
        "CapacityOverride" = CASE WHEN p_CapacityOverride_Clear THEN NULL ELSE COALESCE(p_CapacityOverride, "CapacityOverride") END,
        "Reason" = CASE WHEN p_Reason_Clear THEN NULL ELSE COALESCE(p_Reason, "Reason") END,
        "IsActive" = COALESCE(p_IsActive, "IsActive"),
        "__mj_UpdatedAt" = NOW()
    WHERE "ID" = p_ID;
    RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwProfessionalAvailabilityWindows" WHERE "ID" = p_ID;
END;
$$ LANGUAGE plpgsql;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalAvailabilityWindow" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalAvailabilityWindow"(IN p_ID UUID)
RETURNS TABLE("ID" UUID) AS
$$
BEGIN
    DELETE FROM __mj_BizAppsReferrals."ProfessionalAvailabilityWindow" WHERE "ID" = p_ID;
    IF FOUND THEN
        RETURN QUERY SELECT p_ID;
    END IF;
END;
$$ LANGUAGE plpgsql;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalAvailabilityWindow" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;


CREATE OR REPLACE VIEW __mj_BizAppsReferrals."vwReciprocitySnapshots" AS
SELECT c.* FROM __mj_BizAppsReferrals."ReciprocitySnapshot" AS c;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwReciprocitySnapshots" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spCreateReciprocitySnapshot"(
    IN p_ID UUID DEFAULT NULL,
    IN p_ProfessionalProfileID UUID DEFAULT NULL,
    IN p_ComputedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_PeriodStart DATE DEFAULT NULL,
    IN p_PeriodEnd DATE DEFAULT NULL,
    IN p_ReferralsSent INT DEFAULT NULL,
    IN p_ReferralsReceived INT DEFAULT NULL,
    IN p_ReferralsAccepted INT DEFAULT NULL,
    IN p_ReferralsResolved INT DEFAULT NULL,
    IN p_SLABreachCount INT DEFAULT NULL,
    IN p_AcceptanceRate NUMERIC(5,4) DEFAULT NULL,
    IN p_MedianResponseHours_Clear BOOLEAN DEFAULT FALSE,
    IN p_MedianResponseHours NUMERIC(8,2) DEFAULT NULL,
    IN p_ReciprocityIndex NUMERIC(6,3) DEFAULT NULL,
    IN p_AttributedFeeTotal NUMERIC(14,2) DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwReciprocitySnapshots" AS
$$
DECLARE
    v_new_id UUID;
BEGIN
    v_new_id := COALESCE(p_ID, gen_random_uuid());
    INSERT INTO __mj_BizAppsReferrals."ReciprocitySnapshot" (
        "ID", "ProfessionalProfileID", "ComputedAt", "PeriodStart", "PeriodEnd",
        "ReferralsSent", "ReferralsReceived", "ReferralsAccepted", "ReferralsResolved",
        "SLABreachCount", "AcceptanceRate", "MedianResponseHours", "ReciprocityIndex", "AttributedFeeTotal"
    ) VALUES (
        v_new_id,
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
        CASE WHEN p_MedianResponseHours_Clear THEN NULL ELSE p_MedianResponseHours END,
        COALESCE(p_ReciprocityIndex, 0),
        COALESCE(p_AttributedFeeTotal, 0)
    );
    RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReciprocitySnapshots" WHERE "ID" = v_new_id;
END;
$$ LANGUAGE plpgsql;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReciprocitySnapshot" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spUpdateReciprocitySnapshot"(
    IN p_ID UUID,
    IN p_ProfessionalProfileID UUID DEFAULT NULL,
    IN p_ComputedAt TIMESTAMPTZ DEFAULT NULL,
    IN p_PeriodStart DATE DEFAULT NULL,
    IN p_PeriodEnd DATE DEFAULT NULL,
    IN p_ReferralsSent INT DEFAULT NULL,
    IN p_ReferralsReceived INT DEFAULT NULL,
    IN p_ReferralsAccepted INT DEFAULT NULL,
    IN p_ReferralsResolved INT DEFAULT NULL,
    IN p_SLABreachCount INT DEFAULT NULL,
    IN p_AcceptanceRate NUMERIC(5,4) DEFAULT NULL,
    IN p_MedianResponseHours_Clear BOOLEAN DEFAULT FALSE,
    IN p_MedianResponseHours NUMERIC(8,2) DEFAULT NULL,
    IN p_ReciprocityIndex NUMERIC(6,3) DEFAULT NULL,
    IN p_AttributedFeeTotal NUMERIC(14,2) DEFAULT NULL
)
RETURNS SETOF __mj_BizAppsReferrals."vwReciprocitySnapshots" AS
$$
BEGIN
    UPDATE __mj_BizAppsReferrals."ReciprocitySnapshot" SET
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
        "MedianResponseHours" = CASE WHEN p_MedianResponseHours_Clear THEN NULL ELSE COALESCE(p_MedianResponseHours, "MedianResponseHours") END,
        "ReciprocityIndex" = COALESCE(p_ReciprocityIndex, "ReciprocityIndex"),
        "AttributedFeeTotal" = COALESCE(p_AttributedFeeTotal, "AttributedFeeTotal"),
        "__mj_UpdatedAt" = NOW()
    WHERE "ID" = p_ID;
    RETURN QUERY SELECT * FROM __mj_BizAppsReferrals."vwReciprocitySnapshots" WHERE "ID" = p_ID;
END;
$$ LANGUAGE plpgsql;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReciprocitySnapshot" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;

CREATE OR REPLACE FUNCTION __mj_BizAppsReferrals."spDeleteReciprocitySnapshot"(IN p_ID UUID)
RETURNS TABLE("ID" UUID) AS
$$
BEGIN
    DELETE FROM __mj_BizAppsReferrals."ReciprocitySnapshot" WHERE "ID" = p_ID;
    IF FOUND THEN
        RETURN QUERY SELECT p_ID;
    END IF;
END;
$$ LANGUAGE plpgsql;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReciprocitySnapshot" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;


-- ===================== Data (INSERT/UPDATE/DELETE) =====================

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."Entity" WHERE "ID" = 'A3000001-1111-4111-8111-000000000001'
    ) THEN
        INSERT INTO ${mjSchema}."Entity" (
        "ID",
        "Name",
        "DisplayName",
        "Description",
        "NameSuffix",
        "BaseTable",
        "BaseView",
        "SchemaName",
        "IncludeInAPI",
        "AllowUserSearchAPI",
        "AllowCaching",
        "TrackRecordChanges",
        "AuditRecordAccess",
        "AuditViewRuns",
        "AllowAllRowsAPI",
        "AllowCreateAPI",
        "AllowUpdateAPI",
        "AllowDeleteAPI",
        "UserViewMaxRows"
        , "__mj_CreatedAt"
        , "__mj_UpdatedAt"
        )
        VALUES (
        'A3000001-1111-4111-8111-000000000001',
        'MJ_BizApps_Referrals: Referral Escalations',
        'Referral Escalations',
        'SLA warning/breach escalation events raised against a ReferralRequest or ReferralAssignment.',
        NULL,
        'ReferralEscalation',
        'vwReferralEscalations',
        '__mj_BizAppsReferrals',
        TRUE,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        FALSE,
        TRUE,
        TRUE,
        TRUE,
        1000
        , NOW()
        , NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '7e645a03-4b8c-4d0a-baf5-2769ca44994a' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'ID')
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
        '7e645a03-4b8c-4d0a-baf5-2769ca44994a',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'ID',
        'ID',
        NULL,
        'UUID',
        16,
        0,
        0,
        FALSE,
        'gen_random_uuid()',
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        TRUE,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '57789683-9b4d-4b00-a441-56e683d1b2bf' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'ReferralRequestID')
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
        '57789683-9b4d-4b00-a441-56e683d1b2bf',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'ReferralRequestID',
        'Referral Request',
        NULL,
        'UUID',
        16,
        0,
        0,
        FALSE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        'C1CEBBE7-15E6-4134-B303-96F38D585F65',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '8c1a4d34-fc57-488f-b5c6-c40d58ab4fc7' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'ReferralAssignmentID')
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
        '8c1a4d34-fc57-488f-b5c6-c40d58ab4fc7',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'ReferralAssignmentID',
        'Referral Assignment',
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
        '7EB379C8-6C97-4640-B0AA-94F0874F4182',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '4525650a-1f92-4db9-9c3a-f3b040133e83' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'EscalationLevel')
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
        '4525650a-1f92-4db9-9c3a-f3b040133e83',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'EscalationLevel',
        'Escalation Level',
        NULL,
        'int',
        4,
        0,
        0,
        FALSE,
        '1',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '5145c38f-47b5-4b27-83a4-b36d86fa4ba9' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'TriggerType')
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
        '5145c38f-47b5-4b27-83a4-b36d86fa4ba9',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'TriggerType',
        'Trigger Type',
        NULL,
        'nvarchar',
        60,
        0,
        0,
        FALSE,
        'SLAWarning',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '5229ae3f-76b1-428d-a8c9-3a87c0c1337e' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'Status')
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
        '5229ae3f-76b1-428d-a8c9-3a87c0c1337e',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'Status',
        'Status',
        NULL,
        'nvarchar',
        40,
        0,
        0,
        FALSE,
        'Open',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'a75011fd-a5d5-4217-b3f8-ce38ad87c1a2' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'RecommendedAction')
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
        'a75011fd-a5d5-4217-b3f8-ce38ad87c1a2',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'RecommendedAction',
        'Recommended Action',
        NULL,
        'nvarchar',
        60,
        0,
        0,
        FALSE,
        'Notify',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '2e8c1bd7-1c86-4c5a-bcb9-ed4522a463e5' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'Notes')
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
        '2e8c1bd7-1c86-4c5a-bcb9-ed4522a463e5',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'Notes',
        'Notes',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '9aec714d-42d2-4dd7-baaf-382f53664082' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'TriggeredAt')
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
        '9aec714d-42d2-4dd7-baaf-382f53664082',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'TriggeredAt',
        'Triggered At',
        NULL,
        'TIMESTAMPTZ',
        10,
        0,
        0,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '9c331af6-fe45-439b-92d8-afdc17667077' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'AcknowledgedAt')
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
        '9c331af6-fe45-439b-92d8-afdc17667077',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'AcknowledgedAt',
        'Acknowledged At',
        NULL,
        'TIMESTAMPTZ',
        10,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '493b772c-e2c8-40c1-af6a-eff30016a5dc' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = 'ResolvedAt')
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
        '493b772c-e2c8-40c1-af6a-eff30016a5dc',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        'ResolvedAt',
        'Resolved At',
        NULL,
        'TIMESTAMPTZ',
        10,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '845fca47-f067-4a91-8215-6acd98866725' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = '__mj_CreatedAt')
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
        '845fca47-f067-4a91-8215-6acd98866725',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        '__mj_CreatedAt',
        'Created At',
        NULL,
        'TIMESTAMPTZ',
        10,
        0,
        0,
        FALSE,
        'NOW()',
        FALSE,
        FALSE,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'd06a1cf0-d8c7-4a36-a4d3-eb8661feb5bc' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000001' AND "Name" = '__mj_UpdatedAt')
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
        'd06a1cf0-d8c7-4a36-a4d3-eb8661feb5bc',
        'A3000001-1111-4111-8111-000000000001', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Escalations"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000001'),
        '__mj_UpdatedAt',
        'Updated At',
        NULL,
        'TIMESTAMPTZ',
        10,
        0,
        0,
        FALSE,
        'NOW()',
        FALSE,
        FALSE,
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

INSERT INTO ${mjSchema}."EntityPermission"
                ("EntityID", "RoleID", "Type", "CanRead", "CanCreate", "CanUpdate", "CanDelete", "__mj_CreatedAt", "__mj_UpdatedAt")
              SELECT CAST('A3000001-1111-4111-8111-000000000001' AS UUID), CAST('E0AFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID), 'Allow', TRUE, FALSE, FALSE, FALSE, NOW(), NOW()
              WHERE NOT EXISTS (
                SELECT 1 FROM ${mjSchema}."EntityPermission"
                WHERE "EntityID" = CAST('A3000001-1111-4111-8111-000000000001' AS UUID) AND "RoleID" = CAST('E0AFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID) AND "Type" = 'Allow'
              );

/* SQL generated to add new permission for entity MJ_BizApps_Referrals: Referral Escalations for role Developer */

INSERT INTO ${mjSchema}."EntityPermission"
                ("EntityID", "RoleID", "Type", "CanRead", "CanCreate", "CanUpdate", "CanDelete", "__mj_CreatedAt", "__mj_UpdatedAt")
              SELECT CAST('A3000001-1111-4111-8111-000000000001' AS UUID), CAST('DEAFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID), 'Allow', TRUE, TRUE, TRUE, TRUE, NOW(), NOW()
              WHERE NOT EXISTS (
                SELECT 1 FROM ${mjSchema}."EntityPermission"
                WHERE "EntityID" = CAST('A3000001-1111-4111-8111-000000000001' AS UUID) AND "RoleID" = CAST('DEAFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID) AND "Type" = 'Allow'
              );

/* SQL generated to add new permission for entity MJ_BizApps_Referrals: Referral Escalations for role Integration */

INSERT INTO ${mjSchema}."EntityPermission"
                ("EntityID", "RoleID", "Type", "CanRead", "CanCreate", "CanUpdate", "CanDelete", "__mj_CreatedAt", "__mj_UpdatedAt")
              SELECT CAST('A3000001-1111-4111-8111-000000000001' AS UUID), CAST('DFAFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID), 'Allow', TRUE, TRUE, TRUE, TRUE, NOW(), NOW()
              WHERE NOT EXISTS (
                SELECT 1 FROM ${mjSchema}."EntityPermission"
                WHERE "EntityID" = CAST('A3000001-1111-4111-8111-000000000001' AS UUID) AND "RoleID" = CAST('DFAFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID) AND "Type" = 'Allow'
              );

/* SQL generated to create new entity MJ_BizApps_Referrals: Referral Outcomes */

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."Entity" WHERE "ID" = 'A3000001-1111-4111-8111-000000000002'
    ) THEN
        INSERT INTO ${mjSchema}."Entity" (
        "ID",
        "Name",
        "DisplayName",
        "Description",
        "NameSuffix",
        "BaseTable",
        "BaseView",
        "SchemaName",
        "IncludeInAPI",
        "AllowUserSearchAPI",
        "AllowCaching",
        "TrackRecordChanges",
        "AuditRecordAccess",
        "AuditViewRuns",
        "AllowAllRowsAPI",
        "AllowCreateAPI",
        "AllowUpdateAPI",
        "AllowDeleteAPI",
        "UserViewMaxRows"
        , "__mj_CreatedAt"
        , "__mj_UpdatedAt"
        )
        VALUES (
        'A3000001-1111-4111-8111-000000000002',
        'MJ_BizApps_Referrals: Referral Outcomes',
        'Referral Outcomes',
        'Terminal outcome recorded when a ReferralAssignment is marked complete.',
        NULL,
        'ReferralOutcome',
        'vwReferralOutcomes',
        '__mj_BizAppsReferrals',
        TRUE,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        FALSE,
        TRUE,
        TRUE,
        TRUE,
        1000
        , NOW()
        , NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '8bb6d491-4b20-42df-8009-3a040862c6b2' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000002' AND "Name" = 'ID')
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
        '8bb6d491-4b20-42df-8009-3a040862c6b2',
        'A3000001-1111-4111-8111-000000000002', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Outcomes"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000002'),
        'ID',
        'ID',
        NULL,
        'UUID',
        16,
        0,
        0,
        FALSE,
        'gen_random_uuid()',
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        TRUE,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '4b16e59f-0b28-44d4-a2df-217ba1194016' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000002' AND "Name" = 'ReferralRequestID')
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
        '4b16e59f-0b28-44d4-a2df-217ba1194016',
        'A3000001-1111-4111-8111-000000000002', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Outcomes"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000002'),
        'ReferralRequestID',
        'Referral Request',
        NULL,
        'UUID',
        16,
        0,
        0,
        FALSE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        'C1CEBBE7-15E6-4134-B303-96F38D585F65',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '7cc388d0-ed80-461a-b42a-1049ba30c956' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000002' AND "Name" = 'ReferralAssignmentID')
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
        '7cc388d0-ed80-461a-b42a-1049ba30c956',
        'A3000001-1111-4111-8111-000000000002', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Outcomes"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000002'),
        'ReferralAssignmentID',
        'Referral Assignment',
        NULL,
        'UUID',
        16,
        0,
        0,
        FALSE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        '7EB379C8-6C97-4640-B0AA-94F0874F4182',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '967dcc95-2c9d-439f-99ca-06b83db25f5e' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000002' AND "Name" = 'ProfessionalProfileID')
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
        '967dcc95-2c9d-439f-99ca-06b83db25f5e',
        'A3000001-1111-4111-8111-000000000002', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Outcomes"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000002'),
        'ProfessionalProfileID',
        'Professional Profile',
        NULL,
        'UUID',
        16,
        0,
        0,
        FALSE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        '7492A921-FFCF-4A3E-B59A-56C88D16DDE1',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '852291c8-f813-4672-9b2b-66c38cdf45f4' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000002' AND "Name" = 'OutcomeStatus')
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
        '852291c8-f813-4672-9b2b-66c38cdf45f4',
        'A3000001-1111-4111-8111-000000000002', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Outcomes"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000002'),
        'OutcomeStatus',
        'Outcome Status',
        NULL,
        'nvarchar',
        60,
        0,
        0,
        FALSE,
        'Completed',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '4d7adaf6-bf77-4409-a9be-1d2a05065de6' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000002' AND "Name" = 'ResponseHours')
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
        '4d7adaf6-bf77-4409-a9be-1d2a05065de6',
        'A3000001-1111-4111-8111-000000000002', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Outcomes"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000002'),
        'ResponseHours',
        'Response Hours',
        NULL,
        'decimal',
        9,
        6,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '48dcf16e-f6d8-4f9c-bd9d-5809d84a319a' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000002' AND "Name" = 'CompletionNotes')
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
        '48dcf16e-f6d8-4f9c-bd9d-5809d84a319a',
        'A3000001-1111-4111-8111-000000000002', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Outcomes"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000002'),
        'CompletionNotes',
        'Completion Notes',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '55265823-f83c-4c2e-97ce-3b84a5f18806' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000002' AND "Name" = 'CompletedAt')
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
        '55265823-f83c-4c2e-97ce-3b84a5f18806',
        'A3000001-1111-4111-8111-000000000002', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Outcomes"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000002'),
        'CompletedAt',
        'Completed At',
        NULL,
        'TIMESTAMPTZ',
        10,
        0,
        0,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '1bee1d1a-6a9e-4075-869c-aca2e38693d2' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000002' AND "Name" = '__mj_CreatedAt')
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
        '1bee1d1a-6a9e-4075-869c-aca2e38693d2',
        'A3000001-1111-4111-8111-000000000002', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Outcomes"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000002'),
        '__mj_CreatedAt',
        'Created At',
        NULL,
        'TIMESTAMPTZ',
        10,
        0,
        0,
        FALSE,
        'NOW()',
        FALSE,
        FALSE,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'e26c28cf-7739-419e-869a-0bce7d1e25f8' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000002' AND "Name" = '__mj_UpdatedAt')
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
        'e26c28cf-7739-419e-869a-0bce7d1e25f8',
        'A3000001-1111-4111-8111-000000000002', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Outcomes"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000002'),
        '__mj_UpdatedAt',
        'Updated At',
        NULL,
        'TIMESTAMPTZ',
        10,
        0,
        0,
        FALSE,
        'NOW()',
        FALSE,
        FALSE,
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

INSERT INTO ${mjSchema}."EntityPermission"
                ("EntityID", "RoleID", "Type", "CanRead", "CanCreate", "CanUpdate", "CanDelete", "__mj_CreatedAt", "__mj_UpdatedAt")
              SELECT CAST('A3000001-1111-4111-8111-000000000002' AS UUID), CAST('E0AFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID), 'Allow', TRUE, FALSE, FALSE, FALSE, NOW(), NOW()
              WHERE NOT EXISTS (
                SELECT 1 FROM ${mjSchema}."EntityPermission"
                WHERE "EntityID" = CAST('A3000001-1111-4111-8111-000000000002' AS UUID) AND "RoleID" = CAST('E0AFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID) AND "Type" = 'Allow'
              );

/* SQL generated to add new permission for entity MJ_BizApps_Referrals: Referral Outcomes for role Developer */

INSERT INTO ${mjSchema}."EntityPermission"
                ("EntityID", "RoleID", "Type", "CanRead", "CanCreate", "CanUpdate", "CanDelete", "__mj_CreatedAt", "__mj_UpdatedAt")
              SELECT CAST('A3000001-1111-4111-8111-000000000002' AS UUID), CAST('DEAFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID), 'Allow', TRUE, TRUE, TRUE, TRUE, NOW(), NOW()
              WHERE NOT EXISTS (
                SELECT 1 FROM ${mjSchema}."EntityPermission"
                WHERE "EntityID" = CAST('A3000001-1111-4111-8111-000000000002' AS UUID) AND "RoleID" = CAST('DEAFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID) AND "Type" = 'Allow'
              );

/* SQL generated to add new permission for entity MJ_BizApps_Referrals: Referral Outcomes for role Integration */

INSERT INTO ${mjSchema}."EntityPermission"
                ("EntityID", "RoleID", "Type", "CanRead", "CanCreate", "CanUpdate", "CanDelete", "__mj_CreatedAt", "__mj_UpdatedAt")
              SELECT CAST('A3000001-1111-4111-8111-000000000002' AS UUID), CAST('DFAFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID), 'Allow', TRUE, TRUE, TRUE, TRUE, NOW(), NOW()
              WHERE NOT EXISTS (
                SELECT 1 FROM ${mjSchema}."EntityPermission"
                WHERE "EntityID" = CAST('A3000001-1111-4111-8111-000000000002' AS UUID) AND "RoleID" = CAST('DFAFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID) AND "Type" = 'Allow'
              );

/* SQL generated to create new entity MJ_BizApps_Referrals: Professional Availability Windows */

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."Entity" WHERE "ID" = 'A3000001-1111-4111-8111-000000000003'
    ) THEN
        INSERT INTO ${mjSchema}."Entity" (
        "ID",
        "Name",
        "DisplayName",
        "Description",
        "NameSuffix",
        "BaseTable",
        "BaseView",
        "SchemaName",
        "IncludeInAPI",
        "AllowUserSearchAPI",
        "AllowCaching",
        "TrackRecordChanges",
        "AuditRecordAccess",
        "AuditViewRuns",
        "AllowAllRowsAPI",
        "AllowCreateAPI",
        "AllowUpdateAPI",
        "AllowDeleteAPI",
        "UserViewMaxRows"
        , "__mj_CreatedAt"
        , "__mj_UpdatedAt"
        )
        VALUES (
        'A3000001-1111-4111-8111-000000000003',
        'MJ_BizApps_Referrals: Professional Availability Windows',
        'Professional Availability Windows',
        'Recurring, date-range, or blackout availability windows for a ProfessionalProfile.',
        NULL,
        'ProfessionalAvailabilityWindow',
        'vwProfessionalAvailabilityWindows',
        '__mj_BizAppsReferrals',
        TRUE,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        FALSE,
        TRUE,
        TRUE,
        TRUE,
        1000
        , NOW()
        , NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '20bcf218-0e54-4a4c-9e0e-3ed36f0249ad' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000003' AND "Name" = 'ID')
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
        '20bcf218-0e54-4a4c-9e0e-3ed36f0249ad',
        'A3000001-1111-4111-8111-000000000003', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Availability" "Windows"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000003'),
        'ID',
        'ID',
        NULL,
        'UUID',
        16,
        0,
        0,
        FALSE,
        'gen_random_uuid()',
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        TRUE,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'a1727e2a-2c91-47f4-9cac-52d1165edb8c' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000003' AND "Name" = 'ProfessionalProfileID')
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
        'a1727e2a-2c91-47f4-9cac-52d1165edb8c',
        'A3000001-1111-4111-8111-000000000003', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Availability" "Windows"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000003'),
        'ProfessionalProfileID',
        'Professional Profile',
        NULL,
        'UUID',
        16,
        0,
        0,
        FALSE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        '7492A921-FFCF-4A3E-B59A-56C88D16DDE1',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'bae2cebd-839d-4c88-b16e-c94a9b2eb995' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000003' AND "Name" = 'WindowType')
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
        'bae2cebd-839d-4c88-b16e-c94a9b2eb995',
        'A3000001-1111-4111-8111-000000000003', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Availability" "Windows"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000003'),
        'WindowType',
        'Window Type',
        NULL,
        'nvarchar',
        40,
        0,
        0,
        FALSE,
        'Recurring',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'bcb509fc-461a-4fd5-a0fa-f014e92e84f4' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000003' AND "Name" = 'DayOfWeek')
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
        'bcb509fc-461a-4fd5-a0fa-f014e92e84f4',
        'A3000001-1111-4111-8111-000000000003', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Availability" "Windows"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000003'),
        'DayOfWeek',
        'Day Of Week',
        NULL,
        'int',
        4,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '71f3122b-4a4a-4319-b206-3551cc32b8f8' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000003' AND "Name" = 'StartTimeMinutes')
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
        '71f3122b-4a4a-4319-b206-3551cc32b8f8',
        'A3000001-1111-4111-8111-000000000003', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Availability" "Windows"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000003'),
        'StartTimeMinutes',
        'Start Time Minutes',
        NULL,
        'int',
        4,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'db5bc5e6-e8af-4183-b44f-751900490c22' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000003' AND "Name" = 'EndTimeMinutes')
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
        'db5bc5e6-e8af-4183-b44f-751900490c22',
        'A3000001-1111-4111-8111-000000000003', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Availability" "Windows"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000003'),
        'EndTimeMinutes',
        'End Time Minutes',
        NULL,
        'int',
        4,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'b06e7236-6f53-4cfe-956c-2ffc3e8191c0' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000003' AND "Name" = 'StartDate')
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
        'b06e7236-6f53-4cfe-956c-2ffc3e8191c0',
        'A3000001-1111-4111-8111-000000000003', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Availability" "Windows"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000003'),
        'StartDate',
        'Start Date',
        NULL,
        'TIMESTAMPTZ',
        10,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'd29b95d9-e0cd-44ce-b59f-789a6bf0d22b' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000003' AND "Name" = 'EndDate')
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
        'd29b95d9-e0cd-44ce-b59f-789a6bf0d22b',
        'A3000001-1111-4111-8111-000000000003', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Availability" "Windows"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000003'),
        'EndDate',
        'End Date',
        NULL,
        'TIMESTAMPTZ',
        10,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'c8ebb260-5b10-4a7c-ae0b-cd53dc706cc9' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000003' AND "Name" = 'IsAvailable')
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
        'c8ebb260-5b10-4a7c-ae0b-cd53dc706cc9',
        'A3000001-1111-4111-8111-000000000003', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Availability" "Windows"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000003'),
        'IsAvailable',
        'Is Available',
        NULL,
        'BOOLEAN',
        1,
        0,
        0,
        FALSE,
        '1',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '5f5477a5-4869-4d69-a4f3-db0166401b01' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000003' AND "Name" = 'TimeZone')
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
        '5f5477a5-4869-4d69-a4f3-db0166401b01',
        'A3000001-1111-4111-8111-000000000003', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Availability" "Windows"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000003'),
        'TimeZone',
        'Time Zone',
        NULL,
        'nvarchar',
        100,
        0,
        0,
        FALSE,
        'UTC',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '40ae074a-b4fa-46cd-8df6-07a48293fe8f' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000003' AND "Name" = 'Notes')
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
        '40ae074a-b4fa-46cd-8df6-07a48293fe8f',
        'A3000001-1111-4111-8111-000000000003', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Availability" "Windows"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000003'),
        'Notes',
        'Notes',
        NULL,
        'nvarchar',
        510,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '2407bc3e-6b7c-40eb-abb7-0c79a1e99bf2' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000003' AND "Name" = '__mj_CreatedAt')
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
        '2407bc3e-6b7c-40eb-abb7-0c79a1e99bf2',
        'A3000001-1111-4111-8111-000000000003', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Availability" "Windows"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000003'),
        '__mj_CreatedAt',
        'Created At',
        NULL,
        'TIMESTAMPTZ',
        10,
        0,
        0,
        FALSE,
        'NOW()',
        FALSE,
        FALSE,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '1c1eee09-2faf-4da9-9dd4-1702b7a5c8bc' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000003' AND "Name" = '__mj_UpdatedAt')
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
        '1c1eee09-2faf-4da9-9dd4-1702b7a5c8bc',
        'A3000001-1111-4111-8111-000000000003', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Availability" "Windows"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000003'),
        '__mj_UpdatedAt',
        'Updated At',
        NULL,
        'TIMESTAMPTZ',
        10,
        0,
        0,
        FALSE,
        'NOW()',
        FALSE,
        FALSE,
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

INSERT INTO ${mjSchema}."EntityPermission"
                ("EntityID", "RoleID", "Type", "CanRead", "CanCreate", "CanUpdate", "CanDelete", "__mj_CreatedAt", "__mj_UpdatedAt")
              SELECT CAST('A3000001-1111-4111-8111-000000000003' AS UUID), CAST('E0AFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID), 'Allow', TRUE, FALSE, FALSE, FALSE, NOW(), NOW()
              WHERE NOT EXISTS (
                SELECT 1 FROM ${mjSchema}."EntityPermission"
                WHERE "EntityID" = CAST('A3000001-1111-4111-8111-000000000003' AS UUID) AND "RoleID" = CAST('E0AFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID) AND "Type" = 'Allow'
              );

/* SQL generated to add new permission for entity MJ_BizApps_Referrals: Professional Availability Windows for role Developer */

INSERT INTO ${mjSchema}."EntityPermission"
                ("EntityID", "RoleID", "Type", "CanRead", "CanCreate", "CanUpdate", "CanDelete", "__mj_CreatedAt", "__mj_UpdatedAt")
              SELECT CAST('A3000001-1111-4111-8111-000000000003' AS UUID), CAST('DEAFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID), 'Allow', TRUE, TRUE, TRUE, TRUE, NOW(), NOW()
              WHERE NOT EXISTS (
                SELECT 1 FROM ${mjSchema}."EntityPermission"
                WHERE "EntityID" = CAST('A3000001-1111-4111-8111-000000000003' AS UUID) AND "RoleID" = CAST('DEAFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID) AND "Type" = 'Allow'
              );

/* SQL generated to add new permission for entity MJ_BizApps_Referrals: Professional Availability Windows for role Integration */

INSERT INTO ${mjSchema}."EntityPermission"
                ("EntityID", "RoleID", "Type", "CanRead", "CanCreate", "CanUpdate", "CanDelete", "__mj_CreatedAt", "__mj_UpdatedAt")
              SELECT CAST('A3000001-1111-4111-8111-000000000003' AS UUID), CAST('DFAFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID), 'Allow', TRUE, TRUE, TRUE, TRUE, NOW(), NOW()
              WHERE NOT EXISTS (
                SELECT 1 FROM ${mjSchema}."EntityPermission"
                WHERE "EntityID" = CAST('A3000001-1111-4111-8111-000000000003' AS UUID) AND "RoleID" = CAST('DFAFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID) AND "Type" = 'Allow'
              );

/* SQL generated to create new entity MJ_BizApps_Referrals: Reciprocity Snapshots */

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."Entity" WHERE "ID" = 'A3000001-1111-4111-8111-000000000004'
    ) THEN
        INSERT INTO ${mjSchema}."Entity" (
        "ID",
        "Name",
        "DisplayName",
        "Description",
        "NameSuffix",
        "BaseTable",
        "BaseView",
        "SchemaName",
        "IncludeInAPI",
        "AllowUserSearchAPI",
        "AllowCaching",
        "TrackRecordChanges",
        "AuditRecordAccess",
        "AuditViewRuns",
        "AllowAllRowsAPI",
        "AllowCreateAPI",
        "AllowUpdateAPI",
        "AllowDeleteAPI",
        "UserViewMaxRows"
        , "__mj_CreatedAt"
        , "__mj_UpdatedAt"
        )
        VALUES (
        'A3000001-1111-4111-8111-000000000004',
        'MJ_BizApps_Referrals: Reciprocity Snapshots',
        'Reciprocity Snapshots',
        'Periodic snapshot of a ProfessionalProfile referral give/receive balance used to compute ReciprocityIndex.',
        NULL,
        'ReciprocitySnapshot',
        'vwReciprocitySnapshots',
        '__mj_BizAppsReferrals',
        TRUE,
        FALSE,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        FALSE,
        TRUE,
        TRUE,
        TRUE,
        1000
        , NOW()
        , NOW()
        );
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'e4dfa1e1-6909-41c1-88b6-a54f3667a5aa' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = 'ID')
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
        'e4dfa1e1-6909-41c1-88b6-a54f3667a5aa',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        'ID',
        'ID',
        NULL,
        'UUID',
        16,
        0,
        0,
        FALSE,
        'gen_random_uuid()',
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        NULL,
        NULL,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        TRUE,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '372de663-cb5d-445a-b5c6-4162d9bf51f2' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = 'ProfessionalProfileID')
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
        '372de663-cb5d-445a-b5c6-4162d9bf51f2',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        'ProfessionalProfileID',
        'Professional Profile',
        NULL,
        'UUID',
        16,
        0,
        0,
        FALSE,
        NULL,
        FALSE,
        TRUE,
        FALSE,
        FALSE,
        '7492A921-FFCF-4A3E-B59A-56C88D16DDE1',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'e1bec03a-3262-4187-970b-619c2b442786' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = 'SnapshotDate')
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
        'e1bec03a-3262-4187-970b-619c2b442786',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        'SnapshotDate',
        'Snapshot Date',
        NULL,
        'TIMESTAMPTZ',
        10,
        0,
        0,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'b14487be-27c3-4aac-8b2b-8b4f869687aa' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = 'PeriodStartDate')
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
        'b14487be-27c3-4aac-8b2b-8b4f869687aa',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        'PeriodStartDate',
        'Period Start Date',
        NULL,
        'TIMESTAMPTZ',
        10,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '2ff9f9e2-93ec-4c6e-9075-196090283872' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = 'PeriodEndDate')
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
        '2ff9f9e2-93ec-4c6e-9075-196090283872',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        'PeriodEndDate',
        'Period End Date',
        NULL,
        'TIMESTAMPTZ',
        10,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '6d797779-919d-48a7-9f7f-944945df4c0c' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = 'ReferralsGivenCount')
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
        '6d797779-919d-48a7-9f7f-944945df4c0c',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        'ReferralsGivenCount',
        'Referrals Given Count',
        NULL,
        'int',
        4,
        0,
        0,
        FALSE,
        '0',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '277b7fa9-599e-499e-844e-3836593c8765' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = 'ReferralsReceivedCount')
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
        '277b7fa9-599e-499e-844e-3836593c8765',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        'ReferralsReceivedCount',
        'Referrals Received Count',
        NULL,
        'int',
        4,
        0,
        0,
        FALSE,
        '0',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'fcc171c3-0090-46d9-9cf0-cc9687ca87d7' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = 'ReciprocityIndex')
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
        'fcc171c3-0090-46d9-9cf0-cc9687ca87d7',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        'ReciprocityIndex',
        'Reciprocity Index',
        NULL,
        'decimal',
        9,
        5,
        2,
        FALSE,
        '0.00',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '2d74dff1-3ea8-4c61-a42d-dc5597394f91' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = '__mj_CreatedAt')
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
        '2d74dff1-3ea8-4c61-a42d-dc5597394f91',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        '__mj_CreatedAt',
        'Created At',
        NULL,
        'TIMESTAMPTZ',
        10,
        0,
        0,
        FALSE,
        'NOW()',
        FALSE,
        FALSE,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '6310f3e7-115c-4e66-a130-9c2f6a08044a' OR ("EntityID" = 'A3000001-1111-4111-8111-000000000004' AND "Name" = '__mj_UpdatedAt')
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
        '6310f3e7-115c-4e66-a130-9c2f6a08044a',
        'A3000001-1111-4111-8111-000000000004', -- "Entity": "MJ_BizApps_Referrals": "Reciprocity" "Snapshots"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'A3000001-1111-4111-8111-000000000004'),
        '__mj_UpdatedAt',
        'Updated At',
        NULL,
        'TIMESTAMPTZ',
        10,
        0,
        0,
        FALSE,
        'NOW()',
        FALSE,
        FALSE,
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

INSERT INTO ${mjSchema}."EntityPermission"
                ("EntityID", "RoleID", "Type", "CanRead", "CanCreate", "CanUpdate", "CanDelete", "__mj_CreatedAt", "__mj_UpdatedAt")
              SELECT CAST('A3000001-1111-4111-8111-000000000004' AS UUID), CAST('E0AFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID), 'Allow', TRUE, FALSE, FALSE, FALSE, NOW(), NOW()
              WHERE NOT EXISTS (
                SELECT 1 FROM ${mjSchema}."EntityPermission"
                WHERE "EntityID" = CAST('A3000001-1111-4111-8111-000000000004' AS UUID) AND "RoleID" = CAST('E0AFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID) AND "Type" = 'Allow'
              );

/* SQL generated to add new permission for entity MJ_BizApps_Referrals: Reciprocity Snapshots for role Developer */

INSERT INTO ${mjSchema}."EntityPermission"
                ("EntityID", "RoleID", "Type", "CanRead", "CanCreate", "CanUpdate", "CanDelete", "__mj_CreatedAt", "__mj_UpdatedAt")
              SELECT CAST('A3000001-1111-4111-8111-000000000004' AS UUID), CAST('DEAFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID), 'Allow', TRUE, TRUE, TRUE, TRUE, NOW(), NOW()
              WHERE NOT EXISTS (
                SELECT 1 FROM ${mjSchema}."EntityPermission"
                WHERE "EntityID" = CAST('A3000001-1111-4111-8111-000000000004' AS UUID) AND "RoleID" = CAST('DEAFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID) AND "Type" = 'Allow'
              );

/* SQL generated to add new permission for entity MJ_BizApps_Referrals: Reciprocity Snapshots for role Integration */

INSERT INTO ${mjSchema}."EntityPermission"
                ("EntityID", "RoleID", "Type", "CanRead", "CanCreate", "CanUpdate", "CanDelete", "__mj_CreatedAt", "__mj_UpdatedAt")
              SELECT CAST('A3000001-1111-4111-8111-000000000004' AS UUID), CAST('DFAFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID), 'Allow', TRUE, TRUE, TRUE, TRUE, NOW(), NOW()
              WHERE NOT EXISTS (
                SELECT 1 FROM ${mjSchema}."EntityPermission"
                WHERE "EntityID" = CAST('A3000001-1111-4111-8111-000000000004' AS UUID) AND "RoleID" = CAST('DFAFCCEC-6A37-EF11-86D4-000D3A4E707E' AS UUID) AND "Type" = 'Allow'
              );


/* Additive EntityField metadata for Wave 3 Slice 1 schema changes on existing entities */

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'cfd12a61-eb66-481a-9a3d-3914795960b9' OR ("EntityID" = '48BAF761-CB15-47B8-BE87-C6D1B54F25F6' AND "Name" = 'EscalationWarningPercent')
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
        'cfd12a61-eb66-481a-9a3d-3914795960b9',
        '48BAF761-CB15-47B8-BE87-C6D1B54F25F6', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Tiers"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = '48BAF761-CB15-47B8-BE87-C6D1B54F25F6'),
        'EscalationWarningPercent',
        'Escalation Warning Percent',
        NULL,
        'int',
        4,
        0,
        0,
        FALSE,
        '75',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'a2ee6b61-984f-494c-8e6b-5e85564a7de8' OR ("EntityID" = '48BAF761-CB15-47B8-BE87-C6D1B54F25F6' AND "Name" = 'MaxEscalationLevel')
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
        'a2ee6b61-984f-494c-8e6b-5e85564a7de8',
        '48BAF761-CB15-47B8-BE87-C6D1B54F25F6', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Tiers"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = '48BAF761-CB15-47B8-BE87-C6D1B54F25F6'),
        'MaxEscalationLevel',
        'Max Escalation Level',
        NULL,
        'int',
        4,
        0,
        0,
        FALSE,
        '3',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'bc453166-a5fa-482c-8033-94bd6aec6eee' OR ("EntityID" = '48BAF761-CB15-47B8-BE87-C6D1B54F25F6' AND "Name" = 'UrgentSLAMultiplier')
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
        'bc453166-a5fa-482c-8033-94bd6aec6eee',
        '48BAF761-CB15-47B8-BE87-C6D1B54F25F6', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Tiers"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = '48BAF761-CB15-47B8-BE87-C6D1B54F25F6'),
        'UrgentSLAMultiplier',
        'Urgent SLA Multiplier',
        NULL,
        'decimal',
        9,
        4,
        2,
        FALSE,
        '0.50',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '73afa172-c775-4842-9d8c-18b692d84f9d' OR ("EntityID" = '48BAF761-CB15-47B8-BE87-C6D1B54F25F6' AND "Name" = 'EscalationActionType')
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
        '73afa172-c775-4842-9d8c-18b692d84f9d',
        '48BAF761-CB15-47B8-BE87-C6D1B54F25F6', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Tiers"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = '48BAF761-CB15-47B8-BE87-C6D1B54F25F6'),
        'EscalationActionType',
        'Escalation Action Type',
        NULL,
        'nvarchar',
        60,
        0,
        0,
        FALSE,
        'Notify',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'b2e89257-885d-430d-8b33-6384a5bb8c62' OR ("EntityID" = 'C1CEBBE7-15E6-4134-B303-96F38D585F65' AND "Name" = 'SourceChannel')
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
        'b2e89257-885d-430d-8b33-6384a5bb8c62',
        'C1CEBBE7-15E6-4134-B303-96F38D585F65', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Requests"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'C1CEBBE7-15E6-4134-B303-96F38D585F65'),
        'SourceChannel',
        'Source Channel',
        NULL,
        'nvarchar',
        60,
        0,
        0,
        FALSE,
        'Web',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'f1185550-333f-4ce0-bea3-315543dd5fa7' OR ("EntityID" = 'C1CEBBE7-15E6-4134-B303-96F38D585F65' AND "Name" = 'ReferringProfessionalID')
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
        'f1185550-333f-4ce0-bea3-315543dd5fa7',
        'C1CEBBE7-15E6-4134-B303-96F38D585F65', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Requests"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'C1CEBBE7-15E6-4134-B303-96F38D585F65'),
        'ReferringProfessionalID',
        'Referring Professional',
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
        '7492A921-FFCF-4A3E-B59A-56C88D16DDE1',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'c769835d-8add-48c1-8665-7ab683d20b9f' OR ("EntityID" = 'C1CEBBE7-15E6-4134-B303-96F38D585F65' AND "Name" = 'EscalationLevel')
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
        'c769835d-8add-48c1-8665-7ab683d20b9f',
        'C1CEBBE7-15E6-4134-B303-96F38D585F65', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Requests"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'C1CEBBE7-15E6-4134-B303-96F38D585F65'),
        'EscalationLevel',
        'Escalation Level',
        NULL,
        'int',
        4,
        0,
        0,
        FALSE,
        '0',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'd21d49da-9fc6-461f-ae35-45c8b5081c9d' OR ("EntityID" = 'C1CEBBE7-15E6-4134-B303-96F38D585F65' AND "Name" = 'LastEscalatedAt')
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
        'd21d49da-9fc6-461f-ae35-45c8b5081c9d',
        'C1CEBBE7-15E6-4134-B303-96F38D585F65', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Requests"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = 'C1CEBBE7-15E6-4134-B303-96F38D585F65'),
        'LastEscalatedAt',
        'Last Escalated At',
        NULL,
        'TIMESTAMPTZ',
        10,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'ce3eada0-34e2-4f91-a0da-caf96870e99a' OR ("EntityID" = '7EB379C8-6C97-4640-B0AA-94F0874F4182' AND "Name" = 'SLAWarningSentAt')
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
        'ce3eada0-34e2-4f91-a0da-caf96870e99a',
        '7EB379C8-6C97-4640-B0AA-94F0874F4182', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Assignments"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = '7EB379C8-6C97-4640-B0AA-94F0874F4182'),
        'SLAWarningSentAt',
        'SLA Warning Sent At',
        NULL,
        'TIMESTAMPTZ',
        10,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'f6a3629f-1df8-4331-982c-171cac96e659' OR ("EntityID" = '7EB379C8-6C97-4640-B0AA-94F0874F4182' AND "Name" = 'ResponseHours')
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
        'f6a3629f-1df8-4331-982c-171cac96e659',
        '7EB379C8-6C97-4640-B0AA-94F0874F4182', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Assignments"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = '7EB379C8-6C97-4640-B0AA-94F0874F4182'),
        'ResponseHours',
        'Response Hours',
        NULL,
        'decimal',
        9,
        6,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '16daf1a3-db73-4be1-a154-2e9366b1f68d' OR ("EntityID" = '7EB379C8-6C97-4640-B0AA-94F0874F4182' AND "Name" = 'CompletedAt')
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
        '16daf1a3-db73-4be1-a154-2e9366b1f68d',
        '7EB379C8-6C97-4640-B0AA-94F0874F4182', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Assignments"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = '7EB379C8-6C97-4640-B0AA-94F0874F4182'),
        'CompletedAt',
        'Completed At',
        NULL,
        'TIMESTAMPTZ',
        10,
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = '7a04b0e3-4432-420f-ae27-580c395fa556' OR ("EntityID" = '7EB379C8-6C97-4640-B0AA-94F0874F4182' AND "Name" = 'AIRationaleJSON')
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
        '7a04b0e3-4432-420f-ae27-580c395fa556',
        '7EB379C8-6C97-4640-B0AA-94F0874F4182', -- "Entity": "MJ_BizApps_Referrals": "Referral" "Assignments"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = '7EB379C8-6C97-4640-B0AA-94F0874F4182'),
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'ec367c58-6b32-4909-a0d9-44481d731fe2' OR ("EntityID" = '7492A921-FFCF-4A3E-B59A-56C88D16DDE1' AND "Name" = 'ReadinessScore')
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
        'ec367c58-6b32-4909-a0d9-44481d731fe2',
        '7492A921-FFCF-4A3E-B59A-56C88D16DDE1', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Profiles"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = '7492A921-FFCF-4A3E-B59A-56C88D16DDE1'),
        'ReadinessScore',
        'Readiness Score',
        NULL,
        'decimal',
        9,
        5,
        2,
        FALSE,
        '100.00',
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
        SELECT 1 FROM ${mjSchema}."EntityField" WHERE "ID" = 'bb80a15c-60ee-4a3b-968a-edb7e0686cbf' OR ("EntityID" = '7492A921-FFCF-4A3E-B59A-56C88D16DDE1' AND "Name" = 'ReciprocityIndex')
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
        'bb80a15c-60ee-4a3b-968a-edb7e0686cbf',
        '7492A921-FFCF-4A3E-B59A-56C88D16DDE1', -- "Entity": "MJ_BizApps_Referrals": "Professional" "Profiles"
        (SELECT COALESCE(MAX("Sequence"), 0) + 1 FROM ${mjSchema}."EntityField" WHERE "EntityID" = '7492A921-FFCF-4A3E-B59A-56C88D16DDE1'),
        'ReciprocityIndex',
        'Reciprocity Index',
        NULL,
        'decimal',
        9,
        5,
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


-- ===================== Grants =====================

DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwReferralEscalations" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralEscalation" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralEscalation" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralEscalation" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwReferralOutcomes" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReferralOutcome" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReferralOutcome" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReferralOutcome" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwProfessionalAvailabilityWindows" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateProfessionalAvailabilityWindow" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateProfessionalAvailabilityWindow" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteProfessionalAvailabilityWindow" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT SELECT ON __mj_BizAppsReferrals."vwReciprocitySnapshots" TO "cdp_UI", "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spCreateReciprocitySnapshot" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spUpdateReciprocitySnapshot" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN GRANT EXECUTE ON FUNCTION __mj_BizAppsReferrals."spDeleteReciprocitySnapshot" TO "cdp_Developer", "cdp_Integration"; EXCEPTION WHEN others THEN NULL; END $$;
-- ===================== Other =====================

-- =============================================================================
-- GENERATED BY MemberJunction CodeGen -- DO NOT EDIT BY HAND
-- =============================================================================

/* SQL generated to create new entity MJ_BizApps_Referrals: Referral Escalations */
