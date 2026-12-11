param(
    [Parameter(Mandatory=$true)][string]$ScriptFile,
    [Parameter(Mandatory=$true)][string]$ImagePathsCsv,
    [Parameter(Mandatory=$true)][string]$OutputMp4,
    [string]$WatermarkPng = 'C:\Users\FELIX\.gemini\config\plugins\apex-auditor\assets\logo.png',
    [string]$Voice = 'zh-CN-YunyangNeural',
    [string]$Rate = '+10%'
)

$ErrorActionPreference = 'Stop'
$ImagePaths = @($ImagePathsCsv.Split('|') | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })
$workDir = Split-Path -Parent $OutputMp4
if (-not (Test-Path $workDir)) { New-Item -ItemType Directory -Path $workDir -Force | Out-Null }

$audioPath = Join-Path $workDir 'narration.mp3'
$srtPath   = Join-Path $workDir 'narration.srt'

# 1. 生成纪录片级高节奏中文旁白 + 精准字幕
& edge-tts --voice $Voice "--rate=$Rate" --file $ScriptFile --write-media $audioPath --write-subtitles $srtPath
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $audioPath)) {
    throw "edge-tts failed to generate narration audio."
}

# 2. 清理 SRT 标点（对标顶级科普：去句末标点用空格分隔，极简清爽）
$srtRaw = Get-Content -Path $srtPath -Raw -Encoding UTF8
$srtClean = $srtRaw -replace '[，。！？、；：]', ' '
[System.IO.File]::WriteAllText($srtPath, $srtClean, (New-Object System.Text.UTF8Encoding($false)))

# 3. 计算精确时长与每镜硬切时长（1920x1080 原生 16:9 纯白画布）
$durStr = (& ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 $audioPath).Trim()
$totalDur = [double]$durStr
$imgCount = $ImagePaths.Count
$perImg = [Math]::Round(($totalDur / $imgCount) + 0.1, 2)

$inArgs = @()
$filterParts = @()
$concatInputs = ''
for ($i = 0; $i -lt $imgCount; $i++) {
    $inArgs += @('-loop', '1', '-t', "$perImg", '-i', $ImagePaths[$i])
    $filterParts += "[$i`:v]scale=1920:1080:force_original_aspect_ratio=increase,crop=1920:1080,setsar=1,fps=30[v$i]"
    $concatInputs += "[v$i]"
}
$audioIdx = $imgCount
$inArgs += @('-i', $audioPath)

$hasWm = ($WatermarkPng -and (Test-Path $WatermarkPng))
$wmIdx = $imgCount + 1
if ($hasWm) { $inArgs += @('-i', $WatermarkPng) }

$escapedSrt = ($srtPath -replace '\\', '/' -replace ':', '\:')
# 单行白字 + 细黑描边，无底色框，居中底部
$subStyle = "FontName=Microsoft YaHei,FontSize=18,PrimaryColour=&H00FFFFFF,OutlineColour=&H00000000,BorderStyle=1,Outline=2,Shadow=0,Alignment=2,MarginV=36"

if ($hasWm) {
    $filterComplex = ($filterParts -join ';') + ";${concatInputs}concat=n=${imgCount}:v=1:a=0[vcat];[$wmIdx`:v]scale=96:96[wm];[vcat][wm]overlay=36:32[vwm];[vwm]subtitles='${escapedSrt}':force_style='${subStyle}'[vout]"
} else {
    $filterComplex = ($filterParts -join ';') + ";${concatInputs}concat=n=${imgCount}:v=1:a=0[vcat];[vcat]subtitles='${escapedSrt}':force_style='${subStyle}'[vout]"
}

$ffArgs = @('-y') + $inArgs + @('-filter_complex', $filterComplex, '-map', '[vout]', '-map', "${audioIdx}:a", '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-b:a', '192k', '-shortest', '-movflags', '+faststart', $OutputMp4)
$ErrorActionPreference = 'Continue'
& ffmpeg @ffArgs 2>$null
$ffExit = $LASTEXITCODE
$ErrorActionPreference = 'Stop'
if ($ffExit -ne 0 -or -not (Test-Path $OutputMp4)) {
    throw "ffmpeg failed to render 16:9 comic video (exit=$ffExit)."
}

$fi = Get-Item $OutputMp4
[PSCustomObject]@{
    outputMp4   = $OutputMp4
    format      = '1920x1080 (16:9 BBC/Kerry Comic Style)'
    durationSec = [Math]::Round($totalDur, 1)
    sizeMB      = [Math]::Round($fi.Length / 1MB, 2)
    panels      = $imgCount
    watermark   = $hasWm
} | ConvertTo-Json -Compress
