-- ============================================
-- rpt.current_in_flight
-- ============================================
IF OBJECT_ID('rpt.current_in_flight','V') IS NOT NULL
  DROP VIEW rpt.current_in_flight;
GO
CREATE VIEW rpt.current_in_flight AS
SELECT
    a.flight_leg_id,
    f.airline,
    f.flight_no,
    fl.dep_airport_id,
    fl.arr_airport_id,
    cm.crew_id,
    cm.role,
    cm.seniority
FROM   prod.crew_assignment AS a
JOIN   prod.flight_leg      AS fl ON fl.flight_leg_id = a.flight_leg_id
JOIN   prod.flight          AS f  ON f.flight_id      = fl.flight_id
JOIN   prod.crew_member     AS cm ON cm.crew_id       = a.crew_id
WHERE  fl.leg_status = 'IN_AIR'
  AND  SYSUTCDATETIME() BETWEEN fl.std_utc
                           AND COALESCE(fl.sta_utc, DATEADD(HOUR, 12, fl.std_utc));
GO

-- ============================================
-- rpt.compliance_status
-- ============================================
IF OBJECT_ID('rpt.compliance_status','V') IS NOT NULL
  DROP VIEW rpt.compliance_status;
GO
CREATE VIEW rpt.compliance_status AS
SELECT
    cm.crew_id,
    cm.role,
    cm.seniority,
    cw.hrs_168,
    cw.hrs_672,
    cw.hrs_365,
    CASE
      WHEN cm.role='PILOT' AND (cw.hrs_168>60 OR cw.hrs_672>190 OR cw.hrs_365>1000) THEN 'EXCEEDED'
      WHEN cm.role='PILOT' AND (cw.hrs_168 BETWEEN 55 AND 60 OR cw.hrs_672 BETWEEN 180 AND 190 OR cw.hrs_365 BETWEEN 980 AND 1000) THEN 'AT_RISK'
    END AS pilot_status,
    CASE
      WHEN cm.role='FA' AND (cw.fa_duty_span_domestic>14 OR cw.fa_duty_span_international>20 OR cw.fa_last_rest_hrs<9) THEN 'EXCEEDED'
      WHEN cm.role='FA' AND (cw.fa_duty_span_domestic BETWEEN 13 AND 14 OR cw.fa_duty_span_international BETWEEN 19 AND 20 OR cw.fa_last_rest_hrs BETWEEN 9 AND 10) THEN 'AT_RISK'
    END AS fa_status
FROM stage.compliance_windows AS cw
JOIN prod.crew_member        AS cm ON cm.crew_id = cw.crew_id;
GO

-- ============================================
-- rpt.hr_monthly_hours
-- ============================================
IF OBJECT_ID('rpt.hr_monthly_hours','V') IS NOT NULL
  DROP VIEW rpt.hr_monthly_hours;
GO
CREATE VIEW rpt.hr_monthly_hours AS
SELECT
    cm.crew_id,
    CONVERT(date, DATEFROMPARTS(YEAR(dl.duty_start_utc), MONTH(dl.duty_start_utc), 1)) AS month_utc,
    SUM(DATEDIFF(MINUTE, dl.duty_start_utc, dl.duty_end_utc))/60.0 AS hours_worked,
    MIN(dl.duty_start_utc) AS first_shift_utc,
    MAX(dl.duty_end_utc)   AS last_shift_utc
FROM   prod.duty_log   AS dl
JOIN   prod.crew_member AS cm ON cm.crew_id = dl.crew_id
GROUP BY
    cm.crew_id,
    DATEFROMPARTS(YEAR(dl.duty_start_utc), MONTH(dl.duty_start_utc), 1);
GO
