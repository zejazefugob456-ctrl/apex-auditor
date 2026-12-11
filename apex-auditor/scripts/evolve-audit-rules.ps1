param(
    [string]$WorkspacePath = (Get-Location).Path,
    [int]$MinOccurrences = 2
)

$ErrorActionPreference = 'Stop'
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

$logFile = Join-Path $WorkspacePath '.apex-audit-log.md'
$ruleFile = Join-Path $WorkspacePath '.apex-audit.md'

if (-not (Test-Path $logFile)) {
    [PSCustomObject]@{ status = 'NO_LOG'; promoted = @(); message = 'No .apex-audit-log.md found.' } | ConvertTo-Json -Compress
    exit 0
}

$lines = @(Get-Content -Path $logFile -Encoding UTF8 | Where-Object { $_ -match '^\|' -and $_ -notmatch '^\|[-\s|]+\|$' -and $_ -notmatch '^\|\s*时间' })
$counts = @{}

foreach ($line in $lines) {
    $cells = $line.Split('|') | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' }
    if ($cells.Count -ge 4) {
        $fixItem = $cells[3]
        if ($fixItem) {
            if (-not $counts.ContainsKey($fixItem)) { $counts[$fixItem] = 0 }
            $counts[$fixItem] = [int]$counts[$fixItem] + 1
        }
    }
}

$toPromote = @($counts.Keys | Where-Object { $counts[$_] -ge $MinOccurrences })
if ($toPromote.Count -eq 0) {
    [PSCustomObject]@{ status = 'OK'; promoted = @(); message = 'No recurring defects reached threshold.' } | ConvertTo-Json -Compress
    exit 0
}

$existing = if (Test-Path $ruleFile) { [System.IO.File]::ReadAllText($ruleFile, $utf8NoBom) } else { "# 项目私有超标准审核规范（.apex-audit.md）`n`n## 自进化沉淀红线`n" }
$added = @()
foreach ($item in $toPromote) {
    if (-not $existing.Contains($item)) {
        $existing = $existing.TrimEnd() + "`n- **[自进化高频红线，已复发 $($counts[$item]) 次]** 事前严防：$item`n"
        $added += $item
    }
}

if ($added.Count -gt 0) {
    [System.IO.File]::WriteAllText($ruleFile, $existing, $utf8NoBom)
}

[PSCustomObject]@{ status = 'EVOLVED'; promotedCount = $added.Count; promoted = @($added) } | ConvertTo-Json -Compress
exit 0
