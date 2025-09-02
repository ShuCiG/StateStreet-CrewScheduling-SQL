param(
  [string]$Server = "localhost",
  [string]$Database = "CrewScheduling"
)
Write-Host "Deploying to $Server / $Database"
sqlcmd -S $Server -d $Database -b -I -i "./database/deployment/00_full_deploy.sql"
Write-Host "Done."
