-- ======================================================================
-- PROD LAYER - 20_tables.sql  (create-if-missing; non-destructive)
-- ======================================================================

-- prod.airport
IF OBJECT_ID('prod.airport','U') IS NULL
BEGIN
CREATE TABLE prod.airport
(
  airport_id  CHAR(3)       NOT NULL CONSTRAINT PK_prod_airport PRIMARY KEY,
  name        NVARCHAR(100) NULL,
  tz_iana     NVARCHAR(64)  NOT NULL,
  country     NVARCHAR(64)  NULL
);
END
GO

-- (Optional) Always Encrypted keys placeholders (leave as-is or remove if not used)
IF NOT EXISTS (SELECT 1 FROM sys.column_master_keys WHERE name = N'CMK_Local')
BEGIN
  CREATE COLUMN MASTER KEY CMK_Local
  WITH (KEY_STORE_PROVIDER_NAME = N'MSSQL_CERTIFICATE_STORE',
        KEY_PATH = N'CurrentUser/my/<ThumbprintHere>');
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.column_encryption_keys WHERE name = N'CEK_SSN')
BEGIN
  CREATE COLUMN ENCRYPTION KEY CEK_SSN
  WITH VALUES (COLUMN_MASTER_KEY = CMK_Local,
               ALGORITHM = 'RSA_OAEP',
               ENCRYPTED_VALUE = 0x01);
END
GO
-- NOTE: Column encryption on table columns is intentionally NOT used inline
-- to avoid parser errors on environments without AE support.

-- prod.crew_member
IF OBJECT_ID('prod.crew_member','U') IS NULL
BEGIN
CREATE TABLE prod.crew_member
(
  crew_id          BIGINT        IDENTITY(1,1) NOT NULL CONSTRAINT PK_prod_crew PRIMARY KEY,
  first_name       NVARCHAR(60)  NOT NULL,
  last_name        NVARCHAR(60)  NOT NULL,
  -- SSN stored as plain NVARCHAR here; enable AE separately if needed
  ssn              NVARCHAR(11)  COLLATE Latin1_General_BIN2 NOT NULL,
  role             CHAR(5)       NOT NULL CHECK (role IN ('PILOT','FA')),
  seniority        TINYINT       NOT NULL CHECK (seniority IN (1,2,3)),
  base_airport_id  CHAR(3)       NOT NULL REFERENCES prod.airport(airport_id)
);
CREATE INDEX IX_prod_crew_base_role
  ON prod.crew_member(base_airport_id, role, seniority) INCLUDE (first_name, last_name);
END
GO

-- prod.flight
IF OBJECT_ID('prod.flight','U') IS NULL
BEGIN
CREATE TABLE prod.flight
(
  flight_id BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_prod_flight PRIMARY KEY,
  airline   NVARCHAR(16) NOT NULL,
  flight_no NVARCHAR(16) NOT NULL
);
END
GO

-- prod.flight_leg
IF OBJECT_ID('prod.flight_leg','U') IS NULL
BEGIN
CREATE TABLE prod.flight_leg
(
  flight_leg_id   BIGINT        IDENTITY(1,1) NOT NULL CONSTRAINT PK_prod_flight_leg PRIMARY KEY,
  flight_id       BIGINT        NOT NULL REFERENCES prod.flight(flight_id),
  dep_airport_id  CHAR(3)       NOT NULL REFERENCES prod.airport(airport_id),
  arr_airport_id  CHAR(3)       NOT NULL REFERENCES prod.airport(airport_id),
  std_utc         DATETIME2(3)  NOT NULL,
  sta_utc         DATETIME2(3)  NULL,
  leg_status      VARCHAR(12)   NOT NULL CONSTRAINT DF_prod_leg_status DEFAULT('SCHEDULED')
                                 CHECK (leg_status IN ('SCHEDULED','IN_AIR','LANDED','CANCELLED')),
  is_international AS (CASE WHEN dep_airport_id <> arr_airport_id THEN CONVERT(bit,1) ELSE CONVERT(bit,0) END) PERSISTED,
  CONSTRAINT CK_prod_leg_time CHECK (sta_utc IS NULL OR sta_utc > std_utc)
);

CREATE INDEX IX_prod_leg_flight_time ON prod.flight_leg(flight_id, std_utc);
CREATE INDEX IX_prod_leg_status_time ON prod.flight_leg(leg_status, std_utc);
CREATE UNIQUE INDEX UX_prod_leg_natural ON prod.flight_leg (flight_id, std_utc, dep_airport_id, arr_airport_id);
END
GO

-- prod.crew_assignment
IF OBJECT_ID('prod.crew_assignment','U') IS NULL
BEGIN
CREATE TABLE prod.crew_assignment
(
  assignment_id BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_prod_assignment PRIMARY KEY,
  flight_leg_id BIGINT      NOT NULL REFERENCES prod.flight_leg(flight_leg_id),
  crew_id       BIGINT      NOT NULL REFERENCES prod.crew_member(crew_id),
  crew_role     CHAR(5)     NOT NULL CHECK (crew_role IN ('PILOT','FA')),
  assigned_utc  DATETIME2(3) NOT NULL CONSTRAINT DF_prod_assignment_assigned DEFAULT SYSUTCDATETIME(),
  CONSTRAINT UQ_prod_assign_leg_crew UNIQUE (flight_leg_id, crew_id)
);
CREATE INDEX IX_prod_assign_leg_role ON prod.crew_assignment(flight_leg_id, crew_role) INCLUDE (crew_id);
END
GO

-- prod.roster_constraints
IF OBJECT_ID('prod.roster_constraints','U') IS NULL
BEGIN
CREATE TABLE prod.roster_constraints
(
  constraint_name NVARCHAR(64) NOT NULL CONSTRAINT PK_prod_roster_constraints PRIMARY KEY,
  value_int       INT          NULL,
  value_text      NVARCHAR(128) NULL
);
IF NOT EXISTS (SELECT 1 FROM prod.roster_constraints WHERE constraint_name='min_pilots')
  INSERT INTO prod.roster_constraints(constraint_name, value_int) VALUES ('min_pilots', 2);
IF NOT EXISTS (SELECT 1 FROM prod.roster_constraints WHERE constraint_name='min_pilots_senior')
  INSERT INTO prod.roster_constraints(constraint_name, value_int) VALUES ('min_pilots_senior', 1);
IF NOT EXISTS (SELECT 1 FROM prod.roster_constraints WHERE constraint_name='min_fa')
  INSERT INTO prod.roster_constraints(constraint_name, value_int) VALUES ('min_fa', 3);
IF NOT EXISTS (SELECT 1 FROM prod.roster_constraints WHERE constraint_name='min_fa_senior')
  INSERT INTO prod.roster_constraints(constraint_name, value_int) VALUES ('min_fa_senior', 1);
END
GO

IF OBJECT_ID('prod.duty_log','U') IS NULL
BEGIN
  CREATE TABLE prod.duty_log
  (
    duty_id        BIGINT        IDENTITY(1,1) NOT NULL,
    crew_id        BIGINT        NOT NULL REFERENCES prod.crew_member(crew_id),
    duty_type      VARCHAR(16)   NOT NULL,
    duty_start_utc DATETIME2(3)  NOT NULL,
    duty_end_utc   DATETIME2(3)  NOT NULL,
    flight_leg_id  BIGINT        NULL REFERENCES prod.flight_leg(flight_leg_id),
    CONSTRAINT CK_prod_duty_time CHECK (duty_end_utc > duty_start_utc)
  ) ON ps_prod_month_utc(duty_start_utc);

  -- PRIMARY KEY must be NONCLUSTERED and NON-ALIGNED (put ON [PRIMARY])
  ALTER TABLE prod.duty_log
    ADD CONSTRAINT PK_prod_duty PRIMARY KEY NONCLUSTERED (duty_id) ON [PRIMARY];

  -- Clustered index aligned to partitioning column
  CREATE CLUSTERED INDEX CX_prod_duty_time
    ON prod.duty_log(duty_start_utc, duty_id)
    ON ps_prod_month_utc(duty_start_utc);

  -- Unique per crew+start (aligned; includes partition column)
  CREATE UNIQUE INDEX UX_prod_duty_crew_start
    ON prod.duty_log(crew_id, duty_start_utc)
    ON ps_prod_month_utc(duty_start_utc);

  -- Access by leg
  CREATE INDEX IX_prod_duty_leg
    ON prod.duty_log(flight_leg_id) INCLUDE (crew_id, duty_start_utc, duty_end_utc);
END
GO
