-- In-flight snapshot
IF OBJECT_ID('rpt.current_in_flight_snap','U') IS NULL
BEGIN
CREATE TABLE rpt.current_in_flight_snap
(
  snapshot_utc    DATETIME2(3) NOT NULL,
  flight_leg_id   BIGINT       NOT NULL,
  airline         NVARCHAR(16) NOT NULL,
  flight_no       NVARCHAR(16) NOT NULL,
  dep_airport_id  CHAR(3)      NOT NULL,
  arr_airport_id  CHAR(3)      NOT NULL,
  crew_id         BIGINT       NOT NULL,
  role            CHAR(5)      NOT NULL,
  seniority       TINYINT      NOT NULL,
  CONSTRAINT PK_rpt_inflight_snap PRIMARY KEY (snapshot_utc, flight_leg_id, crew_id)
);
CREATE INDEX IX_rpt_inflight_snap_leg  ON rpt.current_in_flight_snap (flight_leg_id);
CREATE INDEX IX_rpt_inflight_snap_crew ON rpt.current_in_flight_snap (crew_id);
END
GO

-- Compliance snapshot
IF OBJECT_ID('rpt.compliance_status_snap','U') IS NULL
BEGIN
CREATE TABLE rpt.compliance_status_snap
(
  snapshot_utc    DATETIME2(3) NOT NULL,
  crew_id         BIGINT       NOT NULL,
  role            CHAR(5)      NOT NULL,
  seniority       TINYINT      NOT NULL,
  hrs_168         DECIMAL(10,2) NOT NULL,
  hrs_672         DECIMAL(10,2) NOT NULL,
  hrs_365         DECIMAL(10,2) NOT NULL,
  pilot_status    VARCHAR(16)   NULL,
  fa_status       VARCHAR(16)   NULL,
  CONSTRAINT PK_rpt_compliance_snap PRIMARY KEY (snapshot_utc, crew_id)
);
CREATE INDEX IX_rpt_compliance_status ON rpt.compliance_status_snap (pilot_status, fa_status);
END
GO

-- HR monthly hours snapshot
IF OBJECT_ID('rpt.hr_monthly_hours_snap','U') IS NULL
BEGIN
CREATE TABLE rpt.hr_monthly_hours_snap
(
  snapshot_utc    DATETIME2(3) NOT NULL,
  crew_id         BIGINT       NOT NULL,
  month_utc       DATE         NOT NULL,
  hours_worked    DECIMAL(10,2) NOT NULL,
  first_shift_utc DATETIME2(3)  NULL,
  last_shift_utc  DATETIME2(3)  NULL,
  CONSTRAINT PK_rpt_hr_monthly_snap PRIMARY KEY (snapshot_utc, crew_id, month_utc)
);
CREATE INDEX IX_rpt_hr_monthly_month ON rpt.hr_monthly_hours_snap (month_utc);
END
GO
