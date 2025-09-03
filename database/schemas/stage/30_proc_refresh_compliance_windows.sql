IF OBJECT_ID('stage.usp_refresh_compliance_windows','P') IS NOT NULL
    DROP PROCEDURE stage.usp_refresh_compliance_windows;
GO

CREATE PROCEDURE stage.usp_refresh_compliance_windows
  @as_of_utc   DATETIME2(3) = NULL,
  @crew_id     BIGINT       = NULL
AS
BEGIN
  SET NOCOUNT ON;

  IF @as_of_utc IS NULL SET @as_of_utc = SYSUTCDATETIME();

  DECLARE @w168_start DATETIME2(3) = DATEADD(HOUR, -168, @as_of_utc);
  DECLARE @w672_start DATETIME2(3) = DATEADD(HOUR, -672, @as_of_utc);
  DECLARE @w365_start DATETIME2(3) = DATEADD(DAY,  -365, @as_of_utc);
  DECLARE @w40_start  DATETIME2(3) = DATEADD(HOUR,  -40, @as_of_utc);
  DECLARE @w7_start   DATETIME2(3) = DATEADD(DAY,    -7, @as_of_utc);
  DECLARE @w28_start  DATETIME2(3) = DATEADD(DAY,   -28, @as_of_utc);

  WITH crews AS (
    SELECT DISTINCT dl.crew_id
    FROM stage.duty_log dl
    WHERE dl.duty_start_utc <= @as_of_utc
      AND dl.duty_end_utc   >= @w365_start
      AND (@crew_id IS NULL OR dl.crew_id = @crew_id)
  ),
  duty AS (
    SELECT c.crew_id,
           dl.duty_type,
           CASE WHEN dl.duty_end_utc   <= @as_of_utc THEN dl.duty_end_utc ELSE @as_of_utc END AS duty_end_clip,
           CASE WHEN dl.duty_start_utc >= @w365_start THEN dl.duty_start_utc ELSE @w365_start END AS duty_start_clip
    FROM crews c
    JOIN stage.duty_log dl ON dl.crew_id = c.crew_id
    WHERE dl.duty_end_utc   > @w365_start
      AND dl.duty_start_utc < @as_of_utc
  ),
  spans AS (
    SELECT
      crew_id,
      duty_type,
      SUM(
        CASE WHEN duty_end_clip > @w168_start
             THEN DATEDIFF(MINUTE,
                           CASE WHEN duty_start_clip > @w168_start THEN duty_start_clip ELSE @w168_start END,
                           CASE WHEN duty_end_clip   < @as_of_utc   THEN duty_end_clip   ELSE @as_of_utc   END)
             ELSE 0 END
      )/60.0 AS hrs_168,
      SUM(
        CASE WHEN duty_end_clip > @w672_start
             THEN DATEDIFF(MINUTE,
                           CASE WHEN duty_start_clip > @w672_start THEN duty_start_clip ELSE @w672_start END,
                           CASE WHEN duty_end_clip   < @as_of_utc   THEN duty_end_clip   ELSE @as_of_utc   END)
             ELSE 0 END
      )/60.0 AS hrs_672,
      SUM(
        CASE WHEN duty_end_clip > @w365_start
             THEN DATEDIFF(MINUTE,
                           CASE WHEN duty_start_clip > @w365_start THEN duty_start_clip ELSE @w365_start END,
                           CASE WHEN duty_end_clip   < @as_of_utc   THEN duty_end_clip   ELSE @as_of_utc   END)
             ELSE 0 END
      )/60.0 AS hrs_365,
      SUM(
        CASE WHEN duty_end_clip > @w40_start
             THEN DATEDIFF(MINUTE,
                           CASE WHEN duty_start_clip > @w40_start THEN duty_start_clip ELSE @w40_start END,
                           CASE WHEN duty_end_clip   < @as_of_utc  THEN duty_end_clip   ELSE @as_of_utc  END)
             ELSE 0 END
      )/60.0 AS hrs_40,
      SUM(
        CASE WHEN duty_end_clip > @w7_start
             THEN DATEDIFF(MINUTE,
                           CASE WHEN duty_start_clip > @w7_start THEN duty_start_clip ELSE @w7_start END,
                           CASE WHEN duty_end_clip   < @as_of_utc THEN duty_end_clip   ELSE @as_of_utc END)
             ELSE 0 END
      )/60.0 AS hrs_7,
      SUM(
        CASE WHEN duty_end_clip > @w28_start
             THEN DATEDIFF(MINUTE,
                           CASE WHEN duty_start_clip > @w28_start THEN duty_start_clip ELSE @w28_start END,
                           CASE WHEN duty_end_clip   < @as_of_utc  THEN duty_end_clip   ELSE @as_of_utc  END)
             ELSE 0 END
      )/60.0 AS hrs_28
    FROM duty
    GROUP BY crew_id, duty_type
  ),
  pilot AS (
    SELECT crew_id,
           SUM(CASE WHEN duty_type='FLIGHT' THEN hrs_168 ELSE 0 END) AS p_hrs_168,
           SUM(CASE WHEN duty_type='FLIGHT' THEN hrs_672 ELSE 0 END) AS p_hrs_672,
           SUM(CASE WHEN duty_type='FLIGHT' THEN hrs_365 ELSE 0 END) AS p_hrs_365,
           SUM(CASE WHEN duty_type='FLIGHT' THEN hrs_40  ELSE 0 END) AS p_hrs_40,
           SUM(CASE WHEN duty_type='FLIGHT' THEN hrs_7   ELSE 0 END) AS p_hrs_7,
           SUM(CASE WHEN duty_type='FLIGHT' THEN hrs_28  ELSE 0 END) AS p_hrs_28
    FROM spans
    GROUP BY crew_id
  ),
  last_duty AS (
    SELECT crew_id,
           MAX(duty_end_utc) AS last_duty_end_utc,
           MAX(CASE WHEN duty_end_utc <= @as_of_utc THEN duty_start_utc END) AS last_duty_start_utc,
           MAX(CASE WHEN duty_start_utc <= @as_of_utc AND duty_end_utc >= @as_of_utc THEN duty_start_utc END) AS current_duty_start_utc
    FROM stage.duty_log
    WHERE (@crew_id IS NULL OR crew_id=@crew_id)
    GROUP BY crew_id
  ),
  fa_span AS (
    SELECT
      ld.crew_id,
      CAST(CASE WHEN ld.current_duty_start_utc IS NOT NULL
                THEN DATEDIFF(MINUTE, ld.current_duty_start_utc, @as_of_utc)/60.0
                ELSE 0 END AS DECIMAL(10,2)) AS fa_current_duty_span_hours,
      CAST(CASE WHEN ld.current_duty_start_utc IS NULL AND ld.last_duty_end_utc IS NOT NULL
                THEN DATEDIFF(MINUTE, ld.last_duty_end_utc, @as_of_utc)/60.0
                ELSE CASE WHEN ld.current_duty_start_utc IS NOT NULL THEN 0 ELSE NULL END END
                AS DECIMAL(10,2)) AS fa_last_rest_hrs
    FROM last_duty ld
  ),
  fa_dom_int AS (
    SELECT
      f.crew_id,
      CASE WHEN EXISTS (
             SELECT 1
             FROM stage.duty_log dl
             JOIN stage.flight_leg fl ON fl.flight_leg_id = dl.flight_leg_id
             WHERE dl.crew_id = f.crew_id
               AND ld.current_duty_start_utc IS NOT NULL
               AND dl.duty_start_utc >= ld.current_duty_start_utc
               AND dl.duty_end_utc   <= @as_of_utc
               AND fl.is_international = 1
           )
           THEN f.fa_current_duty_span_hours ELSE 0 END AS fa_duty_span_international,
      CASE WHEN EXISTS (
             SELECT 1
             FROM stage.duty_log dl
             LEFT JOIN stage.flight_leg fl ON fl.flight_leg_id = dl.flight_leg_id
             WHERE dl.crew_id = f.crew_id
               AND ld.current_duty_start_utc IS NOT NULL
               AND dl.duty_start_utc >= ld.current_duty_start_utc
               AND dl.duty_end_utc   <= @as_of_utc
               AND (fl.flight_leg_id IS NULL OR fl.is_international = 0)
           )
           THEN f.fa_current_duty_span_hours ELSE 0 END AS fa_duty_span_domestic,
      f.fa_last_rest_hrs
    FROM fa_span f
    LEFT JOIN last_duty ld ON ld.crew_id = f.crew_id
  ),
  payload AS (
    SELECT
      COALESCE(p.crew_id, d.crew_id) AS crew_id,
      @as_of_utc AS as_of_utc,
      CAST(ISNULL(p.p_hrs_168,0) AS DECIMAL(10,2)) AS hrs_168,
      CAST(ISNULL(p.p_hrs_672,0) AS DECIMAL(10,2)) AS hrs_672,
      CAST(ISNULL(p.p_hrs_365,0) AS DECIMAL(10,2)) AS hrs_365,
      CAST(ISNULL(p.p_hrs_40 ,0) AS DECIMAL(10,2)) AS hrs_40,
      CAST(ISNULL(p.p_hrs_7  ,0) AS DECIMAL(10,2)) AS hrs_7,
      CAST(ISNULL(p.p_hrs_28 ,0) AS DECIMAL(10,2)) AS hrs_28,
      CAST(ISNULL(d.fa_duty_span_domestic,0)      AS DECIMAL(10,2)) AS fa_duty_span_domestic,
      CAST(ISNULL(d.fa_duty_span_international,0) AS DECIMAL(10,2)) AS fa_duty_span_international,
      CAST(d.fa_last_rest_hrs AS DECIMAL(10,2)) AS fa_last_rest_hrs
    FROM pilot p
    FULL JOIN fa_dom_int d ON d.crew_id = p.crew_id
  )
  MERGE stage.compliance_windows AS T
  USING payload AS S
  ON T.crew_id = S.crew_id
  WHEN MATCHED THEN UPDATE SET
     as_of_utc                   = S.as_of_utc,
     hrs_168                     = S.hrs_168,
     hrs_672                     = S.hrs_672,
     hrs_365                     = S.hrs_365,
     hrs_40                      = S.hrs_40,
     hrs_7                       = S.hrs_7,
     hrs_28                      = S.hrs_28,
     fa_duty_span_domestic       = S.fa_duty_span_domestic,
     fa_duty_span_international  = S.fa_duty_span_international,
     fa_last_rest_hrs            = S.fa_last_rest_hrs
  WHEN NOT MATCHED THEN INSERT
     (crew_id, as_of_utc, hrs_168, hrs_672, hrs_365, hrs_40, hrs_7, hrs_28,
      fa_duty_span_domestic, fa_duty_span_international, fa_last_rest_hrs)
  VALUES
     (S.crew_id, S.as_of_utc, S.hrs_168, S.hrs_672, S.hrs_365, S.hrs_40, S.hrs_7, S.hrs_28,
      S.fa_duty_span_domestic, S.fa_duty_span_international, S.fa_last_rest_hrs);
END
GO
