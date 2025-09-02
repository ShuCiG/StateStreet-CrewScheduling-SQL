-- stage.airport
IF OBJECT_ID('stage.airport','U') IS NULL
BEGIN
CREATE TABLE stage.airport
(
  airport_id  CHAR(3)       NOT NULL CONSTRAINT PK_stage_airport PRIMARY KEY,
  name        NVARCHAR(100) NULL,
  tz_iana     NVARCHAR(64)  NOT NULL,
  country     NVARCHAR(64)  NULL
);
END
GO

-- stage.crew_member_master
IF OBJECT_ID('stage.crew_member_master','U') IS NULL
BEGIN
CREATE TABLE stage.crew_member_master
(
  crew_id           BIGINT       IDENTITY(1,1) NOT NULL CONSTRAINT PK_stage_crew_master PRIMARY KEY,
  crew_business_id  NVARCHAR(64) NOT NULL,
  CONSTRAINT UQ_stage_crew_master_business UNIQUE (crew_business_id)
);
END
GO

-- stage.crew_member_scd
IF OBJECT_ID('stage.crew_member_scd','U') IS NULL
BEGIN
CREATE TABLE stage.crew_member_scd
(
  scd_id          BIGINT        IDENTITY(1,1) NOT NULL CONSTRAINT PK_stage_crew_scd PRIMARY KEY,
  crew_id         BIGINT        NOT NULL REFERENCES stage.crew_member_master(crew_id),
  first_name      NVARCHAR(60)  NOT NULL,
  last_name       NVARCHAR(60)  NOT NULL,
  role            CHAR(5)       NOT NULL CHECK (role IN ('PILOT','FA')),
  seniority       TINYINT       NOT NULL CHECK (seniority IN (1,2,3)),
  base_airport_id CHAR(3)       NOT NULL REFERENCES stage.airport(airport_id),
  valid_from_utc  DATETIME2(3)  NOT NULL,
  valid_to_utc    DATETIME2(3)  NOT NULL,
  is_current      AS (CASE WHEN valid_to_utc = CONVERT(datetime2(3), '9999-12-31T23:59:59.997') THEN CONVERT(bit,1) ELSE CONVERT(bit,0) END) PERSISTED,
  CONSTRAINT CK_stage_crew_scd_valid CHECK (valid_to_utc > valid_from_utc)
);
CREATE UNIQUE INDEX UX_stage_crew_scd_current ON stage.crew_member_scd(crew_id) WHERE is_current = 1;
CREATE INDEX IX_stage_crew_scd_crew_from_desc ON stage.crew_member_scd(crew_id, valid_from_utc DESC);
CREATE INDEX IX_stage_crew_scd_base ON stage.crew_member_scd(base_airport_id, role, seniority) INCLUDE (crew_id, is_current);
END
GO

-- stage.flight_leg
IF OBJECT_ID('stage.flight_leg','U') IS NULL
BEGIN
CREATE TABLE stage.flight_leg
(
  flight_leg_id   BIGINT        IDENTITY(1,1) NOT NULL CONSTRAINT PK_stage_flight_leg PRIMARY KEY,
  airline         NVARCHAR(16)  NOT NULL,
  flight_no       NVARCHAR(16)  NOT NULL,
  dep_airport_id  CHAR(3)       NOT NULL REFERENCES stage.airport(airport_id),
  arr_airport_id  CHAR(3)       NOT NULL REFERENCES stage.airport(airport_id),
  std_utc         DATETIME2(3)  NOT NULL,
  sta_utc         DATETIME2(3)  NULL,
  is_international BIT          NOT NULL,
  CONSTRAINT CK_stage_flight_leg_time CHECK (sta_utc IS NULL OR sta_utc > std_utc)
);
CREATE UNIQUE INDEX UX_stage_flight_leg_natural ON stage.flight_leg(airline, flight_no, std_utc, dep_airport_id, arr_airport_id);
CREATE INDEX IX_stage_flight_leg_std ON stage.flight_leg(std_utc);
END
GO

-- stage.duty_log
IF OBJECT_ID('stage.duty_log','U') IS NULL
BEGIN
CREATE TABLE stage.duty_log
(
  duty_id        BIGINT        IDENTITY(1,1) NOT NULL CONSTRAINT PK_stage_duty_log PRIMARY KEY,
  crew_id        BIGINT        NOT NULL REFERENCES stage.crew_member_master(crew_id),
  duty_type      VARCHAR(16)   NOT NULL,
  duty_start_utc DATETIME2(3)  NOT NULL,
  duty_end_utc   DATETIME2(3)  NOT NULL,
  flight_leg_id  BIGINT        NULL REFERENCES stage.flight_leg(flight_leg_id),
  CONSTRAINT CK_stage_duty_time CHECK (duty_end_utc > duty_start_utc)
) ON ps_stage_month_utc(duty_start_utc);
CREATE UNIQUE INDEX UX_stage_duty_crew_start ON stage.duty_log(crew_id, duty_start_utc);
CREATE INDEX IX_stage_duty_leg ON stage.duty_log(flight_leg_id) INCLUDE (crew_id, duty_start_utc, duty_end_utc);
END
GO

-- stage.compliance_windows
IF OBJECT_ID('stage.compliance_windows','U') IS NULL
BEGIN
CREATE TABLE stage.compliance_windows
(
  crew_id                      BIGINT        NOT NULL CONSTRAINT PK_stage_compliance PRIMARY KEY,
  as_of_utc                    DATETIME2(3)  NOT NULL,
  hrs_168                      DECIMAL(10,2) NOT NULL,
  hrs_672                      DECIMAL(10,2) NOT NULL,
  hrs_365                      DECIMAL(10,2) NOT NULL,
  hrs_40                       DECIMAL(10,2) NOT NULL,
  hrs_7                        DECIMAL(10,2) NOT NULL,
  hrs_28                       DECIMAL(10,2) NOT NULL,
  fa_duty_span_domestic        DECIMAL(10,2) NOT NULL,
  fa_duty_span_international   DECIMAL(10,2) NOT NULL,
  fa_last_rest_hrs             DECIMAL(10,2) NULL
);
CREATE INDEX IX_stage_comp_asof ON stage.compliance_windows(as_of_utc);
CREATE INDEX IX_stage_comp_pilot ON stage.compliance_windows(hrs_168, hrs_672, hrs_365);
END
GO
