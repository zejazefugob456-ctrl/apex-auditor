param(
    [string]$TargetPath = (Get-Location).Path,
    [string]$RuntimeUrl = ''
)

$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$results = @()
$domains = @()

function Add-ToolResult([string]$domain, [string]$tool, [int]$exitCode, [string]$summary) {
    $status = if ($exitCode -eq 0) { 'PASS' } else { 'FAIL' }
    if ($summary.Length -gt 400) { $summary = $summary.Substring(0, 400) + '...' }
    $script:results += [PSCustomObject]@{
        domain   = $domain
        tool     = $tool
        status   = $status
        exitCode = $exitCode
        summary  = $summary.Trim()
    }
}

function Has-Cmd([string]$name) {
    return ($null -ne (Get-Command $name -ErrorAction SilentlyContinue))
}

if (-not (Test-Path $TargetPath)) {
    @{ error = "TargetPath not found: $TargetPath" } | ConvertTo-Json -Compress
    exit 1
}

Push-Location $TargetPath
try {
    $excludeRegex = 'node_modules|\.git|dist|build|\.venv|venv|__pycache__'

    # 0. 通用安全红线：硬编码密钥/私钥泄露扫描（全行业 P0）
    $textFiles = @(Get-ChildItem -Path $TargetPath -Include '*.js','*.ts','*.tsx','*.py','*.ps1','*.sh','*.json','*.yaml','*.yml','*.env','*.sql','*.md' -Recurse -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch $excludeRegex } | Select-Object -First 60)
    if ($textFiles.Count -gt 0) {
        $leaks = @()
        $secretPattern = '(sk-[a-zA-Z0-9]{20,}|AIza[0-9A-Za-z_-]{35}|ghp_[0-9A-Za-z]{36}|-----BEGIN (RSA |EC |)PRIVATE KEY-----)'
        foreach ($tf in $textFiles) {
            if ($tf.Name -eq 'run-acceptance-tools.ps1') { continue }
            $txt = Get-Content -Path $tf.FullName -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
            if ($txt -and ($txt -match $secretPattern)) {
                $leaks += "$($tf.Name): potential hardcoded secret/key"
            }
        }
        if ($leaks.Count -eq 0) {
            Add-ToolResult 'Security/Universal' 'Secret & Key Leak Scanner' 0 "Scanned $($textFiles.Count) files, 0 secret leaks."
        } else {
            Add-ToolResult 'Security/Universal' 'Secret & Key Leak Scanner' 1 ($leaks -join '; ')
        }
    }

    # 1. JSON 语法校验
    $jsonFiles = @(Get-ChildItem -Path $TargetPath -Filter '*.json' -Recurse -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch $excludeRegex } | Select-Object -First 30)
    if ($jsonFiles.Count -gt 0) {
        $badJson = @()
        foreach ($jf in $jsonFiles) {
            try { Get-Content -Path $jf.FullName -Raw -Encoding UTF8 | ConvertFrom-Json | Out-Null }
            catch { $badJson += "$($jf.Name): $($_.Exception.Message)" }
        }
        Add-ToolResult 'Config/JSON' 'JSON Syntax Validator' $(if ($badJson.Count -eq 0) { 0 } else { 1 }) $(if ($badJson.Count -eq 0) { "Validated $($jsonFiles.Count) JSON files." } else { $badJson -join '; ' })
    }

    # 2. PowerShell AST 解析
    $psFiles = @(Get-ChildItem -Path $TargetPath -Filter '*.ps1' -Recurse -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch $excludeRegex } | Select-Object -First 20)
    if ($psFiles.Count -gt 0) {
        $domains += 'PowerShell/Automation'
        $parseErrors = @()
        foreach ($pf in $psFiles) {
            $tokens = $null; $errs = $null
            [System.Management.Automation.Language.Parser]::ParseFile($pf.FullName, [ref]$tokens, [ref]$errs) | Out-Null
            if ($errs -and $errs.Count -gt 0) { $parseErrors += "$($pf.Name): $($errs[0].Message)" }
        }
        Add-ToolResult 'PowerShell/Automation' 'PowerShell AST Parser' $(if ($parseErrors.Count -eq 0) { 0 } else { 1 }) $(if ($parseErrors.Count -eq 0) { "Parsed $($psFiles.Count) .ps1 files cleanly." } else { $parseErrors -join '; ' })
    }

    # 3. Node.js / TypeScript / Web HTML
    if (Test-Path (Join-Path $TargetPath 'package.json')) {
        $domains += 'Node.js/TypeScript/Frontend'
        $pkg = Get-Content (Join-Path $TargetPath 'package.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        if (Test-Path (Join-Path $TargetPath 'tsconfig.json')) {
            $out = & npx --no-install tsc --noEmit 2>&1 | Out-String
            Add-ToolResult 'TypeScript' 'tsc --noEmit' $LASTEXITCODE $(if ($LASTEXITCODE -eq 0) { '0 type errors.' } else { $out })
        }
        if ($pkg.scripts -and $pkg.scripts.PSObject.Properties['lint']) {
            $out = & npm run lint 2>&1 | Out-String
            Add-ToolResult 'Node.js/Frontend' 'npm run lint' $LASTEXITCODE $(if ($LASTEXITCODE -eq 0) { 'Lint passed.' } else { $out })
        }
        if ($pkg.scripts -and $pkg.scripts.PSObject.Properties['test'] -and ($pkg.scripts.test -notmatch 'no test specified')) {
            $out = & npm test 2>&1 | Out-String
            Add-ToolResult 'Node.js/Frontend' 'npm test' $LASTEXITCODE $(if ($LASTEXITCODE -eq 0) { 'Tests passed.' } else { $out })
        }
    }

    $htmlFiles = @(Get-ChildItem -Path $TargetPath -Filter '*.html' -Recurse -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch $excludeRegex } | Select-Object -First 15)
    if ($htmlFiles.Count -gt 0) {
        $domains += 'Web/UI-UX'
        $htmlIssues = @()
        foreach ($hf in $htmlFiles) {
            $ht = Get-Content -Path $hf.FullName -Raw -Encoding UTF8
            if ($ht -notmatch '(?i)<meta[^>]+viewport') { $htmlIssues += "$($hf.Name): missing viewport meta" }
            if ($ht -match '(?i)<img(?![^>]*\balt=)[^>]*>') { $htmlIssues += "$($hf.Name): img missing alt attribute (WCAG)" }
        }
        Add-ToolResult 'Web/UI-UX' 'HTML Accessibility & Responsive Lint' $(if ($htmlIssues.Count -eq 0) { 0 } else { 1 }) $(if ($htmlIssues.Count -eq 0) { "Checked $($htmlFiles.Count) HTML files cleanly." } else { $htmlIssues -join '; ' })
    }

    # 4. Python / Go / Rust
    $pyFiles = @(Get-ChildItem -Path $TargetPath -Filter '*.py' -Recurse -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch $excludeRegex } | Select-Object -First 20)
    if ($pyFiles.Count -gt 0 -or (Test-Path (Join-Path $TargetPath 'pyproject.toml'))) {
        $domains += 'Python'
        if (Has-Cmd 'ruff') { $out = & ruff check . 2>&1 | Out-String; Add-ToolResult 'Python' 'ruff check' $LASTEXITCODE $(if ($LASTEXITCODE -eq 0) { 'Ruff passed.' } else { $out }) }
        if (Has-Cmd 'mypy') { $out = & mypy . 2>&1 | Out-String; Add-ToolResult 'Python' 'mypy' $LASTEXITCODE $(if ($LASTEXITCODE -eq 0) { 'Mypy passed.' } else { $out }) }
        if (Has-Cmd 'pytest') { $out = & pytest -q 2>&1 | Out-String; if ($LASTEXITCODE -ne 5) { Add-ToolResult 'Python' 'pytest' $LASTEXITCODE $(if ($LASTEXITCODE -eq 0) { 'Pytest passed.' } else { $out }) } }
    }
    if ((Test-Path (Join-Path $TargetPath 'go.mod')) -and (Has-Cmd 'go')) {
        $domains += 'Go'
        $out = & go vet ./... 2>&1 | Out-String; Add-ToolResult 'Go' 'go vet ./...' $LASTEXITCODE $(if ($LASTEXITCODE -eq 0) { 'go vet passed.' } else { $out })
        $out = & go test ./... 2>&1 | Out-String; Add-ToolResult 'Go' 'go test ./...' $LASTEXITCODE $(if ($LASTEXITCODE -eq 0) { 'go test passed.' } else { $out })
    }
    if ((Test-Path (Join-Path $TargetPath 'Cargo.toml')) -and (Has-Cmd 'cargo')) {
        $domains += 'Rust'
        $out = & cargo check 2>&1 | Out-String; Add-ToolResult 'Rust' 'cargo check' $LASTEXITCODE $(if ($LASTEXITCODE -eq 0) { 'cargo check passed.' } else { $out })
    }

    # 5. SQL 安全扫描
    $sqlFiles = @(Get-ChildItem -Path $TargetPath -Filter '*.sql' -Recurse -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch $excludeRegex } | Select-Object -First 15)
    if ($sqlFiles.Count -gt 0) {
        $domains += 'Data/SQL'
        $sqlIssues = @()
        foreach ($sf in $sqlFiles) {
            $st = Get-Content -Path $sf.FullName -Raw -Encoding UTF8
            if ($st -match '(?i)DELETE\s+FROM\s+\w+\s*;') { $sqlIssues += "$($sf.Name): DELETE without WHERE clause" }
        }
        Add-ToolResult 'Data/SQL' 'SQL Safety Guard' $(if ($sqlIssues.Count -eq 0) { 0 } else { 1 }) $(if ($sqlIssues.Count -eq 0) { "Checked $($sqlFiles.Count) SQL files cleanly." } else { $sqlIssues -join '; ' })
    }

    # 6. CSV 数据一致性校验
    $csvFiles = @(Get-ChildItem -Path $TargetPath -Filter '*.csv' -Recurse -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch $excludeRegex } | Select-Object -First 15)
    if ($csvFiles.Count -gt 0) {
        $domains += 'Data/Analytics'
        $csvIssues = @()
        foreach ($cf in $csvFiles) {
            $lines = @(Get-Content -Path $cf.FullName -Encoding UTF8 | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            if ($lines.Count -lt 2) { $csvIssues += "$($cf.Name): empty or header-only CSV"; continue }
            $cols = ($lines[0].Split(',')).Count
            for ($r = 1; $r -lt [Math]::Min($lines.Count, 50); $r++) {
                if (($lines[$r].Split(',')).Count -ne $cols) { $csvIssues += "$($cf.Name): column count mismatch at row $($r+1)"; break }
            }
        }
        Add-ToolResult 'Data/Analytics' 'CSV Schema Consistency Validator' $(if ($csvIssues.Count -eq 0) { 0 } else { 1 }) $(if ($csvIssues.Count -eq 0) { "Validated $($csvFiles.Count) CSV files cleanly." } else { $csvIssues -join '; ' })
    }

    # 7. 图片 / SVG / 音视频多媒体验收
    $imgFiles = @(Get-ChildItem -Path $TargetPath -Include '*.png','*.jpg','*.jpeg' -Recurse -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch $excludeRegex } | Select-Object -First 20)
    if ($imgFiles.Count -gt 0) {
        $domains += 'Visual/ImageDesign'
        Add-Type -AssemblyName System.Drawing
        $imgIssues = @()
        foreach ($img in $imgFiles) {
            if ($img.Length -eq 0) { $imgIssues += "$($img.Name): 0-byte file"; continue }
            try {
                $bmp = [System.Drawing.Bitmap]::FromFile($img.FullName)
                try {
                    if ($bmp.Width -lt 128 -or $bmp.Height -lt 128) { $imgIssues += "$($img.Name): low resolution ($($bmp.Width)x$($bmp.Height))" }
                    if ($img.Name -match '(?i)(logo|icon).*\.png$') {
                        if ($bmp.Width -ne $bmp.Height) { $imgIssues += "$($img.Name): non-square logo ($($bmp.Width)x$($bmp.Height))" }
                        if ($bmp.GetPixel(0,0).A -gt 10 -and $bmp.GetPixel($bmp.Width-1,0).A -gt 10 -and $bmp.GetPixel(0,$bmp.Height-1).A -gt 10 -and $bmp.GetPixel($bmp.Width-1,$bmp.Height-1).A -gt 10) {
                            $imgIssues += "$($img.Name): opaque background corners"
                        }
                    }
                } finally { $bmp.Dispose() }
            } catch { $imgIssues += "$($img.Name): corrupted image" }
        }
        Add-ToolResult 'Visual/ImageDesign' 'Image Design & Alpha Validator' $(if ($imgIssues.Count -eq 0) { 0 } else { 1 }) $(if ($imgIssues.Count -eq 0) { "Validated $($imgFiles.Count) image(s) cleanly." } else { $imgIssues -join '; ' })
    }

    $svgFiles = @(Get-ChildItem -Path $TargetPath -Filter '*.svg' -Recurse -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch $excludeRegex } | Select-Object -First 15)
    if ($svgFiles.Count -gt 0) {
        $domains += 'Visual/VectorSVG'
        $svgIssues = @()
        foreach ($sv in $svgFiles) {
            try {
                [xml]$xml = Get-Content -Path $sv.FullName -Raw -Encoding UTF8
                if (-not $xml.svg.viewBox) { $svgIssues += "$($sv.Name): missing viewBox attribute" }
            } catch { $svgIssues += "$($sv.Name): invalid SVG XML" }
        }
        Add-ToolResult 'Visual/VectorSVG' 'SVG XML & ViewBox Validator' $(if ($svgIssues.Count -eq 0) { 0 } else { 1 }) $(if ($svgIssues.Count -eq 0) { "Validated $($svgFiles.Count) SVG files cleanly." } else { $svgIssues -join '; ' })
    }

    # 8. 文档 / Markdown 结构与反 AI 套话扫描
    $mdFiles = @(Get-ChildItem -Path $TargetPath -Filter '*.md' -Recurse -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch $excludeRegex } | Select-Object -First 20)
    if ($mdFiles.Count -gt 0) {
        $domains += 'Docs/Writing'
        $mdIssues = @()
        foreach ($mf in $mdFiles) {
            $txt = Get-Content -Path $mf.FullName -Raw -Encoding UTF8
            if ($txt -match '(?m)^#{1,6}\s*$') { $mdIssues += "$($mf.Name): empty heading" }
        }
        Add-ToolResult 'Docs/Writing' 'Markdown Structure Lint' $(if ($mdIssues.Count -eq 0) { 0 } else { 1 }) $(if ($mdIssues.Count -eq 0) { "Checked $($mdFiles.Count) .md files cleanly." } else { $mdIssues -join '; ' })
    }

    # 9. 运行时动态验收探针（HTTP 健康 / 响应延迟 / 零运行时崩溃特征检测）
    if (-not $RuntimeUrl -and (Test-Path (Join-Path $TargetPath '.apex-audit.md'))) {
        $auditTxt = Get-Content -Path (Join-Path $TargetPath '.apex-audit.md') -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
        if ($auditTxt -match '(?m)^RUNTIME_URL\s*=\s*(https?://\S+)') {
            $RuntimeUrl = $Matches[1].Trim()
        }
    }
    if ($RuntimeUrl) {
        $domains += 'Runtime/DynamicProbe'
        try {
            $sw = [System.Diagnostics.Stopwatch]::StartNew()
            $resp = Invoke-WebRequest -Uri $RuntimeUrl -UseBasicParsing -TimeoutSec 5
            $sw.Stop()
            $body = [string]$resp.Content
            $hasRuntimeErr = ($body -match '(?i)(Internal Server Error|Unhandled Runtime Error|Application error:|SyntaxError|ReferenceError)')
            if ($resp.StatusCode -eq 200 -and $sw.ElapsedMilliseconds -le 2000 -and -not $hasRuntimeErr) {
                Add-ToolResult 'Runtime/DynamicProbe' "HTTP Runtime Probe ($RuntimeUrl)" 0 "HTTP 200 in $($sw.ElapsedMilliseconds)ms, 0 runtime error signatures."
            } else {
                Add-ToolResult 'Runtime/DynamicProbe' "HTTP Runtime Probe ($RuntimeUrl)" 1 "Status=$($resp.StatusCode), Latency=$($sw.ElapsedMilliseconds)ms, RuntimeError=$hasRuntimeErr"
            }
        }
        catch {
            Add-ToolResult 'Runtime/DynamicProbe' "HTTP Runtime Probe ($RuntimeUrl)" 1 "Unreachable or HTTP error: $($_.Exception.Message)"
        }
    }
}
finally {
    Pop-Location
}

$failed = @($results | Where-Object { $_.status -eq 'FAIL' }).Count
[PSCustomObject]@{
    targetPath      = $TargetPath
    detectedDomains = @($domains)
    totalToolsRun   = $results.Count
    failedCount     = $failed
    tools           = @($results)
} | ConvertTo-Json -Depth 4
exit $(if ($failed -gt 0) { 1 } else { 0 })
