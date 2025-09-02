-- Station Manager scope by airport (example RLS)
IF OBJECT_ID('prod.user_airport_scope','U') IS NULL
BEGIN
CREATE TABLE prod.user_airport_scope (
  login_name SYSNAME NOT NULL,
  airport_id CHAR(3) NOT NULL REFERENCES prod.airport(airport_id),
  CONSTRAINT PK_user_airport_scope PRIMARY KEY (login_name, airport_id)
);
END
GO

CREATE OR ALTER FUNCTION prod.fn_rls_station_scope(@airport_id CHAR(3))
RETURNS TABLE
WITH SCHEMABINDING
AS
  RETURN SELECT 1 AS allowed
  WHERE EXISTS (
    SELECT 1 FROM prod.user_airport_scope s
    WHERE s.login_name = ORIGINAL_LOGIN()
      AND s.airport_id = @airport_id
  );
GO

IF NOT EXISTS (SELECT 1 FROM sys.security_policies WHERE name = N'sp_station_scope')
BEGIN
CREATE SECURITY POLICY prod.sp_station_scope
ADD FILTER PREDICATE prod.fn_rls_station_scope(dep_airport_id) ON prod.flight_leg,
ADD FILTER PREDICATE prod.fn_rls_station_scope(base_airport_id) ON prod.crew_member
WITH (STATE = ON);
END
GO
