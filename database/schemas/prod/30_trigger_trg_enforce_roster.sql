IF OBJECT_ID('prod.trg_enforce_roster','TR') IS NOT NULL
  DROP TRIGGER prod.trg_enforce_roster;
GO
CREATE TRIGGER prod.trg_enforce_roster
ON prod.crew_assignment
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;

  IF EXISTS (
    SELECT 1
    FROM inserted i
    JOIN prod.flight_leg fl ON fl.flight_leg_id = i.flight_leg_id
    JOIN prod.crew_member cm ON cm.crew_id = i.crew_id
    WHERE cm.base_airport_id <> fl.dep_airport_id
  )
  BEGIN
    RAISERROR('Crew base airport must match leg departure airport.', 16, 1);
    ROLLBACK TRANSACTION; RETURN;
  END

  IF EXISTS (
    SELECT 1
    FROM prod.crew_assignment ca
    WHERE ca.flight_leg_id IN (SELECT DISTINCT flight_leg_id FROM inserted)
    GROUP BY ca.flight_leg_id
    HAVING SUM(CASE WHEN ca.crew_role='PILOT' THEN 1 ELSE 0 END) >
           ISNULL((SELECT value_int FROM prod.roster_constraints WHERE constraint_name='min_pilots'),2)
       OR SUM(CASE WHEN ca.crew_role='FA' THEN 1 ELSE 0 END) >
           ISNULL((SELECT value_int FROM prod.roster_constraints WHERE constraint_name='min_fa'),3)
  )
  BEGIN
    RAISERROR('Roster exceeds allowed crew counts for this leg.', 16, 1);
    ROLLBACK TRANSACTION; RETURN;
  END
END
GO
