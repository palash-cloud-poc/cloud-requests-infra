<#
Real Terraform for the live path, run inside a container on the emulator's docker network "floci".
Called only by the self-hosted "floci" runner (terraform-live.yml, live-teardown.yml).
  plan    : terraform plan for one request file, then the live policy on the real plan JSON
  apply   : ensures the landing-zone resource group, applies exactly the saved plan, reads the resource back
  destroy : destroys every live request that has state on this runner (manual teardown)
#>
param(
  [Parameter(Mandatory = $true)][ValidateSet("plan", "apply", "destroy")][string]$Action,
  [string]$File
)
$ErrorActionPreference = "Stop"
$Emu = "http://localhost:4577"
$Sub = "00000000-0000-0000-0000-000000000001"
$Rg = "rg-cloudreq-live"
$StateDir = "D:\floci-state"   # outside the runner workspace, so state survives checkouts
$Ws = (Get-Location).Path

if ($File -and $File -notmatch '^requests/live/[A-Za-z0-9._-]+\.tfvars$') { throw "Not a live request file: $File" }
New-Item -ItemType Directory -Force $StateDir | Out-Null
Invoke-WebRequest "$Emu/_floci/tls-cert" -OutFile "$Ws\floci-az.crt" -UseBasicParsing   # also proves the emulator is up

function Invoke-Tf([string]$Cmd) {
  docker run --rm --network floci -v "${Ws}:/work" -w /work/live -v "${StateDir}:/state" `
    -v "${Ws}\floci-az.crt:/usr/local/share/ca-certificates/floci-az.crt:ro" `
    --entrypoint sh hashicorp/terraform:1.9.8 -c "update-ca-certificates >/dev/null 2>&1; $Cmd"
  if ($LASTEXITCODE -ne 0) { throw "Terraform step failed: $Cmd" }
}
function Get-Key([string]$Path) { $Path -replace '[\\/]', '_' }
function Get-InitCmd([string]$Key) { "terraform init -input=false -no-color -reconfigure -backend-config=path=/state/$Key.tfstate" }
function Add-Summary([string]$Text) {
  Write-Host $Text
  if ($env:GITHUB_STEP_SUMMARY) { [IO.File]::AppendAllText($env:GITHUB_STEP_SUMMARY, "$Text`n") }
}

if ($Action -eq "plan") {
  $Key = Get-Key $File
  Remove-Item "$StateDir\$Key.plan*" -ErrorAction SilentlyContinue
  Invoke-Tf "$(Get-InitCmd $Key) && terraform plan -input=false -no-color -var-file=/work/$File -out=/state/$Key.plan && terraform show -json /state/$Key.plan > /state/$Key.plan.json"
  py policy/check_policy.py --plan "$StateDir\$Key.plan.json" --live
  if ($LASTEXITCODE -ne 0) { Remove-Item "$StateDir\$Key.plan*"; throw "Live policy failed on the real plan." }
  Add-Summary "Real plan for $File passed the live policy. Waiting for the azure-live deployment approval."
}
elseif ($Action -eq "apply") {
  $Key = Get-Key $File
  if (-not (Test-Path "$StateDir\$Key.plan")) { throw "No checked plan for $File. The live-plan job must pass first." }
  # Landing zone: the one platform-owned resource group the live path may use (idempotent PUT).
  Invoke-RestMethod -Method Put -Uri "$Emu/subscriptions/$Sub/resourcegroups/${Rg}?api-version=2021-04-01" `
    -ContentType "application/json" -Body '{"location":"southeastasia"}' | Out-Null
  # Apply exactly the plan that passed policy; Terraform refuses it if the state changed since.
  Invoke-Tf "$(Get-InitCmd $Key) && terraform apply -input=false -no-color /state/$Key.plan && terraform output -raw resource_id > /state/$Key.id"
  Remove-Item "$StateDir\$Key.plan*"   # a plan is applied once
  $Id = (Get-Content "$StateDir\$Key.id" -Raw).Trim()
  $Res = Invoke-RestMethod "$Emu${Id}?api-version=2023-01-01"   # read it back from the emulator
  Add-Summary "Created storage account $($Res.name) in $Rg, with a private container 'logs'."
  Add-Summary "resource_id=$Id"
}
else {
  foreach ($F in Get-ChildItem "requests/live" -Filter *.tfvars -ErrorAction SilentlyContinue) {
    $Rel = "requests/live/$($F.Name)"
    $Key = Get-Key $Rel
    if (-not (Test-Path "$StateDir\$Key.tfstate")) { continue }
    Invoke-Tf "$(Get-InitCmd $Key) && terraform destroy -auto-approve -input=false -no-color -var-file=/work/$Rel"
    Add-Summary "Destroyed the resources of $Rel."
  }
}
