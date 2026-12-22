# One-step setup for aider-gw on a Windows PC:
#   1. installs Git (if missing) and Aider
#   2. installs the aider-gw command
#   3. adds it to your PATH
#   4. asks for your credentials and checks they work
# Run it by double-clicking install.cmd. Running it again is safe (it updates).

$ErrorActionPreference = 'Stop'
$Bin = Join-Path $HOME '.local\bin'
New-Item -ItemType Directory -Force $Bin | Out-Null

function Write-Step([string]$text) { Write-Host ''; Write-Host "==> $text" -ForegroundColor Cyan }

function Update-SessionPath {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' +
                [Environment]::GetEnvironmentVariable('Path', 'User') + ";$Bin"
}

# ---- 1. Git (Aider works inside git repositories) ----
Write-Step 'Checking Git'
if (Get-Command git -ErrorAction SilentlyContinue) {
    Write-Host 'Git is installed.'
} elseif (Get-Command winget -ErrorAction SilentlyContinue) {
    Write-Host 'Installing Git...'
    winget install --id Git.Git -e --silent --accept-package-agreements --accept-source-agreements
    Update-SessionPath
} else {
    Write-Warning 'Git is missing. Install it from https://git-scm.com/download/win and run this again.'
}

# ---- 2. Aider ----
Write-Step 'Checking Aider'
$aider = Join-Path $Bin 'aider.exe'
if (Test-Path $aider) {
    Write-Host 'Aider is installed.'
} else {
    Write-Host 'Installing Aider (a few minutes)...'
    # Aider's official installer: needs no Python, puts aider.exe in ~\.local\bin
    powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "irm https://aider.chat/install.ps1 | iex"
    if (-not (Test-Path $aider) -and (Get-Command python -ErrorAction SilentlyContinue)) {
        Write-Host 'Trying again with Python and uv...'
        python -m pip install --user --quiet uv
        python -m uv tool install --force --python python3.12 aider-chat@latest
    }
    if (-not (Test-Path $aider)) { throw 'Aider could not be installed. See the messages above.' }
}

# ---- 3. aider-gw command and PATH ----
Write-Step 'Installing the aider-gw command'
Copy-Item (Join-Path $PSScriptRoot 'aider-gw.ps1'), (Join-Path $PSScriptRoot 'aider-gw.cmd') $Bin -Force
$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
if (($userPath -split ';') -notcontains $Bin) {
    $newPath = if ($userPath) { "$($userPath.TrimEnd(';'));$Bin" } else { $Bin }
    [Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
    Write-Host "Added $Bin to your PATH."
}
Update-SessionPath

# ---- 4. Credentials ----
Write-Step 'Credentials'
$config = Join-Path $HOME '.aider-gw.json'
$ask = $true
if (Test-Path $config) {
    $ask = (Read-Host 'Credentials are already saved. Enter new ones? (y/N)') -match '^[yY]'
}
if ($ask) { & (Join-Path $Bin 'aider-gw.ps1') --gw-setup }

Write-Step 'Checking the connection'
$url = $null
try { $url = & (Join-Path $Bin 'aider-gw.ps1') --gw-url } catch { Write-Warning $_.Exception.Message }
if ($url) {
    Write-Host "Gateway found: $url" -ForegroundColor Green
    Write-Host ''
    Write-Host 'Done. Open a NEW terminal, go to your project folder and type:  aider-gw' -ForegroundColor Green
} else {
    Write-Warning 'Could not find the gateway. Check the credentials and run install.cmd again.'
}
