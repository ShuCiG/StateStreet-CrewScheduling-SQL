IF NOT EXISTS (SELECT 1 FROM sys.partition_functions WHERE name = N'pf_stage_month_utc')
BEGIN
  EXEC('CREATE PARTITION FUNCTION pf_stage_month_utc (datetime2(3)) AS RANGE RIGHT FOR VALUES
  (
    ''2025-01-01T00:00:00'',''2025-02-01T00:00:00'',''2025-03-01T00:00:00'',
    ''2025-04-01T00:00:00'',''2025-05-01T00:00:00'',''2025-06-01T00:00:00'',
    ''2025-07-01T00:00:00'',''2025-08-01T00:00:00'',''2025-09-01T00:00:00'',
    ''2025-10-01T00:00:00'',''2025-11-01T00:00:00'',''2025-12-01T00:00:00''
  );');
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.partition_schemes WHERE name = N'ps_stage_month_utc')
  EXEC('CREATE PARTITION SCHEME ps_stage_month_utc AS PARTITION pf_stage_month_utc ALL TO ([PRIMARY]);');
GO
