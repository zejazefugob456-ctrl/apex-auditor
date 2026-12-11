$ErrorActionPreference = 'Stop'
[Console]::InputEncoding = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$debugEnabled = ($env:APEX_AUDITOR_DEBUG -eq '1')
$debugLogPath = $null

function Write-ApexDebug([string]$msg) {
    if ($debugEnabled -and $debugLogPath) {
        try {
            $line = "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] $msg`r`n"
            [System.IO.File]::AppendAllText($debugLogPath, $line, $utf8NoBom)
        }
        catch { }
    }
}

try {
    $rawInput = [Console]::In.ReadToEnd()
    if ([string]::IsNullOrWhiteSpace($rawInput)) {
        Write-Output '{}'
        exit 0
    }

    $payload = $rawInput | ConvertFrom-Json

    $convId = if ($payload.conversationId) { [string]$payload.conversationId } else { 'default' }
    $safeConvId = ($convId -replace '[^a-zA-Z0-9_-]', '_')
    $stateDir = if ($payload.artifactDirectoryPath) { Join-Path $payload.artifactDirectoryPath 'scratch' } else { $env:TEMP }
    if (-not (Test-Path $stateDir)) { New-Item -ItemType Directory -Path $stateDir -Force | Out-Null }
    $debugLogPath = Join-Path $stateDir "apex_auditor_debug_$safeConvId.log"

    # 1. 基础状态与手动跳过检查
    $isNormalStop = ($payload.terminationReason -eq 'NO_TOOL_CALL')
    $isIdle = ($null -eq $payload.fullyIdle) -or ($payload.fullyIdle -eq $true)
    $lastInput = if ($payload.lastUserInput) { [string]$payload.lastUserInput } else { '' }
    $skipRequested = ($lastInput -match '(?i)(\[skip-audit\]|/skip-audit|跳过审核)')

    if (-not $isNormalStop -or -not $isIdle -or $skipRequested) {
        Write-Output '{}'
        exit 0
    }

    # 2. 精确解析 JSONL transcript：定位最后一条真实用户消息，仅检查其后的写工具调用与最后一条助手回复
    $hasSubstantiveWriteTool = $false
    $verdictPerfect = $false
    $turnAnchor = '0'
    $transcriptPath = if ($payload.transcriptPath) { [string]$payload.transcriptPath } else { '' }

    if ($transcriptPath -and (Test-Path $transcriptPath)) {
        try {
            $allLines = @(Get-Content -Path $transcriptPath -Encoding UTF8)
            $lastUserIdx = -1

            for ($i = $allLines.Count - 1; $i -ge 0; $i--) {
                $line = $allLines[$i]
                if ([string]::IsNullOrWhiteSpace($line)) { continue }
                try {
                    $obj = $line | ConvertFrom-Json
                    $isUser = $false
                    if ($obj.PSObject.Properties['source'] -and $obj.source -eq 'USER') {
                        $isUser = $true
                    }
                    elseif ($obj.PSObject.Properties['role'] -and $obj.role -eq 'user') {
                        $txt = if ($obj.PSObject.Properties['text']) { [string]$obj.text } elseif ($obj.PSObject.Properties['content']) { [string]$obj.content } else { '' }
                        if ($txt -notmatch '<SYSTEM_MESSAGE>' -and $txt -notmatch 'Stop hook blocked termination') {
                            $isUser = $true
                        }
                    }
                    elseif ($obj.PSObject.Properties['type'] -and $obj.type -match '(?i)^user_input$|^user_message$') {
                        $isUser = $true
                    }
                    if ($isUser) {
                        $lastUserIdx = $i
                        break
                    }
                }
                catch { }
            }

            $turnAnchor = [string]($lastUserIdx + 1)
            $startIdx = if ($lastUserIdx -ge 0) { $lastUserIdx + 1 } else { [Math]::Max(0, $allLines.Count - 80) }
            $lastAssistantText = ''

            for ($i = $startIdx; $i -lt $allLines.Count; $i++) {
                $line = $allLines[$i]
                if ([string]::IsNullOrWhiteSpace($line)) { continue }

                # 仅将明确的写入/编辑/编排工具视为实质性产出（排除只读 run_command）
                if ($line -match '(?i)"(write_file|edit_file|write_to_file|replace_file_content|multi_replace_file_content|create_file|apply_patch|invoke_subagent|run_workflow)"') {
                    $hasSubstantiveWriteTool = $true
                }

                try {
                    $obj = $line | ConvertFrom-Json
                    if ($obj.PSObject.Properties['source'] -and $obj.source -eq 'MODEL' -and $obj.PSObject.Properties['type'] -and $obj.type -eq 'PLANNER_RESPONSE') {
                        if ($obj.PSObject.Properties['content'] -and $obj.content) {
                            $lastAssistantText = [string]$obj.content
                        }
                    }
                    elseif ($obj.PSObject.Properties['role'] -and $obj.role -eq 'assistant') {
                        if ($obj.PSObject.Properties['text'] -and $obj.text) {
                            $lastAssistantText = [string]$obj.text
                        }
                        elseif ($obj.PSObject.Properties['content'] -and $obj.content) {
                            $lastAssistantText = [string]$obj.content
                        }
                    }
                    elseif ($obj.PSObject.Properties['response'] -and $obj.response) {
                        $lastAssistantText = [string]$obj.response
                    }
                }
                catch { }
            }

            # 仅当最后一条助手回复末尾显式包含 [APEX_VERDICT: PERFECT] 时才判定为完美达标
            if ($lastAssistantText -and ($lastAssistantText.Trim() -match '\[APEX_VERDICT:\s*PERFECT\]\s*$')) {
                $verdictPerfect = $true
            }
        }
        catch {
            Write-ApexDebug "Transcript parse error: $($_.Exception.Message)"
        }
    }

    if ($verdictPerfect) {
        Write-Output '{}'
        exit 0
    }

    # 3. 零噪音智能过滤：无写工具调用时，排除纯疑问句（含“...吗/呢”）并严格匹配创作意图
    $isPureQuestion = ($lastInput -match '^(什么是|为什么|怎么理解|有什么区别|是什么意思|请问|是不是|能不能解释)') -or ($lastInput -match '(吗|呢)[？?]?$')
    $isCreationIntent = ($lastInput -match '(帮我写|写一个|生成|创建|设计一个|开发|实现|重构|修复|优化|升级|撰写|制作|搭建|修改|加上|总结一份|写一份|\b(build|create|write|implement|fix|refactor|design|draft|generate|upgrade)\b)')
    if (-not $hasSubstantiveWriteTool -and ($isPureQuestion -or -not $isCreationIntent)) {
        Write-Output '{}'
        exit 0
    }

    # 4. 会话隔离的多轮迭代计数（UTF-8 无 BOM + 轮次锚点，防止跨会话/同文案碰撞）
    $maxRounds = 8
    $turnKey = "$safeConvId::$turnAnchor::$($lastInput.Length)"
    $stateFile = Join-Path $stateDir ".apex_auditor_loop_$safeConvId.json"

    $round = 1
    if (Test-Path $stateFile) {
        try {
            $state = [System.IO.File]::ReadAllText($stateFile, $utf8NoBom) | ConvertFrom-Json
            if ($state.turnKey -eq $turnKey) {
                $round = [int]$state.round + 1
            }
        }
        catch {
            Write-ApexDebug "State read error: $($_.Exception.Message)"
        }
    }

    if ($round -gt $maxRounds) {
        Write-Output '{}'
        exit 0
    }

    $newStateJson = (@{ turnKey = $turnKey; round = $round } | ConvertTo-Json -Compress)
    [System.IO.File]::WriteAllText($stateFile, $newStateJson, $utf8NoBom)

    # 5. 客观证据采集（兼容中文文件名，禁用八进制转义）
    $evidenceLines = New-Object System.Collections.Generic.List[string]
    $cwd = if ($payload.cwd) { [string]$payload.cwd } elseif ($payload.workspacePaths -and $payload.workspacePaths.Count -gt 0) { [string]$payload.workspacePaths[0] } else { '' }
    $changedFileCount = 0
    if ($cwd -and (Test-Path $cwd)) {
        $stacks = @()
        if (Test-Path (Join-Path $cwd 'package.json')) { $stacks += 'Node.js/TypeScript' }
        if ((Test-Path (Join-Path $cwd 'pyproject.toml')) -or (Test-Path (Join-Path $cwd 'requirements.txt'))) { $stacks += 'Python' }
        if (Test-Path (Join-Path $cwd 'go.mod')) { $stacks += 'Go' }
        if (Test-Path (Join-Path $cwd 'Cargo.toml')) { $stacks += 'Rust' }
        if ($stacks.Count -gt 0) { $evidenceLines.Add("- 探测到的工作区技术栈：$($stacks -join ', ')") }
        if (Test-Path (Join-Path $cwd '.git')) {
            try {
                $gitStatus = @(& git -C $cwd -c core.quotepath=false status --short --untracked-files=normal 2>$null | Select-Object -First 20)
                $changedFileCount = $gitStatus.Count
                if ($changedFileCount -gt 0) { $evidenceLines.Add("- Git 变更清单（共 $changedFileCount 项）：$($gitStatus -join '; ')") }
            }
            catch {
                Write-ApexDebug "Git status error: $($_.Exception.Message)"
            }
        }
    }

    $isUltraComplex = ($changedFileCount -ge 5) -or ($lastInput -match '(超复杂|全栈|系统架构|完整项目|多模块|端到端系统|重构整个|architecture|full-stack|system design)')
    $tierNotice = if ($isUltraComplex) {
        "`n- **复杂度定级：Tier 3（超复杂/系统级任务）** → 必须并行拉起 3 名独立只读红队专家（架构与正确性 / 安全性能与可靠性 / 顶级工艺与体验）联合会审，并分阶段修复与全量集成回归验收！"
    } else { '' }

    $projectRulesBlock = ''
    if ($cwd -and (Test-Path $cwd)) {
        $projectAuditFile = Join-Path $cwd '.apex-audit.md'
        if (Test-Path $projectAuditFile) {
            try {
                $projContent = [System.IO.File]::ReadAllText($projectAuditFile, $utf8NoBom).Trim()
                if ($projContent.Length -gt 3000) {
                    $projContent = $projContent.Substring(0, 3000) + "`n...(已截断，完整内容请直接读取 .apex-audit.md)"
                }
                if ($projContent) {
                    $projectRulesBlock = "`n`n项目私有审核规范（来自工作区 ``.apex-audit.md``，必须与全局红线一并遵守）：`n$projContent"
                }
            }
            catch {
                Write-ApexDebug "Project .apex-audit.md read error: $($_.Exception.Message)"
            }
        }
    }

    $pluginRoot = Split-Path -Parent $PSScriptRoot
    $checklistPath = Join-Path $pluginRoot 'skills\apex-audit\references\domain-checklists.md'
    $acceptanceScript = Join-Path $pluginRoot 'scripts\run-acceptance-tools.ps1'
    $evidenceBlock = if ($evidenceLines.Count -gt 0) { "`n客观环境证据：`n" + ($evidenceLines -join "`n") } else { '' }

    $reason = @"
[Apex Auditor v3.1 自动顶级迭代审核 — 第 $round/$maxRounds 轮]
当前尚未达到完美交付标准。请立即执行 ``apex-audit`` 闭环协议：$evidenceBlock$tierNotice$projectRulesBlock

1. **自动调用行业顶级验收工具**：优先运行 ``powershell -NoProfile -ExecutionPolicy Bypass -File "$acceptanceScript" -TargetPath "<工作区路径>"``（并按需补充该领域专属权威工具），获取 100% 客观的机器报错与缺陷报告。
2. **红队深度审核**：结合机器验收结果与领域红线清单（``$checklistPath``），建立 5-7 项超越行业标准的硬指标，严苛排查所有 P0/P1/P2 缺陷（复杂/多文件任务优先调用只读 ``research`` 子 Agent 独立挑刺）。
3. **直接精修并复验**：直接修改文件/代码/内容，重新运行验收工具确认零报错、全项 >= 95/100。
4. **台账记录与达标判定**：
   - 若仍有任一指标 < 95/100、存在 P0/P1 缺陷或验收工具未通过：继续改进并在末尾标注 ``[APEX_VERDICT: ITERATE]``，系统将自动进入下一轮精修。
   - **仅当全项指标 >= 95/100、零 P0/P1 缺陷且客观验收全部通过**（或确认无实质性交付物）时：若本轮修改了工作区文件，将本次审核摘要追加一行到工作区 ``.apex-audit-log.md`` 台账；随后输出《Apex 顶级审核报告》并在回复最末尾单独一行输出达标令牌（格式：``[APEX_VERDICT: PERFECT]``）以结束循环。
"@

    @{ decision = 'continue'; reason = $reason } | ConvertTo-Json -Compress | Write-Output
    exit 0
}
catch {
    Write-ApexDebug "Top-level error: $($_.Exception.Message)"
    Write-Output '{}'
    exit 0
}
