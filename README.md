# StateStreet Crew Scheduling – SQL Project

Layered database design for the **Worldwide Crew Scheduling** technical audition.

**Schemas:** `raw → stage → prod (+ rpt)`  
**DB:** SQL Server / Azure SQL (T‑SQL).  
**Goal:** MVP that supports crew scheduling, operational reports, compliance, and HR monthly hours with HA & security.

## Quick Start

1. Enable **SQLCMD mode** if you plan to use `database/deployment/00_full_deploy.sql` in SSMS (Query → SQLCMD Mode).
2. Run the deployment master script (or execute each schema folder in numeric order).
3. (Optional) Run snapshot refresher for `rpt` if you need fixed points-in-time for offline stations.

```sql
-- Deploy everything (SQLCMD mode required):
:r database/deployment/00_full_deploy.sql
```

## Run Order (if executing manually)

1. `database/schemas/raw` (00 → …)  
2. `database/schemas/stage`  
3. `database/schemas/prod`  
4. `database/schemas/rpt`  
5. `database/security` (roles, grants, RLS/masking)  
6. Schedule: `stage.usp_refresh_compliance_windows` (e.g., every 10 min and T‑10 before STD)  

## Layers

- **raw** – append‑only landings (immutable) with envelope columns for lineage and replay.
- **stage** – cleansed, deduped, UTC‑aligned; SCD2 for crew; rolling compliance windows precomputed.
- **prod** – normalized OLTP core with hard business/roster constraints and operational indexes.
- **rpt** – serving layer: views for the three MVP reports; optional snapshot tables + refresher.

## MVP Reports

- **Flight Ops:** who is currently in flight.  
- **Compliance:** exceeded / at‑risk (FAA‑like limits provided in the audition).  
- **HR:** monthly hours per employee, with first/last shift per month.

## HA/DR & Security

- Logical HA with read replicas (Always On AG / Azure SQL geo‑replication), PITR immutable backups.
- PII protected with TDE + Always Encrypted (SSN). RLS restricts station managers to their airport scope.
- Principle of least privilege via roles & targeted grants.

See `docs/STATESTREET_TASK_MAPPING.md` for how each audition requirement is addressed.
