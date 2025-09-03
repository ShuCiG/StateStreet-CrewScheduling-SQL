/* ==========================================================================
   DEMO SEED DATA (idempotent where reasonable)
   - Inserts airports, crew, flights/legs (prod + stage)
   - Builds minimal duty history in STAGE for compliance windows
   - Assigns crew to one leg and flips it to IN_AIR (validations enforced)
   - Runs demo SELECTs against RPT views
   ========================================================================== */

SET NOCOUNT ON;
DECLARE @now DATETIME2(3) = SYSUTCDATETIME();

/* ----------------------- Airports ----------------------- */
IF NOT EXISTS (SELECT 1 FROM prod.airport WHERE airport_id='JFK')
  INSERT INTO prod.airport (airport_id, name, tz_iana, country) VALUES ('JFK','John F. Kennedy Intl','America/New_York','US');
IF NOT EXISTS (SELECT 1 FROM prod.airport WHERE airport_id='BOS')
  INSERT INTO prod.airport (airport_id, name, tz_iana, country) VALUES ('BOS','Logan Intl','America/New_York','US');
IF NOT EXISTS (SELECT 1 FROM prod.airport WHERE airport_id='LHR')
  INSERT INTO prod.airport (airport_id, name, tz_iana, country) VALUES ('LHR','Heathrow','Europe/London','UK');

IF NOT EXISTS (SELECT 1 FROM stage.airport WHERE airport_id='JFK')
  INSERT INTO stage.airport (airport_id, name, tz_iana, country) VALUES ('JFK','John F. Kennedy Intl','America/New_York','US');
IF NOT EXISTS (SELECT 1 FROM stage.airport WHERE airport_id='BOS')
  INSERT INTO stage.airport (airport_id, name, tz_iana, country) VALUES ('BOS','Logan Intl','America/New_York','US');
IF NOT EXISTS (SELECT 1 FROM stage.airport WHERE airport_id='LHR')
  INSERT INTO stage.airport (airport_id, name, tz_iana, country) VALUES ('LHR','Heathrow','Europe/London','UK');

/* ------------------- prod.crew_member ------------------- */
DECLARE @crew_pilot_senior BIGINT, @crew_pilot_junior BIGINT,
        @crew_fa_senior BIGINT, @crew_fa_junior1 BIGINT, @crew_fa_junior2 BIGINT;

IF NOT EXISTS (SELECT 1 FROM prod.crew_member WHERE first_name='Alice' AND last_name='Aviator')
BEGIN
  INSERT INTO prod.crew_member (first_name,last_name,ssn,role,seniority,base_airport_id)
  VALUES ('Alice','Aviator','111-11-1111','PILOT',3,'JFK');
  SET @crew_pilot_senior = SCOPE_IDENTITY();
END
ELSE SELECT @crew_pilot_senior = crew_id FROM prod.crew_member WHERE first_name='Alice' AND last_name='Aviator';

IF NOT EXISTS (SELECT 1 FROM prod.crew_member WHERE first_name='Bob' AND last_name='Bravo')
BEGIN
  INSERT INTO prod.crew_member (first_name,last_name,ssn,role,seniority,base_airport_id)
  VALUES ('Bob','Bravo','222-22-2222','PILOT',2,'JFK');
  SET @crew_pilot_junior = SCOPE_IDENTITY();
END
ELSE SELECT @crew_pilot_junior = crew_id FROM prod.crew_member WHERE first_name='Bob' AND last_name='Bravo';

IF NOT EXISTS (SELECT 1 FROM prod.crew_member WHERE first_name='Fiona' AND last_name='Foxtrot')
BEGIN
  INSERT INTO prod.crew_member (first_name,last_name,ssn,role,seniority,base_airport_id)
  VALUES ('Fiona','Foxtrot','333-33-3333','FA',3,'JFK');
  SET @crew_fa_senior = SCOPE_IDENTITY();
END
ELSE SELECT @crew_fa_senior = crew_id FROM prod.crew_member WHERE first_name='Fiona' AND last_name='Foxtrot';

IF NOT EXISTS (SELECT 1 FROM prod.crew_member WHERE first_name='Gina' AND last_name='Golf')
BEGIN
  INSERT INTO prod.crew_member (first_name,last_name,ssn,role,seniority,base_airport_id)
  VALUES ('Gina','Golf','444-44-4444','FA',1,'JFK');
  SET @crew_fa_junior1 = SCOPE_IDENTITY();
END
ELSE SELECT @crew_fa_junior1 = crew_id FROM prod.crew_member WHERE first_name='Gina' AND last_name='Golf';

IF NOT EXISTS (SELECT 1 FROM prod.crew_member WHERE first_name='Hana' AND last_name='Hotel')
BEGIN
  INSERT INTO prod.crew_member (first_name,last_name,ssn,role,seniority,base_airport_id)
  VALUES ('Hana','Hotel','555-55-5555','FA',1,'JFK');
  SET @crew_fa_junior2 = SCOPE_IDENTITY();
END
ELSE SELECT @crew_fa_junior2 = crew_id FROM prod.crew_member WHERE first_name='Hana' AND last_name='Hotel';

/* ---------------- stage.crew master aligned IDs ---------------- */
SET IDENTITY_INSERT stage.crew_member_master ON;

IF NOT EXISTS (SELECT 1 FROM stage.crew_member_master WHERE crew_id=@crew_pilot_senior)
  INSERT INTO stage.crew_member_master (crew_id, crew_business_id) VALUES (@crew_pilot_senior,  CONCAT('EMP-', @crew_pilot_senior));
IF NOT EXISTS (SELECT 1 FROM stage.crew_member_master WHERE crew_id=@crew_pilot_junior)
  INSERT INTO stage.crew_member_master (crew_id, crew_business_id) VALUES (@crew_pilot_junior,  CONCAT('EMP-', @crew_pilot_junior));
IF NOT EXISTS (SELECT 1 FROM stage.crew_member_master WHERE crew_id=@crew_fa_senior)
  INSERT INTO stage.crew_member_master (crew_id, crew_business_id) VALUES (@crew_fa_senior,     CONCAT('EMP-', @crew_fa_senior));
IF NOT EXISTS (SELECT 1 FROM stage.crew_member_master WHERE crew_id=@crew_fa_junior1)
  INSERT INTO stage.crew_member_master (crew_id, crew_business_id) VALUES (@crew_fa_junior1,    CONCAT('EMP-', @crew_fa_junior1));
IF NOT EXISTS (SELECT 1 FROM stage.crew_member_master WHERE crew_id=@crew_fa_junior2)
  INSERT INTO stage.crew_member_master (crew_id, crew_business_id) VALUES (@crew_fa_junior2,    CONCAT('EMP-', @crew_fa_junior2));

SET IDENTITY_INSERT stage.crew_member_master OFF;

/* ---------------- stage.crew SCD2 (current rows) ---------------- */
DECLARE @max_dt DATETIME2(3) = CONVERT(DATETIME2(3), '9999-12-31T23:59:59.997', 121);

IF NOT EXISTS (SELECT 1 FROM stage.crew_member_scd WHERE crew_id=@crew_pilot_senior AND valid_to_utc=@max_dt)
  INSERT INTO stage.crew_member_scd (crew_id, first_name, last_name, role, seniority, base_airport_id, valid_from_utc, valid_to_utc)
  VALUES (@crew_pilot_senior, 'Alice','Aviator','PILOT',3,'JFK', DATEADD(DAY,-200,@now), @max_dt);

IF NOT EXISTS (SELECT 1 FROM stage.crew_member_scd WHERE crew_id=@crew_pilot_junior AND valid_to_utc=@max_dt)
  INSERT INTO stage.crew_member_scd (crew_id, first_name, last_name, role, seniority, base_airport_id, valid_from_utc, valid_to_utc)
  VALUES (@crew_pilot_junior, 'Bob','Bravo','PILOT',2,'JFK', DATEADD(DAY,-200,@now), @max_dt);

IF NOT EXISTS (SELECT 1 FROM stage.crew_member_scd WHERE crew_id=@crew_fa_senior AND valid_to_utc=@max_dt)
  INSERT INTO stage.crew_member_scd (crew_id, first_name, last_name, role, seniority, base_airport_id, valid_from_utc, valid_to_utc)
  VALUES (@crew_fa_senior, 'Fiona','Foxtrot','FA',3,'JFK', DATEADD(DAY,-200,@now), @max_dt);

IF NOT EXISTS (SELECT 1 FROM stage.crew_member_scd WHERE crew_id=@crew_fa_junior1 AND valid_to_utc=@max_dt)
  INSERT INTO stage.crew_member_scd (crew_id, first_name, last_name, role, seniority, base_airport_id, valid_from_utc, valid_to_utc)
  VALUES (@crew_fa_junior1, 'Gina','Golf','FA',1,'JFK', DATEADD(DAY,-200,@now), @max_dt);

IF NOT EXISTS (SELECT 1 FROM stage.crew_member_scd WHERE crew_id=@crew_fa_junior2 AND valid_to_utc=@max_dt)
  INSERT INTO stage.crew_member_scd (crew_id, first_name, last_name, role, seniority, base_airport_id, valid_from_utc, valid_to_utc)
  VALUES (@crew_fa_junior2, 'Hana','Hotel','FA',1,'JFK', DATEADD(DAY,-200,@now), @max_dt);

/* ---------------- stage.flight_leg for duty references --------- */
DECLARE @stg_leg BIGINT;
INSERT INTO stage.flight_leg (airline, flight_no, dep_airport_id, arr_airport_id, std_utc, sta_utc, is_international)
VALUES ('SS','1001','JFK','BOS', DATEADD(HOUR,-26,@now), DATEADD(HOUR,-24,@now), 0);
SET @stg_leg = SCOPE_IDENTITY();

/* ---------------- stage.duty_log (history for windows) ---------- */
IF NOT EXISTS (SELECT 1 FROM stage.duty_log WHERE crew_id=@crew_pilot_senior AND duty_start_utc=DATEADD(HOUR,-26,@now))
  INSERT INTO stage.duty_log (crew_id, duty_type, duty_start_utc, duty_end_utc, flight_leg_id)
  VALUES (@crew_pilot_senior,'FLIGHT', DATEADD(HOUR,-26,@now), DATEADD(HOUR,-24,@now), @stg_leg);
IF NOT EXISTS (SELECT 1 FROM stage.duty_log WHERE crew_id=@crew_pilot_junior AND duty_start_utc=DATEADD(HOUR,-25,@now))
  INSERT INTO stage.duty_log (crew_id, duty_type, duty_start_utc, duty_end_utc, flight_leg_id)
  VALUES (@crew_pilot_junior,'FLIGHT', DATEADD(HOUR,-25,@now), DATEADD(HOUR,-23,@now), @stg_leg);

IF NOT EXISTS (SELECT 1 FROM stage.duty_log WHERE crew_id=@crew_fa_senior AND duty_start_utc=DATEADD(HOUR,-12,@now))
  INSERT INTO stage.duty_log (crew_id, duty_type, duty_start_utc, duty_end_utc, flight_leg_id)
  VALUES (@crew_fa_senior,'OTHER', DATEADD(HOUR,-12,@now), DATEADD(HOUR,-10,@now), NULL);
IF NOT EXISTS (SELECT 1 FROM stage.duty_log WHERE crew_id=@crew_fa_junior1 AND duty_start_utc=DATEADD(HOUR,-12,@now))
  INSERT INTO stage.duty_log (crew_id, duty_type, duty_start_utc, duty_end_utc, flight_leg_id)
  VALUES (@crew_fa_junior1,'OTHER', DATEADD(HOUR,-12,@now), DATEADD(HOUR,-10,@now), NULL);
IF NOT EXISTS (SELECT 1 FROM stage.duty_log WHERE crew_id=@crew_fa_junior2 AND duty_start_utc=DATEADD(HOUR,-12,@now))
  INSERT INTO stage.duty_log (crew_id, duty_type, duty_start_utc, duty_end_utc, flight_leg_id)
  VALUES (@crew_fa_junior2,'OTHER', DATEADD(HOUR,-12,@now), DATEADD(HOUR,-10,@now), NULL);

/* ---------------- Refresh compliance windows ------------------- */
EXEC stage.usp_refresh_compliance_windows @as_of_utc = @now, @crew_id = NULL;

/* ---------------- prod.flight & flight_leg --------------------- */
DECLARE @flight_id BIGINT, @flight_leg_id BIGINT;
IF NOT EXISTS (SELECT 1 FROM prod.flight WHERE airline='SS' AND flight_no='1001')
BEGIN
  INSERT INTO prod.flight (airline, flight_no) VALUES ('SS','1001');
  SET @flight_id = SCOPE_IDENTITY();
END
ELSE
  SELECT @flight_id = flight_id FROM prod.flight WHERE airline='SS' AND flight_no='1001';

INSERT INTO prod.flight_leg (flight_id, dep_airport_id, arr_airport_id, std_utc, sta_utc, leg_status)
VALUES (@flight_id, 'JFK', 'BOS', DATEADD(MINUTE,-30,@now), DATEADD(MINUTE,30,@now), 'SCHEDULED');
SET @flight_leg_id = SCOPE_IDENTITY();

/* ---------------- prod.crew_assignment ------------------------- */
IF NOT EXISTS (SELECT 1 FROM prod.crew_assignment WHERE flight_leg_id=@flight_leg_id AND crew_id=@crew_pilot_senior)
  INSERT INTO prod.crew_assignment (flight_leg_id, crew_id, crew_role) VALUES (@flight_leg_id, @crew_pilot_senior, 'PILOT');
IF NOT EXISTS (SELECT 1 FROM prod.crew_assignment WHERE flight_leg_id=@flight_leg_id AND crew_id=@crew_pilot_junior)
  INSERT INTO prod.crew_assignment (flight_leg_id, crew_id, crew_role) VALUES (@flight_leg_id, @crew_pilot_junior, 'PILOT');
IF NOT EXISTS (SELECT 1 FROM prod.crew_assignment WHERE flight_leg_id=@flight_leg_id AND crew_id=@crew_fa_senior)
  INSERT INTO prod.crew_assignment (flight_leg_id, crew_id, crew_role) VALUES (@flight_leg_id, @crew_fa_senior,    'FA');
IF NOT EXISTS (SELECT 1 FROM prod.crew_assignment WHERE flight_leg_id=@flight_leg_id AND crew_id=@crew_fa_junior1)
  INSERT INTO prod.crew_assignment (flight_leg_id, crew_id, crew_role) VALUES (@flight_leg_id, @crew_fa_junior1,  'FA');
IF NOT EXISTS (SELECT 1 FROM prod.crew_assignment WHERE flight_leg_id=@flight_leg_id AND crew_id=@crew_fa_junior2)
  INSERT INTO prod.crew_assignment (flight_leg_id, crew_id, crew_role) VALUES (@flight_leg_id, @crew_fa_junior2,  'FA');

/* ---------------- Flip leg to IN_AIR (validations happen) ------ */
EXEC prod.usp_leg_set_in_air @flight_leg_id=@flight_leg_id, @as_of_utc=@now;

/* ---------------- Optional: HR sample in PROD ------------------ */
DECLARE @t1 DATETIME2(3) = DATEADD(DAY,-2,@now);
DECLARE @t1e DATETIME2(3) = DATEADD(HOUR, 2, @t1);
DECLARE @t2 DATETIME2(3) = DATEADD(DAY,-1,@now);
DECLARE @t2e DATETIME2(3) = DATEADD(HOUR, 1, @t2);

IF NOT EXISTS (SELECT 1 FROM prod.duty_log WHERE crew_id=@crew_pilot_senior AND duty_start_utc=@t1)
  INSERT INTO prod.duty_log (crew_id, duty_type, duty_start_utc, duty_end_utc, flight_leg_id)
  VALUES (@crew_pilot_senior,'FLIGHT', @t1, @t1e, NULL);

IF NOT EXISTS (SELECT 1 FROM prod.duty_log WHERE crew_id=@crew_pilot_senior AND duty_start_utc=@t2)
  INSERT INTO prod.duty_log (crew_id, duty_type, duty_start_utc, duty_end_utc, flight_leg_id)
  VALUES (@crew_pilot_senior,'OTHER',  @t2, @t2e, NULL);

/* ---------------- Demo queries --------------------------------- */
PRINT '== rpt.current_in_flight ==';
SELECT * FROM rpt.current_in_flight;

PRINT '== rpt.compliance_status ==';
SELECT * FROM rpt.compliance_status ORDER BY crew_id;

PRINT '== rpt.hr_monthly_hours ==';
SELECT * FROM rpt.hr_monthly_hours ORDER BY crew_id, month_utc;
