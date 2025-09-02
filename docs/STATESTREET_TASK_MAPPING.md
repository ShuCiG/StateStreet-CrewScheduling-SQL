# Audition Requirement Mapping

- **Operational redundancy / HA** → Always On / Geo-replication ready layout, partitioned logs, read-optimized `rpt`.  
- **Station managers can schedule crew** → `prod.usp_schedule_crew` (recommendation) + DB constraints + `prod.trg_enforce_roster`.  
- **Ops report: crew currently in flight** → `rpt.current_in_flight`.  
- **Compliance report** → `rpt.compliance_status`, fed by `stage.usp_refresh_compliance_windows`.  
- **HR monthly hours** → `rpt.hr_monthly_hours`.  
- **Regulatory limits** → Encoded in compliance windows + `prod.usp_leg_set_in_air`.  
- **Security** → Always Encrypted (SSN), RLS for station scope, roles/grants, optional masking.  
- **Fairness & performance** → Precompute rolling windows in `stage`, OLTP kept lean, targeted indexes.
