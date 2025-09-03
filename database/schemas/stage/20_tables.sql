/* ========================================================================
   STAGE LAYER - 20_tables.sql
   Recreate tables safely: drop if exists, then create fresh (destructive).
   ======================================================================== */

-- Ensure schema exists
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'stage')
    EXEC('CREATE SCHEMA stage AUTHORIZATION dbo;');
GO

/* -------------------------------------------------------------
   DROP existing objects (reverse dependency order)
   ------------------------------------------------------------- */
IF OBJECT_ID('stage.compliance_windows','U') IS NOT NULL DROP TABLE stage.compliance_windows;
GO
IF OBJECT_ID('stage.duty_log','U')            IS NOT NULL DROP TABLE stage.duty_log;
GO
IF OBJECT_ID('stage.flight_leg','U')          IS NOT NULL DROP TABLE stage.flight_leg;
GO
IF OBJECT_ID('stage.crew_member_scd','U')     IS NOT NULL DROP TABLE stage.crew_member_scd;
GO
IF OBJECT_ID('stage.crew_member_master','U')  IS NOT NULL DROP TABLE stage.crew_member_master;
GO
IF OBJECT_ID('stage.airport','U')             IS NOT NULL DROP TABLE stage.airport;
GO

/* -------------------------------------------------------------
   1) Reference: Airports
   ------------------------------------------------------------- */
CREATE TABLE stage.airport
(
  airport_id  CHAR(3)       NOT NULL CONSTRAINT PK_stage_airport PRIMARY KEY,
  name        NVARCHAR(100) NULL,
  tz_iana     NVARCHAR(64)  NOT NULL,
  country     NVARCHAR(64)  NULL
);
GO

/* -------------------------------------------------------------
   2) Crew master (stable surrogate ID)
   ------------------------------------------------------------- */
CREATE TABLE stage.crew_member_master
(
  crew_id           BIGINT       IDENTITY(1,1) NOT NULL
    CONSTRAINT PK_stage_crew_master PRIMARY KEY,
  crew_business_id  NVARCHAR(64) NOT NULL,
  CONSTRAINT UQ_stage_crew_master_business UNIQUE (crew_business_id)
);
GO

/* -------------------------------------------------------------
   3) Crew SCD2 (filtered unique index for current row)
   ------------------------------------------------------------- */
CREATE TABLE stage.crew_member_scd
(
  scd_id          BIGINT        IDENTITY(1,1) NOT NULL
    CONSTRAINT PK_stage_crew_scd PRIMARY KEY,
  crew_id         BIGINT        NOT NULL
    REFERENCES stage.crew_member_master(crew_id),
  first_name      NVARCHAR(60)  NOT NULL,
  last_name       NVARCHAR(60)  NOT NULL,
  role            CHAR(5)       NOT NULL CHECK (role IN ('PILOT','FA')),
  seniority       TINYINT       NOT NULL CHECK (seniority IN (1,2,3)),
  base_airport_id CHAR(3)       NOT NULL
    REFERENCES stage.airport(airport_id),
  valid_from_utc  DATETIME2(3)  NOT NULL,
  valid_to_utc    DATETIME2(3)  NOT NULL,
  CONSTRAINT CK_stage_crew_scd_valid CHECK (valid_to_utc > valid_from_utc)
);
GO

-- One “current” row per crew_id (uses deterministic style 121)
CREATE UNIQUE INDEX UX_stage_crew_scd_current
  ON stage.crew_member_scd(crew_id)
  WHERE valid_to_utc = CONVERT(DATETIME2(3), '9999-12-31T23:59:59.997', 121);
GO

-- Helpful seeks
CREATE INDEX IX_stage_crew_scd_crew_from_desc
  ON stage.crew_member_scd(crew_id, valid_from_utc DESC);
GO

CREATE INDEX IX_stage_crew_scd_base
  ON stage.crew_member_scd(base_airport_id, role, seniority)
  INCLUDE (crew_id);
GO

/* -------------------------------------------------------------
   4) Flight legs (cleansed, UTC, domestic/international set upstream)
   ------------------------------------------------------------- */
CREATE TABLE stage.flight_leg
(
  flight_leg_id    BIGINT        IDENTITY(1,1) NOT NULL
    CONSTRAINT PK_stage_flight_leg PRIMARY KEY,
  airline          NVARCHAR(16)  NOT NULL,
  flight_no        NVARCHAR(16)  NOT NULL,
  dep_airport_id   CHAR(3)       NOT NULL REFERENCES stage.airport(airport_id),
  arr_airport_id   CHAR(3)       NOT NULL REFERENCES stage.airport(airport_id),
  std_utc          DATETIME2(3)  NOT NULL,
  sta_utc          DATETIME2(3)  NULL,
  is_international BIT           NOT NULL,
  CONSTRAINT CK_stage_flight_leg_time CHECK (sta_utc IS NULL OR sta_utc > std_utc)
);
GO

-- Natural de-dup key
CREATE UNIQUE INDEX UX_stage_flight_leg_natural
  ON stage.flight_leg(airline, flight_no, std_utc, dep_airport_id, arr_airport_id);
GO

-- Time-range access
CREATE INDEX IX_stage_flight_leg_std
  ON stage.flight_leg(std_utc);
GO

/* -------------------------------------------------------------
   5) Duty log (partition-aligned clustered index if scheme exists)
   ------------------------------------------------------------- */
CREATE TABLE stage.duty_log
(
  duty_id        BIGINT        IDENTITY(1,1) NOT NULL,
  crew_id        BIGINT        NOT NULL REFERENCES stage.crew_member_master(crew_id),
  duty_type      VARCHAR(16)   NOT NULL,          -- 'FLIGHT','STANDBY','DEADHEAD','OTHER'
  duty_start_utc DATETIME2(3)  NOT NULL,
  duty_end_utc   DATETIME2(3)  NOT NULL,
  flight_leg_id  BIGINT        NULL REFERENCES stage.flight_leg(flight_leg_id),
  CONSTRAINT CK_stage_duty_time CHECK (duty_end_utc > duty_start_utc),
  CONSTRAINT PK_stage_duty_log PRIMARY KEY NONCLUSTERED (duty_id)
);
GO

-- Clustered index aligned to partitioning column (uses ps_stage_month_utc if present)
IF EXISTS (SELECT 1 FROM sys.partition_schemes WHERE name = N'ps_stage_month_utc')
BEGIN
  CREATE CLUSTERED INDEX CX_stage_duty_time
    ON stage.duty_log(duty_start_utc, duty_id)
    ON ps_stage_month_utc(duty_start_utc);

  CREATE INDEX IX_stage_duty_crew_start
    ON stage.duty_log(crew_id, duty_start_utc)
    ON ps_stage_month_utc(duty_start_utc);
END
ELSE
BEGIN
  CREATE CLUSTERED INDEX CX_stage_duty_time
    ON stage.duty_log(duty_start_utc, duty_id);

  CREATE INDEX IX_stage_duty_crew_start
    ON stage.duty_log(crew_id, duty_start_utc);
END
GO

-- By flight leg (not partition-aligned: key lacks partitioning column)
CREATE INDEX IX_stage_duty_leg
  ON stage.duty_log(flight_leg_id)
  INCLUDE (crew_id, duty_start_utc, duty_end_utc);
GO

/* -------------------------------------------------------------
   6) Precomputed compliance windows (one row per crew)
   ------------------------------------------------------------- */
CREATE TABLE stage.compliance_windows
(
  crew_id                      BIGINT        NOT NULL
    CONSTRAINT PK_stage_compliance PRIMARY KEY,
  as_of_utc                    DATETIME2(3)  NOT NULL,
  -- Pilot rolling flight hours (FLIGHT duty only upstream):
  hrs_168                      DECIMAL(10,2) NOT NULL,
  hrs_672                      DECIMAL(10,2) NOT NULL,
  hrs_365                      DECIMAL(10,2) NOT NULL,
  -- Fairness (additional windows):
  hrs_40                       DECIMAL(10,2) NOT NULL,
  hrs_7                        DECIMAL(10,2) NOT NULL,
  hrs_28                       DECIMAL(10,2) NOT NULL,
  -- FA constraints (current span & last rest where applicable):
  fa_duty_span_domestic        DECIMAL(10,2) NOT NULL,
  fa_duty_span_international   DECIMAL(10,2) NOT NULL,
  fa_last_rest_hrs             DECIMAL(10,2) NULL
);
GO

CREATE INDEX IX_stage_comp_asof
  ON stage.compliance_windows(as_of_utc);
GO

CREATE INDEX IX_stage_comp_pilot
  ON stage.compliance_windows(hrs_168, hrs_672, hrs_365);
GO
