# One-step setup for aider-gw on a Windows PC: installs Git (if missing), Aider and the
# aider-gw command, adds them to your PATH and checks the gateway can be found.
# Install with one line in PowerShell (nothing to download first):
#   irm https://raw.githubusercontent.com/anastoyou/aider-gw/main/install.ps1 | iex
# or double-click install.cmd in a downloaded copy. Running it again is safe (it updates).

& {   # own scope: nothing but PATH leaks into the caller's session when run with iex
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
$MinGit = Join-Path $HOME '.local\mingit'
function Add-UserPath([string]$dir) {
    $p = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (($p -split ';') -notcontains $dir) {
        [Environment]::SetEnvironmentVariable('Path', $(if ($p) { "$($p.TrimEnd(';'));$dir" } else { $dir }), 'User')
    }
}
if (-not (Get-Command git -ErrorAction SilentlyContinue) -and (Get-Command winget -ErrorAction SilentlyContinue)) {
    Write-Host 'Installing Git with winget...'
    try { winget install --id Git.Git -e --silent --scope user --accept-package-agreements --accept-source-agreements } catch { }
    Update-SessionPath
}
if (-not (Get-Command git -ErrorAction SilentlyContinue) -and -not (Test-Path "$MinGit\cmd\git.exe")) {
    # Portable Git from the official Git for Windows releases: no admin rights, no installer.
    Write-Host 'Downloading portable Git (MinGit)...'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $rel = Invoke-RestMethod 'https://api.github.com/repos/git-for-windows/git/releases/latest' -Headers @{ 'User-Agent' = 'aider-gw' }
    $asset = $rel.assets | Where-Object { $_.name -match '^MinGit-[\d.]+(\.windows\.\d+)?-64-bit\.zip$' } | Select-Object -First 1
    if (-not $asset) { throw 'Could not find portable Git to download. Install Git from https://git-scm.com/download/win' }
    $zip = Join-Path $env:TEMP $asset.name
    Invoke-WebRequest -UseBasicParsing $asset.browser_download_url -OutFile $zip
    Remove-Item $MinGit -Recurse -Force -ErrorAction SilentlyContinue
    Expand-Archive $zip $MinGit -Force
    Remove-Item $zip -ErrorAction SilentlyContinue
}
if (Test-Path "$MinGit\cmd\git.exe") {
    Add-UserPath "$MinGit\cmd"
    $env:Path += ";$MinGit\cmd"
}
if (Get-Command git -ErrorAction SilentlyContinue) {
    Write-Host "Git is installed: $(git --version)"
    # Commits need a name and email. Set this PC's user name if none is set yet.
    if (-not (cmd /c 'git config --global user.name 2>nul')) { git config --global user.name $env:USERNAME }
    if (-not (cmd /c 'git config --global user.email 2>nul')) {
        git config --global user.email "$($env:USERNAME)@$($env:COMPUTERNAME.ToLower()).local"
    }
} else {
    throw 'Git could not be installed. Install it from https://git-scm.com/download/win and run this again.'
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
$Repo = 'https://raw.githubusercontent.com/anastoyou/aider-gw/main'
foreach ($f in 'aider-gw.ps1', 'aider-gw.cmd') {
    $local = if ($PSScriptRoot) { Join-Path $PSScriptRoot $f } else { $null }
    if ($local -and (Test-Path $local)) {
        Copy-Item $local $Bin -Force                       # run from a downloaded copy
    } else {
        Invoke-WebRequest -UseBasicParsing "$Repo/$f" -OutFile (Join-Path $Bin $f)   # one-line install
    }
}
$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
if (($userPath -split ';') -notcontains $Bin) {
    $newPath = if ($userPath) { "$($userPath.TrimEnd(';'));$Bin" } else { $Bin }
    [Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
    Write-Host "Added $Bin to your PATH."
}
Update-SessionPath
# Settings file from older versions: no longer used.
Remove-Item (Join-Path $HOME '.aider-gw.json') -ErrorAction SilentlyContinue

# ---- 4. Check ----
Write-Step 'Checking the connection'
$url = $null
try { $url = & (Join-Path $Bin 'aider-gw.ps1') --gw-url } catch { Write-Warning $_.Exception.Message }
if ($url) {
    Write-Host "Gateway found: $url" -ForegroundColor Green
    Write-Host ''
    Write-Host 'Done. Go to your project folder and type:  aider-gw' -ForegroundColor Green
} else {
    Write-Warning 'Could not find the gateway. Is it running on the gateway PC?'
}
}
