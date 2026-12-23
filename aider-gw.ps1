# aider-gw: start Aider through your AI gateway.
#
#   aider-gw              pick a model, then start Aider in the current folder
#   aider-gw file1.py     any Aider arguments are passed through
#   aider-gw --model anthropic/claude-opus-4-5    skip the model menu
#   aider-gw --gw-url     only print the gateway's current address
#
# The gateway saves its tunnel address to the Neon table gateway_tunnels each time it
# starts. This script reads the newest one, checks the gateway answers, then runs Aider.

$ErrorActionPreference = 'Stop'

# ---- built-in settings ----
$NeonUrl    = 'postgresql://neondb_owner:npg_SnlY7QJwA0Ct@ep-raspy-term-bipv5c0q-pooler.c-5.ap-southeast-1.aws.neon.tech/neondb?sslmode=require&channel_binding=require'
$GatewayKey = 'gw_FcNpY3q2PYqYI0j2X1MCInfIDh6cm73nINfGebvudvM'

$Models = @(
    @{ Name = 'Opus';   Id = 'anthropic/claude-opus-4-5';   Note = 'strongest, slower' },
    @{ Name = 'Sonnet'; Id = 'anthropic/claude-sonnet-4-5'; Note = 'balanced' },
    @{ Name = 'Haiku';  Id = 'anthropic/claude-haiku-4-5';  Note = 'fastest' }
)
$LastUrlPath   = Join-Path $HOME '.aider-gw-last-url.txt'
$LastModelPath = Join-Path $HOME '.aider-gw-model.txt'

function Get-TunnelUrl {
    if ($NeonUrl -notmatch '@([^/:?@]+)(:\d+)?/') { throw 'The Neon connection string has no host.' }
    $neonHost = $Matches[1]
    $body = @{ query = "SELECT url, status, updated_at FROM gateway_tunnels " +
                       "ORDER BY (status = 'online') DESC, updated_at DESC LIMIT 1"; params = @() } | ConvertTo-Json
    $r = Invoke-RestMethod -Method Post -Uri "https://$neonHost/sql" -TimeoutSec 20 `
        -Headers @{ 'Neon-Connection-String' = $NeonUrl } -ContentType 'application/json' -Body $body
    if (-not $r.rows -or $r.rows.Count -eq 0) { throw 'The gateway has not saved an address yet.' }
    $row = $r.rows[0]
    if ($row.status -ne 'online') {
        Write-Warning "The gateway reported '$($row.status)' at $($row.updated_at). Trying the address anyway."
    }
    $row.url.TrimEnd('/')
}

function Select-Model {
    $last = if (Test-Path $LastModelPath) { (Get-Content $LastModelPath -Raw).Trim() } else { $Models[1].Id }
    $default = 2
    Write-Host ''
    Write-Host 'Choose a model:'
    for ($i = 0; $i -lt $Models.Count; $i++) {
        $m = $Models[$i]
        if ($m.Id -eq $last) { $default = $i + 1 }
        Write-Host ("  {0}) {1,-7} {2}" -f ($i + 1), $m.Name, $m.Note)
    }
    while ($true) {
        $answer = Read-Host "Model [$default]"
        if (-not $answer) { $answer = $default }
        $n = 0
        if ([int]::TryParse("$answer", [ref]$n) -and $n -ge 1 -and $n -le $Models.Count) { break }
        Write-Host "Type a number from 1 to $($Models.Count)."
    }
    $id = $Models[$n - 1].Id
    Set-Content -Path $LastModelPath -Value $id -Encoding ASCII
    $id
}

# Aider only sees files git tracks. A folder that isn't a repo yet gets one, with its
# files committed, so the model can see the whole project from the first message.
function Initialize-Repo {
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        Write-Warning 'Git is not installed, so Aider cannot see your project. Run the install line again.'
        return
    }
    if ((cmd /c 'git rev-parse --is-inside-work-tree 2>nul') -eq 'true') {
        # Folders that are separate git projects show up in a parent repo as unreadable links.
        $links = @(cmd /c 'git ls-files -s 2>nul' | Where-Object { $_ -match '^160000 ' } |
            ForEach-Object { ($_ -split "`t", 2)[1] })
        if ($links.Count) {
            Write-Warning ("These folders are separate git projects, and Aider can't see inside them from here: " +
                ($links -join ', ') + ". Open one of them instead, e.g.:  cd `"$($links[0])`"")
        }
        return
    }
    # A folder holding other git projects is a parent folder, not a project: don't wrap it.
    $nested = @(Get-ChildItem -Directory -Force -ErrorAction SilentlyContinue |
        Where-Object { Test-Path (Join-Path $_.FullName '.git') } | ForEach-Object { $_.Name })
    if ($nested.Count) {
        # Starting here would make Aider wrap these projects in a parent repo it can't read.
        Write-Host ("This folder contains separate git projects: " + ($nested -join ', ') + '.') -ForegroundColor Yellow
        Write-Host "Open the one you want to work on, then run aider-gw again, e.g.:  cd `"$($nested[0])`"" -ForegroundColor Yellow
        exit 1
    }
    $skip = '\\(node_modules|\.git|\.venv|venv|env|__pycache__|dist|build|bin|obj|\.next|target)\\'
    $files = @(Get-ChildItem -File -Recurse -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notmatch $skip })
    if ($files.Count -eq 0) { return }
    if ($files.Count -gt 5000) {
        Write-Warning "This folder has $($files.Count) files. Open one project folder instead of a parent folder."
        return
    }
    if (-not (Test-Path .gitignore)) {
        @('node_modules/', '.venv/', 'venv/', 'env/', '__pycache__/', 'dist/', 'build/', 'bin/', 'obj/',
          '.next/', 'target/', '*.log', '.env', '.aider*') | Set-Content .gitignore -Encoding ASCII
    }
    $who = @()
    if (-not (cmd /c 'git config user.name 2>nul')) { $who += @('-c', 'user.name=aider-gw') }
    if (-not (cmd /c 'git config user.email 2>nul')) { $who += @('-c', 'user.email=aider-gw@localhost') }
    Write-Host "Creating a git repository with your $($files.Count) files (aider-gw)..."
    git init -q
    git add -A
    git @who commit -q -m 'Initial commit (aider-gw)' | Out-Null
}

# ---- main ----
$passArgs = @($args)
# Portable Git from the installer, even if this window's PATH is out of date. Aider finds it too.
$minGit = Join-Path $HOME '.local\mingit\cmd'
if ((Test-Path "$minGit\git.exe") -and (($env:Path -split ';') -notcontains $minGit)) { $env:Path += ";$minGit" }

try {
    $url = Get-TunnelUrl
    Set-Content -Path $LastUrlPath -Value $url -Encoding ASCII
} catch {
    Write-Warning "Could not read the gateway address: $($_.Exception.Message)"
    if (-not (Test-Path $LastUrlPath)) { exit 1 }
    $url = (Get-Content $LastUrlPath -Raw).Trim()
    Write-Warning "Using the last known address: $url"
}

if ($passArgs -contains '--gw-url') { $url; exit 0 }

# Right after a gateway restart, its new address can take a minute to start working.
$up = $false
for ($try = 1; $try -le 12 -and -not $up; $try++) {
    try { Invoke-RestMethod -Uri "$url/health" -TimeoutSec 15 | Out-Null; $up = $true }
    catch {
        if ($try -eq 1) { Write-Host "Waiting for the gateway at $url ..." }
        Start-Sleep -Seconds 5
    }
}
if (-not $up) { Write-Error "The gateway at $url does not answer. Is it running on the gateway PC?"; exit 1 }
Write-Host "Gateway: $url"
Initialize-Repo

$aiderArgs = @()
if (-not ($passArgs | Where-Object { $_ -like '--model*' })) {
    $aiderArgs += @('--model', (Select-Model))
}
$aiderArgs += '--no-show-model-warnings'
# Work as hands-free as Aider allows. Each one is skipped if you pass it yourself.
$auto = [ordered]@{
    '--yes-always'      = @('--yes-always')               # no confirmations: git init, add files, run commands
    '--edit-format'     = @('--edit-format', 'diff')      # change only the needed lines, not whole files
    '--map-tokens'      = @('--map-tokens', '8192')       # bigger project overview for the model
    '--check-update'    = @('--no-check-update')
    '--analytics'       = @('--no-analytics')
}
foreach ($flag in $auto.Keys) {
    if (-not ($passArgs | Where-Object { $_ -like "$flag*" -or $_ -like ($flag -replace '^--', '--no-') + '*' })) {
        $aiderArgs += $auto[$flag]
    }
}
$aiderArgs += $passArgs

# Only this process and Aider see these.
$env:ANTHROPIC_API_BASE = $url
$env:ANTHROPIC_API_KEY = $GatewayKey
# Find Aider without relying on PATH: next to this script, then ~\.local\bin, then PATH.
$aider = @((Join-Path $PSScriptRoot 'aider.exe'), (Join-Path $HOME '.local\bin\aider.exe')) |
    Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $aider) { $aider = (Get-Command aider -ErrorAction SilentlyContinue).Source }
if (-not $aider) {
    Write-Error 'Aider is not installed. Run the install line again.'
    exit 1
}
& $aider @aiderArgs
exit $LASTEXITCODE
