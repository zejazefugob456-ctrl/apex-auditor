param(
    [ValidateSet('All', 'Antigravity', 'ClaudeCode', 'Cursor', 'Codex', 'Workspace')]
    [string]$Target = 'All',
    [string]$WorkspacePath = '',
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$bundleRoot = $PSScriptRoot
$pluginSrc = Join-Path $bundleRoot 'apex-auditor'
$skillSrc = Join-Path $pluginSrc 'skills\apex-audit'
$universalPrompt = Join-Path $bundleRoot 'UNIVERSAL_AGENT_PROMPT.md'

if (-not (Test-Path $pluginSrc)) {
    Write-Error "未找到插件源目录：$pluginSrc"
    exit 1
}

function Copy-SafeDir([string]$from, [string]$to, [string]$label) {
    if ($DryRun) {
        Write-Host "[DryRun] 将安装 $label -> $to" -ForegroundColor Cyan
        return
    }
    if (-not (Test-Path $to)) { New-Item -ItemType Directory -Path $to -Force | Out-Null }
    Copy-Item -Path "$from\*" -Destination $to -Recurse -Force
    Write-Host "[OK] 已安装 $label -> $to" -ForegroundColor Green
}

function Copy-SafeFile([string]$from, [string]$to, [string]$label) {
    if ($DryRun) {
        Write-Host "[DryRun] 将复制 $label -> $to" -ForegroundColor Cyan
        return
    }
    $parent = Split-Path -Parent $to
    if (-not (Test-Path $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    Copy-Item -Path $from -Destination $to -Force
    Write-Host "[OK] 已安装 $label -> $to" -ForegroundColor Green
}

# 1. Antigravity (完整插件：含 Stop 自动循环钩子 + 技能 + 规则 + Logo)
if ($Target -in @('All', 'Antigravity')) {
    $agyDest = Join-Path $env:USERPROFILE '.gemini\config\plugins\apex-auditor'
    Copy-SafeDir $pluginSrc $agyDest 'Antigravity 完整插件 (含 Stop 钩子)'
}

# 2. Claude Code (全局 Skill)
if ($Target -in @('All', 'ClaudeCode')) {
    $claudeDest = Join-Path $env:USERPROFILE '.claude\skills\apex-audit'
    Copy-SafeDir $skillSrc $claudeDest 'Claude Code 技能 (apex-audit)'
}

# 3. Cursor (全局规则 / 技能)
if ($Target -in @('All', 'Cursor')) {
    $cursorSkill = Join-Path $env:USERPROFILE '.cursor\skills\apex-audit'
    Copy-SafeDir $skillSrc $cursorSkill 'Cursor 技能 (apex-audit)'
}

# 4. Codex / 通用 .agents 全局目录
if ($Target -in @('All', 'Codex')) {
    $codexSkill = Join-Path $env:USERPROFILE '.codex\skills\apex-audit'
    Copy-SafeDir $skillSrc $codexSkill 'Codex 技能 (apex-audit)'
}

# 5. 指定任意项目工作区 (.agents/skills + .cursor/rules)
if ($Target -eq 'Workspace' -or -not [string]::IsNullOrWhiteSpace($WorkspacePath)) {
    if ([string]::IsNullOrWhiteSpace($WorkspacePath)) {
        Write-Error "使用 -Target Workspace 时必须传入 -WorkspacePath <项目路径>"
        exit 1
    }
    Copy-SafeDir $skillSrc (Join-Path $WorkspacePath '.agents\skills\apex-audit') '项目级 .agents 技能'
    Copy-SafeFile $universalPrompt (Join-Path $WorkspacePath '.cursor\rules\apex-auditor.mdc') '项目级 Cursor 规则'
}

Write-Host ""
Write-Host "完成！Antigravity 插件已自动生效；其他 Agent 可直接调用 apex-audit 技能或加载 UNIVERSAL_AGENT_PROMPT.md。" -ForegroundColor Yellow
