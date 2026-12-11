param(
    [Parameter(Mandatory=$true)][string]$NewUser,
    [string]$OldUser = 'autospaceking-arch'
)

$ErrorActionPreference = 'Stop'
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

$targets = @(
    'E:\ai创作\apex-auditor-oss',
    'C:\Users\FELIX\.gemini\config\sidecars\ai-red-team-daily',
    'C:\Users\FELIX\.gemini\config\sidecars\ai-red-team-auto-publish',
    'C:\Users\FELIX\Desktop\AI红队-ApexAuditor-终极完整版'
)

$updatedCount = 0
foreach ($dir in $targets) {
    if (-not (Test-Path $dir)) { continue }
    $files = Get-ChildItem -Path $dir -Include '*.md','*.json','*.ps1','*.py','*.txt' -Recurse -ErrorAction SilentlyContinue
    foreach ($f in $files) {
        if ($f.Name -eq 'migrate-github-user.ps1') { continue }
        $txt = [System.IO.File]::ReadAllText($f.FullName, $utf8NoBom)
        if ($txt.Contains($OldUser)) {
            $newTxt = $txt.Replace($OldUser, $NewUser)
            [System.IO.File]::WriteAllText($f.FullName, $newTxt, $utf8NoBom)
            $updatedCount++
        }
    }
}

# Re-zip Desktop bundles
$ossZip = 'C:\Users\FELIX\Desktop\apex-auditor-oss-v4.0.0.zip'
if (Test-Path $ossZip) { Remove-Item $ossZip -Force }
Compress-Archive -Path 'E:\ai创作\apex-auditor-oss\*' -DestinationPath $ossZip -CompressionLevel Optimal

$ultZip = 'C:\Users\FELIX\Desktop\AI红队-ApexAuditor-终极完整版.zip'
if (Test-Path $ultZip) { Remove-Item $ultZip -Force }
Compress-Archive -Path 'C:\Users\FELIX\Desktop\AI红队-ApexAuditor-终极完整版\*' -DestinationPath $ultZip -CompressionLevel Optimal

[PSCustomObject]@{
    oldUser      = $OldUser
    newUser      = $NewUser
    filesUpdated = $updatedCount
    zipsRebuilt  = $true
} | ConvertTo-Json -Compress
