-- flight_leg_events
IF OBJECT_ID('raw.flight_leg_events','U') IS NULL
BEGIN
CREATE TABLE raw.flight_leg_events
(
  raw_id            BIGINT        IDENTITY(1,1) NOT NULL,
  ingested_at_utc   DATETIME2(3)  NOT NULL CONSTRAINT DF_raw_fle_ing DEFAULT SYSUTCDATETIME(),
  ingest_batch_id   UNIQUEIDENTIFIER NOT NULL CONSTRAINT DF_raw_fle_batch DEFAULT NEWID(),
  source_system     NVARCHAR(64)  NOT NULL,
  source_uri        NVARCHAR(512) NULL,
  source_file       NVARCHAR(260) NULL,
  source_row_number INT           NULL,
  payload           NVARCHAR(MAX) NOT NULL,
  CONSTRAINT PK_raw_flight_leg_events PRIMARY KEY NONCLUSTERED (raw_id)
);
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'CX_raw_fle_time' AND object_id = OBJECT_ID('raw.flight_leg_events'))
CREATE CLUSTERED INDEX CX_raw_fle_time
  ON raw.flight_leg_events(ingested_at_utc, raw_id)
  ON ps_raw_month_utc(ingested_at_utc);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_raw_fle_batch' AND object_id = OBJECT_ID('raw.flight_leg_events'))
CREATE NONCLUSTERED INDEX IX_raw_fle_batch
  ON raw.flight_leg_events(ingest_batch_id) INCLUDE (ingested_at_utc, raw_id);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_raw_fle_source_row' AND object_id = OBJECT_ID('raw.flight_leg_events'))
CREATE NONCLUSTERED INDEX IX_raw_fle_source_row
  ON raw.flight_leg_events(source_system, source_file, source_row_number) INCLUDE (ingested_at_utc, raw_id);
GO
IF OBJECT_ID('raw.trg_fle_block_ud','TR') IS NOT NULL DROP TRIGGER raw.trg_fle_block_ud;
GO
CREATE TRIGGER raw.trg_fle_block_ud ON raw.flight_leg_events INSTEAD OF UPDATE, DELETE AS
BEGIN RAISERROR('raw.flight_leg_events is append-only (no UPDATE/DELETE).',16,1); END
GO

-- crew_feed
IF OBJECT_ID('raw.crew_feed','U') IS NULL
BEGIN
CREATE TABLE raw.crew_feed
(
  raw_id            BIGINT        IDENTITY(1,1) NOT NULL,
  ingested_at_utc   DATETIME2(3)  NOT NULL CONSTRAINT DF_raw_cf_ing DEFAULT SYSUTCDATETIME(),
  ingest_batch_id   UNIQUEIDENTIFIER NOT NULL CONSTRAINT DF_raw_cf_batch DEFAULT NEWID(),
  source_system     NVARCHAR(64)  NOT NULL,
  source_uri        NVARCHAR(512) NULL,
  source_file       NVARCHAR(260) NULL,
  source_row_number INT           NULL,
  payload           NVARCHAR(MAX) NOT NULL,
  CONSTRAINT PK_raw_crew_feed PRIMARY KEY NONCLUSTERED (raw_id)
);
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'CX_raw_cf_time' AND object_id = OBJECT_ID('raw.crew_feed'))
CREATE CLUSTERED INDEX CX_raw_cf_time
  ON raw.crew_feed(ingested_at_utc, raw_id)
  ON ps_raw_month_utc(ingested_at_utc);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_raw_cf_batch' AND object_id = OBJECT_ID('raw.crew_feed'))
CREATE NONCLUSTERED INDEX IX_raw_cf_batch
  ON raw.crew_feed(ingest_batch_id) INCLUDE (ingested_at_utc, raw_id);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_raw_cf_source_row' AND object_id = OBJECT_ID('raw.crew_feed'))
CREATE NONCLUSTERED INDEX IX_raw_cf_source_row
  ON raw.crew_feed(source_system, source_file, source_row_number) INCLUDE (ingested_at_utc, raw_id);
GO
IF OBJECT_ID('raw.trg_cf_block_ud','TR') IS NOT NULL DROP TRIGGER raw.trg_cf_block_ud;
GO
CREATE TRIGGER raw.trg_cf_block_ud ON raw.crew_feed INSTEAD OF UPDATE, DELETE AS
BEGIN RAISERROR('raw.crew_feed is append-only (no UPDATE/DELETE).',16,1); END
GO

-- duty_events
IF OBJECT_ID('raw.duty_events','U') IS NULL
BEGIN
CREATE TABLE raw.duty_events
(
  raw_id            BIGINT        IDENTITY(1,1) NOT NULL,
  ingested_at_utc   DATETIME2(3)  NOT NULL CONSTRAINT DF_raw_de_ing DEFAULT SYSUTCDATETIME(),
  ingest_batch_id   UNIQUEIDENTIFIER NOT NULL CONSTRAINT DF_raw_de_batch DEFAULT NEWID(),
  source_system     NVARCHAR(64)  NOT NULL,
  source_uri        NVARCHAR(512) NULL,
  source_file       NVARCHAR(260) NULL,
  source_row_number INT           NULL,
  payload           NVARCHAR(MAX) NOT NULL,
  CONSTRAINT PK_raw_duty_events PRIMARY KEY NONCLUSTERED (raw_id)
);
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'CX_raw_de_time' AND object_id = OBJECT_ID('raw.duty_events'))
CREATE CLUSTERED INDEX CX_raw_de_time
  ON raw.duty_events(ingested_at_utc, raw_id)
  ON ps_raw_month_utc(ingested_at_utc);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_raw_de_batch' AND object_id = OBJECT_ID('raw.duty_events'))
CREATE NONCLUSTERED INDEX IX_raw_de_batch
  ON raw.duty_events(ingest_batch_id) INCLUDE (ingested_at_utc, raw_id);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_raw_de_source_row' AND object_id = OBJECT_ID('raw.duty_events'))
CREATE NONCLUSTERED INDEX IX_raw_de_source_row
  ON raw.duty_events(source_system, source_file, source_row_number) INCLUDE (ingested_at_utc, raw_id);
GO
IF OBJECT_ID('raw.trg_de_block_ud','TR') IS NOT NULL DROP TRIGGER raw.trg_de_block_ud;
GO
CREATE TRIGGER raw.trg_de_block_ud ON raw.duty_events INSTEAD OF UPDATE, DELETE AS
BEGIN RAISERROR('raw.duty_events is append-only (no UPDATE/DELETE).',16,1); END
GO

-- airport_ref
IF OBJECT_ID('raw.airport_ref','U') IS NULL
BEGIN
CREATE TABLE raw.airport_ref
(
  raw_id            BIGINT        IDENTITY(1,1) NOT NULL,
  ingested_at_utc   DATETIME2(3)  NOT NULL CONSTRAINT DF_raw_ar_ing DEFAULT SYSUTCDATETIME(),
  ingest_batch_id   UNIQUEIDENTIFIER NOT NULL CONSTRAINT DF_raw_ar_batch DEFAULT NEWID(),
  source_system     NVARCHAR(64)  NOT NULL,
  source_uri        NVARCHAR(512) NULL,
  source_file       NVARCHAR(260) NULL,
  source_row_number INT           NULL,
  payload           NVARCHAR(MAX) NOT NULL,
  CONSTRAINT PK_raw_airport_ref PRIMARY KEY NONCLUSTERED (raw_id)
);
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'CX_raw_ar_time' AND object_id = OBJECT_ID('raw.airport_ref'))
CREATE CLUSTERED INDEX CX_raw_ar_time
  ON raw.airport_ref(ingested_at_utc, raw_id)
  ON ps_raw_month_utc(ingested_at_utc);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_raw_ar_batch' AND object_id = OBJECT_ID('raw.airport_ref'))
CREATE NONCLUSTERED INDEX IX_raw_ar_batch
  ON raw.airport_ref(ingest_batch_id) INCLUDE (ingested_at_utc, raw_id);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_raw_ar_source_row' AND object_id = OBJECT_ID('raw.airport_ref'))
CREATE NONCLUSTERED INDEX IX_raw_ar_source_row
  ON raw.airport_ref(source_system, source_file, source_row_number) INCLUDE (ingested_at_utc, raw_id);
GO
IF OBJECT_ID('raw.trg_ar_block_ud','TR') IS NOT NULL DROP TRIGGER raw.trg_ar_block_ud;
GO
CREATE TRIGGER raw.trg_ar_block_ud ON raw.airport_ref INSTEAD OF UPDATE, DELETE AS
BEGIN RAISERROR('raw.airport_ref is append-only (no UPDATE/DELETE).',16,1); END
GO
