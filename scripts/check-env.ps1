<#
.SYNOPSIS
  Verifies the local environment can run the research agent on a Claude subscription.
.DESCRIPTION
  Checks that ANTHROPIC_API_KEY is unset, that the Claude Code, Node and npx CLIs are
  available, and that md-to-pdf can render a sample Markdown file to PDF.
  Exits with code 1 if any required check fails.
#>
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$failed = $false

function Write-Check([string]$Name, [bool]$Ok, [string]$Detail) {
  $mark = if ($Ok) { '[ OK ]' } else { '[FAIL]' }
  Write-Output ("{0} {1}{2}" -f $mark, $Name, $(if ($Detail) { " - $Detail" } else { '' }))
}

# 1. Billing: an API key would make Claude Code bill the API instead of the subscription.
$keySet = [bool]$env:ANTHROPIC_API_KEY
Write-Check 'ANTHROPIC_API_KEY unset' (-not $keySet) $(if ($keySet) { 'unset it to use the subscription' })
if ($keySet) { $failed = $true }

# 2. Required CLIs.
foreach ($cmd in 'claude', 'node', 'npx') {
  $found = Get-Command $cmd -ErrorAction SilentlyContinue
  $version = ''
  if ($found) {
    try { $version = (& $cmd --version 2>$null | Select-Object -First 1) } catch { $version = '' }
  }
  Write-Check "$cmd available" ([bool]$found) $version
  if (-not $found) { $failed = $true }
}

# 3. PDF rendering smoke test.
$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("research-agent-check-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
$md = Join-Path $tmp 'check.md'
Set-Content -Path $md -Encoding utf8 -Value "# PDF check`n`n| a | b |`n|---|---|`n| 1 | 2 |`n`n[link](https://example.com)"
Push-Location $root
try {
  & npx --no-install md-to-pdf $md *> $null
  $pdfOk = Test-Path (Join-Path $tmp 'check.pdf')
} catch {
  $pdfOk = $false
} finally {
  Pop-Location
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
Write-Check 'md-to-pdf renders PDF' $pdfOk $(if (-not $pdfOk) { 'run "npm install" in the project root' })
if (-not $pdfOk) { $failed = $true }

if ($failed) { Write-Output 'Environment check failed.'; exit 1 }
Write-Output 'Environment ready.'
