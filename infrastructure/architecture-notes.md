# Infrastructure Notes (Logical)

- Primary write node + 2–3 read replicas (reports & heavy reads).
- Synchronous pair in-region (auto-failover), async cross-region geo-replica.
- Point-in-time immutable backups; health probes and read routing.
- Monitoring: Query Store, wait stats, replica lag, backup success, job freshness for `stage.usp_refresh_compliance_windows`.
