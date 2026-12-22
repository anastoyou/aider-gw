# aider-gw: start Aider through your AI gateway, using the gateway's current tunnel URL.
#
# The gateway saves its Cloudflare tunnel URL to the Neon table gateway_tunnels each
# time it starts. This script reads that URL (over Neon's HTTPS query endpoint: no
# drivers needed), checks the gateway answers, and runs Aider in the current folder.
#
#   aider-gw --gw-setup        save the Neon connection string, gateway key, instance, model
#   aider-gw                   start Aider in the current folder
#   aider-gw file1.py ...      any Aider arguments are passed through
#   aider-gw --gw-url          only print the current gateway URL
#
# Settings: %USERPROFILE%\.aider-gw.json (or the path in AIDER_GW_CONFIG)
# Last good URL, used when Neon cannot be reached: %USERPROFILE%\.aider-gw-last-url.txt

$ErrorActionPreference = 'Stop'
$ConfigPath = if ($env:AIDER_GW_CONFIG) { $env:AIDER_GW_CONFIG } else { Join-Path $HOME '.aider-gw.json' }
$LastUrlPath = [IO.Path]::ChangeExtension($ConfigPath, $null).TrimEnd('.') + '-last-url.txt'
$DefaultModel = 'anthropic/claude-sonnet-4-5'

function Read-Secret([string]$Prompt) {
    $secure = Read-Host -Prompt $Prompt -AsSecureString
    $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
}

function Save-GwConfig {
    Write-Host 'aider-gw setup. Values are saved to' $ConfigPath
    $neon = Read-Secret 'Neon connection string (postgresql://...; input hidden)'
    $key = Read-Secret 'Gateway API key (input hidden)'
    $instance = Read-Host 'Gateway instance name [ANAS-ADMIN]'
    if (-not $instance) { $instance = 'ANAS-ADMIN' }
    $model = Read-Host "Aider model [$DefaultModel]"
    if (-not $model) { $model = $DefaultModel }
    $cfg = [ordered]@{ neon_url = $neon.Trim(); api_key = $key.Trim(); instance = $instance.Trim(); model = $model.Trim() }
    $cfg | ConvertTo-Json | Set-Content -Path $ConfigPath -Encoding ASCII
    # Only the current user may read the file: it holds two secrets.
    icacls $ConfigPath /inheritance:r /grant:r "$($env:USERNAME):(R,W)" | Out-Null
    Write-Host 'Saved.'
}

function Get-GwConfig {
    if (-not (Test-Path $ConfigPath)) { throw "No settings yet. Run: aider-gw --gw-setup" }
    $cfg = Get-Content $ConfigPath -Raw | ConvertFrom-Json
    foreach ($name in 'neon_url', 'api_key', 'instance') {
        if (-not $cfg.$name) { throw "Setting '$name' is empty in $ConfigPath. Run: aider-gw --gw-setup" }
    }
    if (-not $cfg.model) { $cfg | Add-Member -NotePropertyName model -NotePropertyValue $DefaultModel }
    $cfg
}

function Get-TunnelUrl($cfg) {
    # Host of the connection string: postgresql://user:password@HOST/db?options
    if ($cfg.neon_url -notmatch '@([^/:?@]+)(:\d+)?/') { throw 'The Neon connection string has no host.' }
    $neonHost = $Matches[1]
    $body = @{ query = 'SELECT url, status, updated_at FROM gateway_tunnels WHERE instance = $1'
               params = @($cfg.instance) } | ConvertTo-Json
    $r = Invoke-RestMethod -Method Post -Uri "https://$neonHost/sql" -TimeoutSec 20 `
        -Headers @{ 'Neon-Connection-String' = $cfg.neon_url } -ContentType 'application/json' -Body $body
    if (-not $r.rows -or $r.rows.Count -eq 0) { throw "No row for instance '$($cfg.instance)' in gateway_tunnels." }
    $row = $r.rows[0]
    if ($row.status -ne 'online') {
        Write-Warning "The gateway reported '$($row.status)' at $($row.updated_at). Trying the URL anyway."
    }
    $row.url.TrimEnd('/')
}

function Test-Gateway([string]$url) {
    try { Invoke-RestMethod -Uri "$url/health" -TimeoutSec 15 | Out-Null; $true } catch { $false }
}

# ---- main ----
$passArgs = @($args)
if ($passArgs -contains '--gw-setup') { Save-GwConfig; exit 0 }

$cfg = Get-GwConfig
try {
    $url = Get-TunnelUrl $cfg
    Set-Content -Path $LastUrlPath -Value $url -Encoding ASCII
} catch {
    Write-Warning "Could not read the URL from Neon: $($_.Exception.Message)"
    if (-not (Test-Path $LastUrlPath)) { exit 1 }
    $url = (Get-Content $LastUrlPath -Raw).Trim()
    Write-Warning "Using the last known URL: $url"
}

if ($passArgs -contains '--gw-url') { $url; exit 0 }

if (-not (Test-Gateway $url)) {
    Write-Error "The gateway at $url does not answer. Is it running on the gateway PC?"
    exit 1
}
Write-Host "Gateway: $url"

# Only this process and Aider see these; nothing is stored in the system environment.
$env:ANTHROPIC_API_BASE = $url
$env:ANTHROPIC_API_KEY = $cfg.api_key

$aiderArgs = @()
if (-not ($passArgs | Where-Object { $_ -like '--model*' })) {
    $aiderArgs += @('--model', $cfg.model, '--no-show-model-warnings')
}
$aiderArgs += $passArgs
& aider @aiderArgs
exit $LASTEXITCODE
