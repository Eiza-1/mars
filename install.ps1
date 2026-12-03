# Install, update, check, or remove the MARS skills (mars and mars-setup) for Claude Code or Codex on Windows PowerShell.
#   irm https://raw.githubusercontent.com/Eiza-1/mars/main/install.ps1 | iex
#   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/Eiza-1/mars/main/install.ps1))) -Check
#   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/Eiza-1/mars/main/install.ps1))) -Update
#   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/Eiza-1/mars/main/install.ps1))) -Uninstall
# Add "-Agent codex" to target Codex (~\.agents\skills) instead of Claude Code.

param(
    [switch]$Check,
    [switch]$Update,
    [switch]$Uninstall,
    [ValidateSet('claude', 'codex')]
    [string]$Agent = 'claude'
)

$ErrorActionPreference = 'Stop'
# Windows PowerShell 5.1 defaults to older TLS versions that GitHub rejects.
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$Repo = 'Eiza-1/mars'
$Branch = 'main'
if ($Agent -eq 'codex') {
    $Dest = Join-Path (Join-Path (Join-Path $HOME '.agents') 'skills') 'mars'
    $AgentName = 'Codex'
}
else {
    $ConfigDir = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HOME '.claude' }
    $Dest = Join-Path (Join-Path $ConfigDir 'skills') 'mars'
    $AgentName = 'Claude Code'
}
$Raw = "https://raw.githubusercontent.com/$Repo/$Branch"
$Zip = "https://codeload.github.com/$Repo/zip/refs/heads/$Branch"
$Skill = Join-Path 'skills' 'mars'
$SetupSkill = Join-Path 'skills' 'mars-setup'
$SetupDest = Join-Path (Split-Path $Dest -Parent) 'mars-setup'

function Get-InstalledVersion {
    $file = Join-Path $Dest 'VERSION'
    if (Test-Path $file) { return (Get-Content $file -Raw).Trim() }
    return 'none'
}

function Get-LatestVersion {
    return (Invoke-RestMethod -UseBasicParsing "$Raw/VERSION").ToString().Trim()
}

# A git checkout in the install folder is someone's working copy; replacing it would lose their work.
function Assert-NotCheckout {
    foreach ($d in $Dest, $SetupDest) {
        if (Test-Path (Join-Path $d '.git')) {
            throw "MARS: $d is a git checkout. Update it with 'git pull' instead."
        }
    }
}

# Build the new copy next to the old one so a failed copy never leaves a half-installed skill.
function Install-SkillFolder([string]$From, [string]$To, [string]$Root) {
    $staging = "$To.new"
    if (Test-Path $staging) { Remove-Item -Recurse -Force $staging }
    New-Item -ItemType Directory -Path $staging -Force | Out-Null
    Copy-Item -Recurse -Path (Join-Path $From '*') -Destination $staging
    foreach ($f in 'VERSION', 'LICENSE') { Copy-Item -Path (Join-Path $Root $f) -Destination $staging }
    if (Test-Path $To) { Remove-Item -Recurse -Force $To }
    Move-Item -Path $staging -Destination $To
}

function Install-Mars {
    Assert-NotCheckout
    $before = Get-InstalledVersion
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ("mars-" + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $tmp | Out-Null
    try {
        $archive = Join-Path $tmp 'mars.zip'
        Invoke-WebRequest -UseBasicParsing -Uri $Zip -OutFile $archive
        Expand-Archive -Path $archive -DestinationPath $tmp
        $src = Join-Path $tmp "mars-$Branch"
        if (-not (Test-Path (Join-Path (Join-Path $src $Skill) 'SKILL.md'))) { throw 'MARS: downloaded archive has no SKILL.md.' }

        Install-SkillFolder (Join-Path $src $Skill) $Dest $src
        if (Test-Path (Join-Path (Join-Path $src $SetupSkill) 'SKILL.md')) {
            Install-SkillFolder (Join-Path $src $SetupSkill) $SetupDest $src
            Write-Output "mars-setup installed to $SetupDest"
        }
    }
    finally {
        Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
    }

    $after = Get-InstalledVersion
    if ($before -eq 'none') { Write-Output "MARS $after installed to $Dest" }
    elseif ($before -eq $after) { Write-Output "MARS $after reinstalled (already the latest) in $Dest" }
    else { Write-Output "MARS updated from $before to $after in $Dest" }
    Write-Output "Start a new $AgentName session, then ask it to commit or call the mars skill by name."
}

function Test-MarsUpdate {
    $current = Get-InstalledVersion
    $latest = Get-LatestVersion
    if ($current -eq 'none') { Write-Output "MARS is not installed. Latest version: $latest" }
    elseif ($current -eq $latest) { Write-Output "MARS $current is up to date." }
    else { Write-Output "MARS $current is installed; $latest is available. Run the installer with -Update." }
}

function Uninstall-Mars {
    if (-not (Test-Path $Dest)) { Write-Output "MARS is not installed in $Dest"; return }
    Assert-NotCheckout
    if (-not (Test-Path (Join-Path $Dest 'SKILL.md'))) { throw "MARS: $Dest does not look like the MARS skill; leaving it alone." }
    Remove-Item -Recurse -Force $Dest
    Write-Output "MARS removed from $Dest"
    $setupFile = Join-Path $SetupDest 'SKILL.md'
    if ((Test-Path $setupFile) -and (Select-String -Path $setupFile -Pattern '^name: mars-setup' -Quiet)) {
        Remove-Item -Recurse -Force $SetupDest
        Write-Output "mars-setup removed from $SetupDest"
    }
}

if ($Check) { Test-MarsUpdate }
elseif ($Uninstall) { Uninstall-Mars }
else { Install-Mars }
