/* ==========================================================================
   BULK SEED (crew, flights, assignments) ~20+ crews & 20 legs
   - Idempotent where reasonable (checks by natural keys)
   - Requires prior deployment of schemas, tables, procs & views
   ========================================================================== */
SET NOCOUNT ON;
DECLARE @now DATETIME2(3) = SYSUTCDATETIME();
DECLARE @max_dt DATETIME2(3) = CONVERT(DATETIME2(3), '9999-12-31T23:59:59.997', 121);

/* ---------------- Airports (ensure) ---------------- */
IF NOT EXISTS (SELECT 1 FROM prod.airport WHERE airport_id='JFK')
  INSERT INTO prod.airport(airport_id,name,tz_iana,country) VALUES ('JFK','John F. Kennedy Intl','America/New_York','US');
IF NOT EXISTS (SELECT 1 FROM prod.airport WHERE airport_id='BOS')
  INSERT INTO prod.airport(airport_id,name,tz_iana,country) VALUES ('BOS','Logan Intl','America/New_York','US');
IF NOT EXISTS (SELECT 1 FROM prod.airport WHERE airport_id='LHR')
  INSERT INTO prod.airport(airport_id,name,tz_iana,country) VALUES ('LHR','Heathrow','Europe/London','UK');

IF NOT EXISTS (SELECT 1 FROM stage.airport WHERE airport_id='JFK')
  INSERT INTO stage.airport(airport_id,name,tz_iana,country) VALUES ('JFK','John F. Kennedy Intl','America/New_York','US');
IF NOT EXISTS (SELECT 1 FROM stage.airport WHERE airport_id='BOS')
  INSERT INTO stage.airport(airport_id,name,tz_iana,country) VALUES ('BOS','Logan Intl','America/New_York','US');
IF NOT EXISTS (SELECT 1 FROM stage.airport WHERE airport_id='LHR')
  INSERT INTO stage.airport(airport_id,name,tz_iana,country) VALUES ('LHR','Heathrow','Europe/London','UK');

/* ---------------- Seed additional CREW ---------------- */
-- Pilots to add (first_name, last_name, seniority, base)
DECLARE @Pilots TABLE(first_name NVARCHAR(60), last_name NVARCHAR(60), seniority TINYINT, base CHAR(3));
INSERT INTO @Pilots VALUES
('Carl','Captain',3,'JFK'),
('Eve','Eagle',3,'BOS'),
('Dan','Delta',2,'JFK'),
('Ian','Iron',1,'BOS'),
('Nick','Nimbus',1,'JFK');

-- FAs to add
DECLARE @FAs TABLE(first_name NVARCHAR(60), last_name NVARCHAR(60), seniority TINYINT, base CHAR(3));
INSERT INTO @FAs VALUES
('Sara','Sierra',3,'JFK'),
('Tia','Tango',3,'BOS'),
('Uma','Unity',3,'LHR'),
('Vera','Victor',1,'JFK'),
('Wendy','Whiskey',1,'BOS'),
('Xena','Xray',1,'LHR'),
('Yara','Yankee',1,'JFK'),
('Zoe','Zulu',1,'BOS'),
('Nina','November',1,'LHR'),
('Lia','Lima',1,'JFK'),
('Mia','Mike',1,'BOS'),
('Ola','Oscar',1,'JFK');

-- Insert pilots (skip if name exists)
INSERT INTO prod.crew_member(first_name,last_name,ssn,role,seniority,base_airport_id)
SELECT p.first_name, p.last_name,
       CONCAT(CONVERT(VARCHAR(3), ABS(CHECKSUM(p.first_name+p.last_name)) % 900 + 100), '-',
              CONVERT(VARCHAR(2), ABS(CHECKSUM(p.first_name)) % 90 + 10), '-',
              CONVERT(VARCHAR(4), ABS(CHECKSUM(p.last_name)) % 9000 + 1000)),
       'PILOT', p.seniority, p.base
FROM @Pilots p
WHERE NOT EXISTS (SELECT 1 FROM prod.crew_member c WHERE c.first_name=p.first_name AND c.last_name=p.last_name);

-- Insert FAs
INSERT INTO prod.crew_member(first_name,last_name,ssn,role,seniority,base_airport_id)
SELECT f.first_name, f.last_name,
       CONCAT(CONVERT(VARCHAR(3), ABS(CHECKSUM(f.first_name+f.last_name)) % 900 + 100), '-',
              CONVERT(VARCHAR(2), ABS(CHECKSUM(f.first_name)) % 90 + 10), '-',
              CONVERT(VARCHAR(4), ABS(CHECKSUM(f.last_name)) % 9000 + 1000)),
       'FA', f.seniority, f.base
FROM @FAs f
WHERE NOT EXISTS (SELECT 1 FROM prod.crew_member c WHERE c.first_name=f.first_name AND c.last_name=f.last_name);

-- Sync stage.crew_member_master (align IDs)
SET IDENTITY_INSERT stage.crew_member_master ON;
INSERT INTO stage.crew_member_master(crew_id, crew_business_id)
SELECT c.crew_id, CONCAT('EMP-', c.crew_id)
FROM prod.crew_member c
WHERE NOT EXISTS (SELECT 1 FROM stage.crew_member_master m WHERE m.crew_id=c.crew_id);
SET IDENTITY_INSERT stage.crew_member_master OFF;

-- Ensure SCD current rows in stage for all crew
INSERT INTO stage.crew_member_scd(crew_id, first_name, last_name, role, seniority, base_airport_id, valid_from_utc, valid_to_utc)
SELECT c.crew_id, c.first_name, c.last_name, c.role, c.seniority, c.base_airport_id, DATEADD(DAY,-200,@now), @max_dt
FROM prod.crew_member c
WHERE NOT EXISTS (
  SELECT 1 FROM stage.crew_member_scd s
  WHERE s.crew_id = c.crew_id AND s.valid_to_utc = @max_dt
);

DECLARE @crew_total INT; SET @crew_total = (SELECT COUNT(*) FROM prod.crew_member);
PRINT CONCAT('Crew totals: ', @crew_total);

/* ---------------- Stage duties for compliance ---------------- */
IF NOT EXISTS (SELECT 1 FROM stage.flight_leg WHERE airline='SS' AND flight_no='9001')
  INSERT INTO stage.flight_leg(airline,flight_no,dep_airport_id,arr_airport_id,std_utc,sta_utc,is_international)
  VALUES ('SS','9001','JFK','BOS', DATEADD(HOUR,-30,@now), DATEADD(HOUR,-28,@now), 0);
IF NOT EXISTS (SELECT 1 FROM stage.flight_leg WHERE airline='SS' AND flight_no='9002')
  INSERT INTO stage.flight_leg(airline,flight_no,dep_airport_id,arr_airport_id,std_utc,sta_utc,is_international)
  VALUES ('SS','9002','BOS','JFK', DATEADD(HOUR,-26,@now), DATEADD(HOUR,-24,@now), 0);
IF NOT EXISTS (SELECT 1 FROM stage.flight_leg WHERE airline='SS' AND flight_no='9003')
  INSERT INTO stage.flight_leg(airline,flight_no,dep_airport_id,arr_airport_id,std_utc,sta_utc,is_international)
  VALUES ('SS','9003','JFK','LHR', DATEADD(HOUR,-50,@now), DATEADD(HOUR,-44,@now), 1);

DECLARE @leg9001 BIGINT = (SELECT TOP 1 flight_leg_id FROM stage.flight_leg WHERE airline='SS' AND flight_no='9001');
DECLARE @leg9002 BIGINT = (SELECT TOP 1 flight_leg_id FROM stage.flight_leg WHERE airline='SS' AND flight_no='9002');
DECLARE @leg9003 BIGINT = (SELECT TOP 1 flight_leg_id FROM stage.flight_leg WHERE airline='SS' AND flight_no='9003');

-- For every pilot: add 2 FLIGHT duties and 1 OTHER duty
INSERT INTO stage.duty_log(crew_id, duty_type, duty_start_utc, duty_end_utc, flight_leg_id)
SELECT c.crew_id, 'FLIGHT', DATEADD(HOUR,-30,@now), DATEADD(HOUR,-28,@now), @leg9001
FROM prod.crew_member c WHERE c.role='PILOT'
  AND NOT EXISTS (SELECT 1 FROM stage.duty_log d WHERE d.crew_id=c.crew_id AND d.duty_start_utc=DATEADD(HOUR,-30,@now));

INSERT INTO stage.duty_log(crew_id, duty_type, duty_start_utc, duty_end_utc, flight_leg_id)
SELECT c.crew_id, 'FLIGHT', DATEADD(HOUR,-26,@now), DATEADD(HOUR,-24,@now), @leg9002
FROM prod.crew_member c WHERE c.role='PILOT'
  AND NOT EXISTS (SELECT 1 FROM stage.duty_log d WHERE d.crew_id=c.crew_id AND d.duty_start_utc=DATEADD(HOUR,-26,@now));

INSERT INTO stage.duty_log(crew_id, duty_type, duty_start_utc, duty_end_utc, flight_leg_id)
SELECT c.crew_id, 'OTHER',  DATEADD(HOUR,-12,@now), DATEADD(HOUR,-10,@now), NULL
FROM prod.crew_member c
WHERE NOT EXISTS (SELECT 1 FROM stage.duty_log d WHERE d.crew_id=c.crew_id AND d.duty_start_utc=DATEADD(HOUR,-12,@now));

-- Refresh compliance
EXEC stage.usp_refresh_compliance_windows @as_of_utc=@now, @crew_id=NULL;

/* ---------------- PROD flights & legs (20 legs) -------------- */
;WITH nums AS (
  SELECT TOP (20) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS n
  FROM sys.objects
)
INSERT INTO prod.flight(airline, flight_no)
SELECT 'SS', RIGHT('0000' + CAST(2000 + n AS VARCHAR(10)), 4)
FROM nums
WHERE NOT EXISTS (
  SELECT 1 FROM prod.flight f WHERE f.airline='SS'
  AND f.flight_no = RIGHT('0000' + CAST(2000 + n AS VARCHAR(10)), 4)
);

-- Create legs spaced every ~10 minutes with alternating routes
DECLARE @routes TABLE(seq INT, dep CHAR(3), arr CHAR(3), intl BIT);
INSERT INTO @routes VALUES (1,'JFK','BOS',0),(2,'BOS','JFK',0),(3,'JFK','LHR',1),(4,'LHR','JFK',1);

;WITH flt AS (
  SELECT f.flight_id,
         f.flight_no,
         ROW_NUMBER() OVER (ORDER BY f.flight_no) AS rn
  FROM prod.flight f WHERE f.airline='SS' AND f.flight_no BETWEEN '2001' AND '2020'
)
INSERT INTO prod.flight_leg(flight_id, dep_airport_id, arr_airport_id, std_utc, sta_utc, leg_status)
SELECT  f.flight_id,
        r.dep, r.arr,
        DATEADD(MINUTE, (f.rn-10)*10, @now),  -- spread around now
        DATEADD(MINUTE, (f.rn-10)*10 + CASE WHEN r.intl=1 THEN 420 ELSE 60 END, @now),
        'SCHEDULED'
FROM flt f
CROSS APPLY (SELECT TOP 1 r.dep, r.arr, r.intl
             FROM @routes r
             WHERE ((f.rn-1) % 4)+1 = r.seq) r
WHERE NOT EXISTS (SELECT 1 FROM prod.flight_leg x WHERE x.flight_id=f.flight_id);

-- Collect new legs to assign
IF OBJECT_ID('tempdb..#legs') IS NOT NULL DROP TABLE #legs;
SELECT fl.flight_leg_id,
       f.flight_no,
       fl.std_utc,
       ROW_NUMBER() OVER (ORDER BY fl.std_utc) AS seq
INTO #legs
FROM prod.flight_leg fl
JOIN prod.flight f ON f.flight_id=fl.flight_id
WHERE f.airline='SS' AND f.flight_no BETWEEN '2001' AND '2020';

/* ---------------- Crew pools ---------------- */
IF OBJECT_ID('tempdb..#pilots') IS NOT NULL DROP TABLE #pilots;
SELECT crew_id, seniority,
       ROW_NUMBER() OVER (ORDER BY seniority DESC, crew_id) AS rn,
       SUM(CASE WHEN seniority=3 THEN 1 ELSE 0 END) OVER() AS seniors_total,
       COUNT(*) OVER() AS total
INTO #pilots
FROM prod.crew_member WHERE role='PILOT';

IF OBJECT_ID('tempdb..#pilot_seniors') IS NOT NULL DROP TABLE #pilot_seniors;
SELECT crew_id,
       ROW_NUMBER() OVER (ORDER BY crew_id) AS rn,
       COUNT(*) OVER() AS total
INTO #pilot_seniors
FROM prod.crew_member WHERE role='PILOT' AND seniority=3;

IF OBJECT_ID('tempdb..#fas') IS NOT NULL DROP TABLE #fas;
SELECT crew_id, seniority,
       ROW_NUMBER() OVER (ORDER BY seniority DESC, crew_id) AS rn,
       SUM(CASE WHEN seniority=3 THEN 1 ELSE 0 END) OVER() AS seniors_total,
       COUNT(*) OVER() AS total
INTO #fas
FROM prod.crew_member WHERE role='FA';

IF OBJECT_ID('tempdb..#fa_seniors') IS NOT NULL DROP TABLE #fa_seniors;
SELECT crew_id,
       ROW_NUMBER() OVER (ORDER BY crew_id) AS rn,
       COUNT(*) OVER() AS total
INTO #fa_seniors
FROM prod.crew_member WHERE role='FA' AND seniority=3;

-- Assign pilots (one senior, one additional)
INSERT INTO prod.crew_assignment(flight_leg_id, crew_id, crew_role)
SELECT L.flight_leg_id, PS.crew_id, 'PILOT'
FROM #legs L
JOIN #pilot_seniors PS
  ON PS.rn = ((L.seq-1) % PS.total) + 1
WHERE NOT EXISTS (SELECT 1 FROM prod.crew_assignment a WHERE a.flight_leg_id=L.flight_leg_id AND a.crew_id=PS.crew_id);

INSERT INTO prod.crew_assignment(flight_leg_id, crew_id, crew_role)
SELECT L.flight_leg_id, P.crew_id, 'PILOT'
FROM #legs L
JOIN #pilots P
  ON P.rn = (L.seq % P.total) + 1
WHERE NOT EXISTS (SELECT 1 FROM prod.crew_assignment a WHERE a.flight_leg_id=L.flight_leg_id AND a.crew_id=P.crew_id);

-- Assign FAs: one senior + two others
INSERT INTO prod.crew_assignment(flight_leg_id, crew_id, crew_role)
SELECT L.flight_leg_id, FS.crew_id, 'FA'
FROM #legs L
JOIN #fa_seniors FS
  ON FS.rn = ((L.seq-1) % FS.total) + 1
WHERE NOT EXISTS (SELECT 1 FROM prod.crew_assignment a WHERE a.flight_leg_id=L.flight_leg_id AND a.crew_id=FS.crew_id);

INSERT INTO prod.crew_assignment(flight_leg_id, crew_id, crew_role)
SELECT L.flight_leg_id, F.crew_id, 'FA'
FROM #legs L
JOIN #fas F ON F.rn = (L.seq % F.total) + 1
WHERE NOT EXISTS (SELECT 1 FROM prod.crew_assignment a WHERE a.flight_leg_id=L.flight_leg_id AND a.crew_id=F.crew_id);

INSERT INTO prod.crew_assignment(flight_leg_id, crew_id, crew_role)
SELECT L.flight_leg_id, F.crew_id, 'FA'
FROM #legs L
JOIN #fas F ON F.rn = ((L.seq+1) % F.total) + 1
WHERE NOT EXISTS (SELECT 1 FROM prod.crew_assignment a WHERE a.flight_leg_id=L.flight_leg_id AND a.crew_id=F.crew_id);

/* ---------------- Ensure minimum roster per leg ----------------- */
IF OBJECT_ID('tempdb..#need_pilots') IS NOT NULL DROP TABLE #need_pilots;
SELECT L.flight_leg_id,
       SUM(CASE WHEN a.crew_role='PILOT' THEN 1 ELSE 0 END) AS pilot_cnt
INTO #need_pilots
FROM #legs L
LEFT JOIN prod.crew_assignment a ON a.flight_leg_id=L.flight_leg_id
GROUP BY L.flight_leg_id;

INSERT INTO prod.crew_assignment(flight_leg_id, crew_id, crew_role)
SELECT np.flight_leg_id, pick.crew_id, 'PILOT'
FROM #need_pilots np
CROSS APPLY (
  SELECT TOP 1 p.crew_id
  FROM #pilots p
  WHERE NOT EXISTS (
    SELECT 1 FROM prod.crew_assignment a
    WHERE a.flight_leg_id = np.flight_leg_id AND a.crew_id = p.crew_id
  )
  ORDER BY p.seniority DESC, p.crew_id
) AS pick
WHERE np.pilot_cnt < 2
AND NOT EXISTS (
    SELECT 1 FROM prod.crew_assignment a
    WHERE a.flight_leg_id = np.flight_leg_id AND a.crew_role='PILOT' AND a.crew_id = pick.crew_id
);

IF OBJECT_ID('tempdb..#need_fas') IS NOT NULL DROP TABLE #need_fas;
SELECT L.flight_leg_id,
       SUM(CASE WHEN a.crew_role='FA' THEN 1 ELSE 0 END) AS fa_cnt
INTO #need_fas
FROM #legs L
LEFT JOIN prod.crew_assignment a ON a.flight_leg_id=L.flight_leg_id
GROUP BY L.flight_leg_id;

INSERT INTO prod.crew_assignment(flight_leg_id, crew_id, crew_role)
SELECT nf.flight_leg_id, pick.crew_id, 'FA'
FROM #need_fas nf
CROSS APPLY (
  SELECT TOP 1 f.crew_id
  FROM #fas f
  WHERE NOT EXISTS (
    SELECT 1 FROM prod.crew_assignment a
    WHERE a.flight_leg_id = nf.flight_leg_id AND a.crew_id = f.crew_id
  )
  ORDER BY f.seniority DESC, f.crew_id
) AS pick
WHERE nf.fa_cnt < 3
AND NOT EXISTS (
    SELECT 1 FROM prod.crew_assignment a
    WHERE a.flight_leg_id = nf.flight_leg_id AND a.crew_role='FA' AND a.crew_id = pick.crew_id
);

/* ---------------- Flip eligible legs to IN_AIR ----------------- */
IF OBJECT_ID('tempdb..#ok_legs') IS NOT NULL DROP TABLE #ok_legs;
WITH roster AS (
  SELECT L.flight_leg_id,
         SUM(CASE WHEN a.crew_role='PILOT' THEN 1 ELSE 0 END) AS pilots,
         SUM(CASE WHEN a.crew_role='FA'    THEN 1 ELSE 0 END) AS fas,
         SUM(CASE WHEN a.crew_role='PILOT' AND cm.seniority=3 THEN 1 ELSE 0 END) AS senior_pilots,
         SUM(CASE WHEN a.crew_role='FA'    AND cm.seniority=3 THEN 1 ELSE 0 END) AS senior_fas
  FROM #legs L
  LEFT JOIN prod.crew_assignment a ON a.flight_leg_id=L.flight_leg_id
  LEFT JOIN prod.crew_member cm    ON cm.crew_id = a.crew_id
  GROUP BY L.flight_leg_id
)
SELECT r.flight_leg_id
INTO #ok_legs
FROM roster r
WHERE r.pilots >= 2 AND r.fas >= 3 AND r.senior_pilots >= 1 AND r.senior_fas >= 1
ORDER BY r.flight_leg_id;

DECLARE @senior_pilots INT = (SELECT COUNT(*) FROM prod.crew_member WHERE role='PILOT' AND seniority=3);
DECLARE @senior_fas    INT = (SELECT COUNT(*) FROM prod.crew_member WHERE role='FA'    AND seniority=3);
DECLARE @legs_available INT = (SELECT COUNT(*) FROM #ok_legs);
DECLARE @max_inair INT = CASE WHEN @senior_pilots < @senior_fas THEN @senior_pilots ELSE @senior_fas END;
IF @max_inair > @legs_available SET @max_inair = @legs_available;
IF @max_inair < 1 SET @max_inair = 1;

/* cursor to flip first @max_inair ok legs */
DECLARE @leg_id BIGINT;
DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
  SELECT TOP (@max_inair) flight_leg_id FROM #ok_legs ORDER BY flight_leg_id;
OPEN cur;
FETCH NEXT FROM cur INTO @leg_id;
WHILE @@FETCH_STATUS = 0
BEGIN
  EXEC prod.usp_leg_set_in_air @flight_leg_id=@leg_id, @as_of_utc=@now;
  FETCH NEXT FROM cur INTO @leg_id;
END
CLOSE cur; DEALLOCATE cur;

/* ---------------- HR sample duty logs in PROD ------------------ */
INSERT INTO prod.duty_log(crew_id, duty_type, duty_start_utc, duty_end_utc, flight_leg_id)
SELECT p.crew_id, 'FLIGHT', DATEADD(DAY,-2,@now), DATEADD(HOUR, 2, DATEADD(DAY,-2,@now)), NULL
FROM prod.crew_member p
WHERE p.role='PILOT'
  AND NOT EXISTS (SELECT 1 FROM prod.duty_log d WHERE d.crew_id=p.crew_id AND d.duty_start_utc=DATEADD(DAY,-2,@now));

/* ---------------- Demo checks --------------------------------- */
PRINT '== Legs assigned (sample) ==';
SELECT TOP 10 fl.flight_leg_id, f.flight_no, fl.dep_airport_id, fl.arr_airport_id, fl.std_utc, fl.leg_status,
       SUM(CASE WHEN a.crew_role='PILOT' THEN 1 ELSE 0 END) AS pilots,
       SUM(CASE WHEN a.crew_role='FA' THEN 1 ELSE 0 END) AS fas
FROM prod.flight_leg fl
JOIN prod.flight f ON f.flight_id=fl.flight_id
LEFT JOIN prod.crew_assignment a ON a.flight_leg_id=fl.flight_leg_id
GROUP BY fl.flight_leg_id, f.flight_no, fl.dep_airport_id, fl.arr_airport_id, fl.std_utc, fl.leg_status
ORDER BY fl.std_utc;

PRINT '== rpt.current_in_flight (top) ==';
SELECT TOP 10 * FROM rpt.current_in_flight ORDER BY flight_leg_id, crew_id;

PRINT '== rpt.compliance_status (top) ==';
SELECT TOP 10 * FROM rpt.compliance_status ORDER BY crew_id;
