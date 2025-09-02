#!/usr/bin/env bash
# Example deploy (sqlcmd or sqlpackage). Adjust connection as needed.
# Requires: sqlcmd in PATH and SQL Server/MI/Azure SQL reachable.

set -euo pipefail
DB="${1:-CrewScheduling}"
SERVER="${2:-localhost}"

echo "Deploying to $SERVER / $DB"
sqlcmd -S "$SERVER" -d "$DB" -b -I -i "./database/deployment/00_full_deploy.sql"
echo "Done."
