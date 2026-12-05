<#
.SYNOPSIS
  Idempotent per-project initializer for Antigravity + Gentle AI + Karpathy Full-Stack on Windows.
  Installs rules (<24 KB), skills (progressive disclosure), and ALL MCP servers (including engram & context7)
  strictly inside <Target>\.agents\plugins\gentle-karpathy-stack\ without touching ~/.gemini/config/.
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [string]$Target,

  [Parameter(Mandatory = $true)]
  [ValidateSet('landing', 'ecommerce', 'erp', 'backend', 'fullstack')]
  [string]$Profile,

  [ValidateSet('landing', 'ecommerce', 'erp')]
  [string]$Design = '',

  [switch]$WithSecurity,
  [switch]$NoSecurity,
  [switch]$WithDb,
  [switch]$WithClaudeMcp,
  [switch]$InstallGitHook,
  [switch]$RefreshSkillCache,
  [switch]$Force
)

$ErrorActionPreference = 'Stop'

function Write-Info($msg)    { Write-Host "[INFO] $msg" -ForegroundColor Cyan }
function Write-Ok($msg)      { Write-Host "[OK]   $msg" -ForegroundColor Green }
function Write-Warn($msg)    { Write-Host "[WARN] $msg" -ForegroundColor Yellow }

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot  = Split-Path -Parent $ScriptDir
$CacheDir  = Join-Path $RepoRoot ".cache\skills"

# Resolve profile flags
$HasFrontend = $Profile -in @('landing', 'ecommerce', 'erp', 'fullstack')
if ($Profile -eq 'fullstack') {
  $DesignArchetype = if ($Design) { $Design } else { 'erp' }
} elseif ($HasFrontend) {
  $DesignArchetype = $Profile
} else {
  $DesignArchetype = ''
}

$EnableSecurity = if ($WithSecurity) { $true } elseif ($NoSecurity) { $false } else { $Profile -ne 'landing' }
$IncludeDbSkill = $WithDb -or ($Profile -in @('backend', 'erp', 'fullstack'))

# Resolve target directory
New-Item -ItemType Directory -Force -Path $Target | Out-Null
$TargetDir = (Resolve-Path $Target).Path
$PluginDir = Join-Path $TargetDir ".agents\plugins\gentle-karpathy-stack"
$PluginRulesDir  = Join-Path $PluginDir "rules"
$PluginSkillsDir = Join-Path $PluginDir "skills"

New-Item -ItemType Directory -Force -Path $PluginRulesDir, $PluginSkillsDir | Out-Null

function Sync-DirectoryClean($src, $dst) {
  if (Test-Path $dst) { Remove-Item -Recurse -Force $dst }
  New-Item -ItemType Directory -Force -Path $dst | Out-Null
  Copy-Item -Path (Join-Path $src "*") -Destination $dst -Recurse -Force
}

function Sparse-Clone($repoUrl, $tmpDir, [string[]]$paths) {
  $prevEap = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    & git clone --quiet --depth 1 --filter=blob:none --sparse $repoUrl $tmpDir 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Failed to clone $repoUrl" }
    & git -C $tmpDir sparse-checkout set @paths 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Failed sparse-checkout on $repoUrl" }
  } finally {
    $ErrorActionPreference = $prevEap
  }
}

function Ensure-SkillCached($skillName, [scriptblock]$fetchBlock) {
  $cached = Join-Path $CacheDir $skillName
  if ($RefreshSkillCache -or -not (Test-Path (Join-Path $cached "SKILL.md"))) {
    New-Item -ItemType Directory -Force -Path $CacheDir | Out-Null
    & $fetchBlock $cached
  }
  return $cached
}

# ------------------------------------------------------------------------------
# 1. Plugin Manifest (Antigravity Workspace Plugin)
# ------------------------------------------------------------------------------
$pluginManifest = [ordered]@{
  name       = "gentle-karpathy-stack"
  repository = "https://github.com/chili4/antigravity-gentle-karpathy-stack"
}
$pluginManifestPath = Join-Path $PluginDir "plugin.json"
($pluginManifest | ConvertTo-Json -Depth 5) + "`n" | Set-Content -Path $pluginManifestPath -Encoding UTF8
Write-Ok "Written $pluginManifestPath"

# ------------------------------------------------------------------------------
# 2. Consolidated Rules (< 24 KB Antigravity quota)
# ------------------------------------------------------------------------------
function Strip-Frontmatter([string]$content) {
  return [regex]::Replace($content, '^\s*---\r?\n[\s\S]*?\r?\n---\r?\n*', '')
}

$ruleFiles = @(
  (Join-Path $RepoRoot "rules\karpathy-rules.md"),
  (Join-Path $RepoRoot "rules\stack-routing.md"),
  (Join-Path $RepoRoot "rules\spanish-neutral-style.md")
)

$ruleParts = @("# Gentle AI + Karpathy Project-Local Rules`n")
foreach ($rf in $ruleFiles) {
  $raw = Get-Content -Path $rf -Raw -Encoding UTF8
  $ruleParts += (Strip-Frontmatter $raw).Trim()
}

$consolidatedRules = ($ruleParts -join "`n`n---`n`n") + "`n"
$consolidatedRulesPath = Join-Path $PluginRulesDir "AGENTS.md"
[System.IO.File]::WriteAllText($consolidatedRulesPath, $consolidatedRules, [System.Text.UTF8Encoding]::new($false))

$byteSize = (Get-Item $consolidatedRulesPath).Length
if ($byteSize -ge 24000) {
  throw "Consolidated rule file exceeds Antigravity 24 KB limit ($byteSize bytes)!"
}
Write-Ok "Consolidated plugin rules written: $consolidatedRulesPath ($byteSize bytes < 24000)"

# ------------------------------------------------------------------------------
# 3. Project-Local Skills (Progressive Disclosure, Zero Bloat)
# ------------------------------------------------------------------------------
Write-Info "Installing project-local skills into $PluginSkillsDir..."
Sync-DirectoryClean (Join-Path $RepoRoot "skills\karpathy-guidelines") (Join-Path $PluginSkillsDir "karpathy-guidelines")
Write-Ok "Skill installed: karpathy-guidelines"

if ($HasFrontend) {
  $impCache = Ensure-SkillCached "impeccable" {
    param($dst)
    Write-Info "Fetching impeccable skill from pbakaus/impeccable..."
    $tmp = Join-Path $env:TEMP ("imp_" + [guid]::NewGuid().ToString("N"))
    try {
      Sparse-Clone "https://github.com/pbakaus/impeccable.git" $tmp @(".agents/skills/impeccable")
      Sync-DirectoryClean (Join-Path $tmp ".agents\skills\impeccable") $dst
    } finally {
      Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $tmp
    }
  }
  Sync-DirectoryClean $impCache (Join-Path $PluginSkillsDir "impeccable")
  Write-Ok "Skill installed: impeccable"
}

if ($EnableSecurity) {
  $tobSkills = @("differential-review", "sharp-edges", "fp-check", "insecure-defaults")
  $needFetch = $RefreshSkillCache
  foreach ($s in $tobSkills) {
    if (-not (Test-Path (Join-Path $CacheDir "$s\SKILL.md"))) { $needFetch = $true }
  }

  if ($needFetch) {
    Write-Info "Fetching 4 surgical security skills from trailofbits/skills..."
    $tmp = Join-Path $env:TEMP ("tob_" + [guid]::NewGuid().ToString("N"))
    try {
      Sparse-Clone "https://github.com/trailofbits/skills.git" $tmp @(
        "plugins/differential-review/skills/differential-review",
        "plugins/sharp-edges/skills/sharp-edges",
        "plugins/fp-check/skills/fp-check",
        "plugins/insecure-defaults"
      )
      Sync-DirectoryClean (Join-Path $tmp "plugins\differential-review\skills\differential-review") (Join-Path $CacheDir "differential-review")
      Sync-DirectoryClean (Join-Path $tmp "plugins\sharp-edges\skills\sharp-edges") (Join-Path $CacheDir "sharp-edges")
      Sync-DirectoryClean (Join-Path $tmp "plugins\fp-check\skills\fp-check") (Join-Path $CacheDir "fp-check")

      $idDst = Join-Path $CacheDir "insecure-defaults"
      if (Test-Path $idDst) { Remove-Item -Recurse -Force $idDst }
      New-Item -ItemType Directory -Force -Path $idDst | Out-Null
      foreach ($sub in @("commands", "references", "workflows")) {
        $srcSub = Join-Path $tmp "plugins\insecure-defaults\$sub"
        if (Test-Path $srcSub) { Copy-Item -Path $srcSub -Destination (Join-Path $idDst $sub) -Recurse -Force }
      }
      $idReadme = Join-Path $tmp "plugins\insecure-defaults\README.md"
      if (Test-Path $idReadme) { Copy-Item $idReadme (Join-Path $idDst "README.md") -Force }

      $idSkillMd = @"
---
name: insecure-defaults
description: >-
  Audit code and configuration for insecure default settings: fail-open security,
  default credentials, fallback secrets, weak cryptography, permissive access
  controls, and debug leakage. Load when creating or auditing routes, auth
  guards, middleware, or runtime configurations.
---

# Insecure Defaults Audit

Follow the structured audit procedure in [commands/audit.md](./commands/audit.md)
and consult the pattern catalogs under [references/](./references/) before
confirming findings:

- [fail-open-security.md](./references/fail-open-security.md)
- [default-credentials.md](./references/default-credentials.md)
- [fallback-secrets.md](./references/fallback-secrets.md)
- [permissive-access.md](./references/permissive-access.md)
- [weak-crypto.md](./references/weak-crypto.md)
- [debug-features.md](./references/debug-features.md)
"@
      [System.IO.File]::WriteAllText((Join-Path $idDst "SKILL.md"), $idSkillMd + "`n", [System.Text.UTF8Encoding]::new($false))
    } finally {
      Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $tmp
    }
  }

  foreach ($s in $tobSkills) {
    Sync-DirectoryClean (Join-Path $CacheDir $s) (Join-Path $PluginSkillsDir $s)
    Write-Ok "Skill installed: $s"
  }
}

if ($IncludeDbSkill) {
  $pgCache = Ensure-SkillCached "supabase-postgres-best-practices" {
    param($dst)
    Write-Info "Fetching supabase-postgres-best-practices skill..."
    $tmp = Join-Path $env:TEMP ("pg_" + [guid]::NewGuid().ToString("N"))
    try {
      Sparse-Clone "https://github.com/supabase/agent-skills.git" $tmp @("skills/supabase-postgres-best-practices")
      Sync-DirectoryClean (Join-Path $tmp "skills\supabase-postgres-best-practices") $dst
    } finally {
      Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $tmp
    }
  }
  Sync-DirectoryClean $pgCache (Join-Path $PluginSkillsDir "supabase-postgres-best-practices")
  Write-Ok "Skill installed: supabase-postgres-best-practices"
}

# ------------------------------------------------------------------------------
# 4. Project-Local MCP Servers (Plugin + .agents/mcp_config.json + optional .mcp.json)
# ------------------------------------------------------------------------------
$mcpServers = [ordered]@{}

# Core MCPs (project-local instead of global!)
$mcpServers["engram"] = [ordered]@{
  command = "engram"
  args    = @("mcp")
}
$mcpServers["context7"] = [ordered]@{
  command = "npx"
  args    = @("-y", "@upstash/context7-mcp@latest")
}

if ($HasFrontend) {
  $mcpServers["shadcn"] = [ordered]@{
    command = "npx"
    args    = @("-y", "shadcn@latest", "mcp")
  }
  $mcpServers["playwright"] = [ordered]@{
    command = "npx"
    args    = @("-y", "@playwright/mcp@latest", "--headless")
  }
}

if ($EnableSecurity) {
  $semgrepCmd = Get-Command semgrep -ErrorAction SilentlyContinue
  $useCliSemgrep = $false
  if ($semgrepCmd) {
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    & semgrep mcp --help 2>&1 | Out-Null
    $sgCode = $LASTEXITCODE
    $ErrorActionPreference = $prevEap
    if ($sgCode -eq 0) { $useCliSemgrep = $true }
  }

  if ($useCliSemgrep) {
    $mcpServers["semgrep"] = [ordered]@{
      command = "semgrep"
      args    = @("mcp")
    }
  } else {
    $mcpServers["semgrep"] = [ordered]@{
      command = "uvx"
      args    = @("semgrep-mcp")
    }
  }

  $mcpServers["socket"] = [ordered]@{
    url = "https://mcp.socket.dev/"
  }
}

if ($WithDb) {
  $mcpServers["postgres"] = [ordered]@{
    command = "powershell.exe"
    args    = @(
      "-NoProfile",
      "-Command",
      "if (Test-Path .env) { Get-Content .env | ForEach-Object { if (`$_ -match '^\s*([^#=]+?)=(.*)$') { [Environment]::SetEnvironmentVariable(`$matches[1].Trim(), `$matches[2].Trim()) } } }; if (-not `$env:DATABASE_URI -and `$env:DATABASE_URL) { `$env:DATABASE_URI = `$env:DATABASE_URL }; `$uri = `$env:DATABASE_URI -replace '@(localhost|127\.0\.0\.1)(:|/)', '@host.docker.internal`$2'; & docker run -i --rm -e `"DATABASE_URI=`$uri`" crystaldba/postgres-mcp --access-mode=restricted"
    )
  }
}

function Merge-McpJson($targetPath, $newServers, [bool]$claudeFormat) {
  $existing = [ordered]@{ mcpServers = [ordered]@{} }
  if (Test-Path $targetPath) {
    $raw = Get-Content -Path $targetPath -Raw -Encoding UTF8
    if ($raw.Trim()) {
      $parsed = $raw | ConvertFrom-Json
      if ($parsed.mcpServers) {
        foreach ($prop in $parsed.mcpServers.PSObject.Properties) {
          $existing.mcpServers[$prop.Name] = $prop.Value
        }
      }
    }
  }

  foreach ($key in $newServers.Keys) {
    if (-not $existing.mcpServers.Contains($key)) {
      $entry = [ordered]@{}
      foreach ($k in $newServers[$key].Keys) { $entry[$k] = $newServers[$key][$k] }
      if ($claudeFormat -and $entry.Contains("url")) {
        $u = $entry["url"]
        $entry.Remove("url")
        $entry = [ordered]@{ type = "http"; url = $u }
      }
      $existing.mcpServers[$key] = $entry
    }
  }

  $parent = Split-Path -Parent $targetPath
  New-Item -ItemType Directory -Force -Path $parent | Out-Null
  $json = ($existing | ConvertTo-Json -Depth 10) + "`n"
  [System.IO.File]::WriteAllText($targetPath, $json, [System.Text.UTF8Encoding]::new($false))
}

# Remove legacy duplicate plugin mcp_config.json if present so Antigravity loads each server only once via .agents/mcp_config.json
$pluginMcpPath = Join-Path $PluginDir "mcp_config.json"
if (Test-Path $pluginMcpPath) { Remove-Item -Force $pluginMcpPath }

$workspaceMcpPath = Join-Path $TargetDir ".agents\mcp_config.json"
Merge-McpJson $workspaceMcpPath $mcpServers $false
Write-Ok "Synced workspace MCP config (single source, no duplicates): $workspaceMcpPath"

if ($WithClaudeMcp -or (Test-Path (Join-Path $TargetDir ".mcp.json"))) {
  $claudeMcpPath = Join-Path $TargetDir ".mcp.json"
  Merge-McpJson $claudeMcpPath $mcpServers $true
  Write-Ok "Synced Claude MCP config: $claudeMcpPath"
}

# ------------------------------------------------------------------------------
# 5. Project Contract (AGENTS.md) & Design Contract (DESIGN.md)
# ------------------------------------------------------------------------------
$agentsPath = Join-Path $TargetDir "AGENTS.md"
if (-not (Test-Path $agentsPath) -or $Force) {
  $enabledList = @("engram", "context7")
  if ($HasFrontend)    { $enabledList += @("shadcn", "playwright") }
  if ($EnableSecurity) { $enabledList += @("semgrep", "socket") }
  if ($WithDb)         { $enabledList += "postgres (restricted)" }

  $tpl = Get-Content (Join-Path $RepoRoot "templates\AGENTS.md") -Raw -Encoding UTF8
  $designVal = if ($HasFrontend) { "./DESIGN.md" } else { "N/A" }
  $secVal    = if ($EnableSecurity) { "enabled" } else { "disabled" }
  $dbVal     = if ($WithDb) { "postgres-restricted" } else { "none" }
  $rendered  = $tpl.Replace("<PROFILE_ARCHETYPE>", $Profile)
  $rendered  = $rendered.Replace("<DESIGN_CONTRACT>", $designVal)
  $rendered  = $rendered.Replace("<ENABLED_MCPS>", ($enabledList -join ", "))
  $rendered  = $rendered.Replace("<SECURITY_GATE>", $secVal)
  $rendered  = $rendered.Replace("<DB_PROFILE>", $dbVal)
  [System.IO.File]::WriteAllText($agentsPath, $rendered, [System.Text.UTF8Encoding]::new($false))
  Write-Ok "Written $agentsPath"
} else {
  Write-Info "Preserving existing $agentsPath (use -Force to overwrite)."
}

if ($HasFrontend) {
  $designPath = Join-Path $TargetDir "DESIGN.md"
  if (-not (Test-Path $designPath) -or $Force) {
    Copy-Item (Join-Path $RepoRoot "templates\design\$DesignArchetype.DESIGN.md") $designPath -Force
    Write-Ok "Written $designPath ($DesignArchetype archetype)"
  } else {
    Write-Info "Preserving existing $designPath (use -Force to overwrite)."
  }
}

# ------------------------------------------------------------------------------
# 6. Git Pre-Commit Hook (--InstallGitHook)
# ------------------------------------------------------------------------------
if ($InstallGitHook) {
  $gitDir = Join-Path $TargetDir ".git"
  if (Test-Path $gitDir) {
    $hooksDir = Join-Path $gitDir "hooks"
    New-Item -ItemType Directory -Force -Path $hooksDir | Out-Null
    $hookSrc = Join-Path $RepoRoot "templates\hooks\pre-commit-semgrep.sh"
    $hookDst = Join-Path $hooksDir "pre-commit"
    Copy-Item $hookSrc $hookDst -Force
    Write-Ok "Installed Semgrep pre-commit hook at $hookDst"
  } else {
    Write-Warn "-InstallGitHook requested, but $TargetDir is not a Git repository."
  }
}

Write-Ok "Per-project stack initialization complete at $TargetDir (profile: $Profile). Global ~/.gemini/config untouched."
