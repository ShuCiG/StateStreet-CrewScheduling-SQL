# ERD (Textual Overview)

## Core Entities (prod)
- **prod.airport**(airport_id) — reference.
- **prod.crew_member**(crew_id, role, seniority, base_airport_id, SSN encrypted).
- **prod.flight**(flight_id, airline, flight_no).
- **prod.flight_leg**(flight_leg_id, flight_id → flight, dep_airport_id → airport, arr_airport_id → airport, std_utc, sta_utc, leg_status, is_international).
- **prod.crew_assignment**(assignment_id, flight_leg_id → flight_leg, crew_id → crew_member, crew_role).
- **prod.duty_log**(duty_id, crew_id → crew_member, duty_start_utc, duty_end_utc, duty_type, flight_leg_id → flight_leg).

## Staging
- **stage.crew_member_master**(crew_id, crew_business_id).
- **stage.crew_member_scd**(scd_id, crew_id → master, …, valid_from_utc, valid_to_utc, is_current).
- **stage.flight_leg**(normalized legs, UTC, domestic/international).
- **stage.duty_log**(cleansed UTC duty events).
- **stage.compliance_windows**(one row per crew with rolling windows & FA spans/rest).

## Raw
- **raw.flight_leg_events / raw.crew_feed / raw.duty_events / raw.airport_ref**: append‑only landings with envelope columns.

## Rpt
- **Views**: `rpt.current_in_flight`, `rpt.compliance_status`, `rpt.hr_monthly_hours`.
- **Optional snapshots**: `_snap` tables + `rpt.usp_refresh_snapshots`.

Relationships follow the arrows described above; see the DDL for exact FK details.
