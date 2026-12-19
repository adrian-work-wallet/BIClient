<#
.SYNOPSIS
    Reports the versions of the tooling the local Power BI Desktop loop depends on: installed, and latest where it can be looked up.

.DESCRIPTION
    Compare the output with the baseline table in .github/skills/powerbi-report-development/references/tooling.md.
    Read-only: it changes nothing. 'latest' needs npm and gh; a missing source shows as "n/a".
#>
$rows = New-Object System.Collections.Generic.List[object]
function Add-Row($Item, $Installed, $Latest) { $rows.Add([pscustomobject]@{ Item = $Item; Installed = $Installed; Latest = $Latest }) }

function Get-NpmLatest($Package) {
    if (-not (Get-Command npm -ErrorAction SilentlyContinue)) { return 'n/a' }
    $v = (npm view $Package version 2>$null | Select-Object -First 1)
    if ($v) { $v } else { 'n/a' }
}

# Plugin (Copilot or Claude Code install locations)
$roots = @("$HOME\.copilot\installed-plugins", "$HOME\.claude\plugins") | Where-Object { Test-Path $_ }
$manifest = $null
if ($roots) {
    $manifest = Get-ChildItem -Path $roots -Recurse -Depth 6 -Filter plugin.json -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -like '*powerbi-authoring*' } | Select-Object -First 1
}
$pluginLatest = 'n/a'
if (Get-Command gh -ErrorAction SilentlyContinue) {
    $b64 = gh api repos/microsoft/skills-for-fabric/contents/plugins/powerbi-authoring/.claude-plugin/plugin.json --jq '.content' 2>$null
    if ($b64) { $pluginLatest = ([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String(($b64 -join ''))) | ConvertFrom-Json).version }
}
if ($manifest) {
    Add-Row 'powerbi-authoring plugin' ((Get-Content $manifest.FullName -Raw | ConvertFrom-Json).version) $pluginLatest
    $pluginDir = $manifest.Directory.Parent.FullName
    foreach ($skill in 'powerbi-report-cli', 'semantic-model-authoring') {
        $file = Join-Path $pluginDir "skills\$skill\SKILL.md"
        $ver = if (Test-Path $file) { $m = Select-String -Path $file -Pattern '^\s+version:\s*(\S+)' | Select-Object -First 1; if ($m) { $m.Matches[0].Groups[1].Value } else { 'no version' } } else { 'MISSING' }
        Add-Row "skill: $skill" $ver 'n/a'
    }
} else {
    Add-Row 'powerbi-authoring plugin' 'MISSING' $pluginLatest
}

# Bridge CLI
$cli = if (Get-Command powerbi-report-author -ErrorAction SilentlyContinue) { (powerbi-report-author --version 2>$null | Select-Object -First 1) } else { 'MISSING' }
Add-Row 'powerbi-report-author CLI' $cli (Get-NpmLatest '@microsoft/powerbi-report-authoring-cli')

# Modeling MCP server (run through npx with @latest, so read the npx cache)
$mcp = Get-ChildItem "$env:LOCALAPPDATA\npm-cache\_npx\*\node_modules\@microsoft\powerbi-modeling-mcp\package.json" -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1
Add-Row 'powerbi-modeling-mcp server' $(if ($mcp) { (Get-Content $mcp.FullName -Raw | ConvertFrom-Json).version } else { 'not found in npx cache' }) (Get-NpmLatest '@microsoft/powerbi-modeling-mcp')

# Power BI Desktop and Node
$desktop = Get-AppxPackage -Name Microsoft.MicrosoftPowerBIDesktop -ErrorAction SilentlyContinue | Select-Object -First 1
Add-Row 'Power BI Desktop (Store)' $(if ($desktop) { $desktop.Version } else { 'not found (not a Store install?)' }) 'n/a'
Add-Row 'Node.js' $(if (Get-Command node -ErrorAction SilentlyContinue) { (node --version) } else { 'MISSING' }) 'n/a'

$rows | Format-Table -AutoSize | Out-String -Width 200
