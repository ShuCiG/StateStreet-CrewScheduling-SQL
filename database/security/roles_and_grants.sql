-- Roles
CREATE ROLE role_etl;
CREATE ROLE role_app;
CREATE ROLE role_ops;
CREATE ROLE role_compliance;
CREATE ROLE role_hr;
GO

-- Grants
GRANT SELECT, INSERT ON SCHEMA::raw   TO role_etl;
GRANT SELECT, INSERT, UPDATE, DELETE ON SCHEMA::stage TO role_etl;

GRANT SELECT, INSERT, UPDATE, DELETE ON SCHEMA::prod TO role_app;
GRANT SELECT ON SCHEMA::stage TO role_app;

GRANT SELECT ON OBJECT::rpt.current_in_flight  TO role_ops;
GRANT SELECT ON OBJECT::rpt.compliance_status  TO role_compliance;
GRANT SELECT ON OBJECT::rpt.hr_monthly_hours   TO role_hr;
GO
