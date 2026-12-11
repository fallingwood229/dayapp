# 用法：
#   $env:GH_TOKEN = "ghp_xxx"
#   .\scripts\publish.ps1 -Repo "你的用户名/dayapp"
#
# 做的事：把 D:\dayapp 下所有文件通过 GitHub API 传上去（不需要装 git），
# 触发 Actions 构建，等结果，成功就把未签名 ipa 下到 D:\dayapp\dist\。

param(
    [Parameter(Mandatory = $true)][string]$Repo,          # owner/name
    [string]$Token = $env:GH_TOKEN,
    [string]$Branch = "main",
    [string]$Root = "D:\dayapp",
    [string]$CommitMessage = "update from publish.ps1",
    [switch]$SkipBuild
)

$ErrorActionPreference = "Stop"
if (-not $Token) { throw "缺少 token：先设置 `$env:GH_TOKEN 或用 -Token 传" }

$ApiBase = "https://api.github.com"

function Invoke-GH {
    param([string]$Method, [string]$Path, [string]$BodyFile)
    $a = @(
        '-sS', '--ssl-no-revoke', '--max-time', '60', '-X', $Method,
        "$ApiBase$Path",
        '-H', "Authorization: Bearer $Token",
        '-H', 'Accept: application/vnd.github+json',
        '-H', 'X-GitHub-Api-Version: 2022-11-28',
        '-H', 'User-Agent: chatbox-agent'
    )
    if ($BodyFile) { $a += @('--data-binary', "@$BodyFile") }
    (& curl.exe @a 2>$null | Out-String)
}

function Write-Json($obj, $path) {
    $json = $obj | ConvertTo-Json -Depth 6 -Compress
    [IO.File]::WriteAllText($path, $json, (New-Object Text.UTF8Encoding($false)))
}

function Api-Status {
    $a = @('-sS', '--ssl-no-revoke', '-o', 'NUL', '-w', '%{http_code}', '--max-time', '30',
        "$ApiBase/repos/$Repo", '-H', "Authorization: Bearer $Token", '-H', 'User-Agent: chatbox-agent')
    (& curl.exe @a 2>$null | Out-String).Trim()
}

# ---------- 1. 仓库 ----------
$st = Api-Status
Write-Host "仓库 $Repo 状态码: $st"
if ($st -eq '404') {
    Write-Host "仓库不存在，创建公开仓库（公开仓库的 macOS 构建分钟数免费不限）..."
    $tmp = Join-Path $env:TEMP "gh_create.json"
    Write-Json @{ name = ($Repo -split '/')[1]; private = $false; auto_init = $true; description = "日程 + 拍照记饮食" } $tmp
    Invoke-GH POST "/user/repos" $tmp | Out-Null
    Start-Sleep -Seconds 4
}
elseif ($st -ne '200') {
    throw "仓库访问失败，状态码 $st（token 权限不够？需要 repo + workflow 权限）"
}

# ---------- 2. 上传文件 ----------
$skip = '\\(\.git|dist|build|out|\.swiftpm|xcuserdata)\\'
$files = Get-ChildItem -Path $Root -Recurse -File |
    Where-Object { $_.FullName -notmatch $skip -and $_.Name -notmatch '^\.DS_Store$' }

Write-Host "准备上传 $($files.Count) 个文件"
$tmpBody = Join-Path $env:TEMP "gh_put.json"
foreach ($f in $files) {
    $rel = $f.FullName.Substring($Root.Length).TrimStart('\') -replace '\\', '/'
    $sha = $null
    $cur = Invoke-GH GET "/repos/$Repo/contents/$rel`?ref=$Branch"
    if ($cur -match '"sha"\s*:\s*"([0-9a-f]{40})"') { $sha = $Matches[1] }

    $b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($f.FullName))
    $payload = @{ message = "$CommitMessage ($rel)"; content = $b64; branch = $Branch }
    if ($sha) { $payload.sha = $sha }
    Write-Json $payload $tmpBody

    $resp = Invoke-GH PUT "/repos/$Repo/contents/$rel" $tmpBody
    if ($resp -match '"commit"') { Write-Host ("  ok  {0}" -f $rel) }
    else { Write-Host ("  ?!  {0} -> {1}" -f $rel, ($resp -replace '\s+', ' ').Substring(0, [Math]::Min(160, $resp.Length))) }
    Start-Sleep -Milliseconds 900
}

if ($SkipBuild) { Write-Host "已跳过构建"; return }

# ---------- 3. 等构建 ----------
Write-Host "等 Actions 跑起来..."
Start-Sleep -Seconds 10
$run = $null
$deadline = (Get-Date).AddMinutes(28)
while ((Get-Date) -lt $deadline) {
    $runsJson = Invoke-GH GET "/repos/$Repo/actions/runs?per_page=5"
    try { $runs = ($runsJson | ConvertFrom-Json).workflow_runs } catch { $runs = @() }
    $run = $runs | Where-Object { $_.head_branch -eq $Branch } | Select-Object -First 1
    if ($run) {
        Write-Host ("  运行 #{0} 状态={1} 结论={2}" -f $run.run_number, $run.status, $run.conclusion)
        if ($run.status -eq 'completed') { break }
    }
    else { Write-Host "  还没出现运行记录..." }
    Start-Sleep -Seconds 20
}

if (-not $run) { throw "28 分钟内没等到构建，去网页看" }
if ($run.conclusion -ne 'success') {
    Write-Host "构建失败，下载日志..."
    $zip = Join-Path $env:TEMP "gh_logs.zip"
    & curl.exe -sSL --ssl-no-revoke -o $zip -H "Authorization: Bearer $Token" -H "User-Agent: chatbox-agent" "$ApiBase/repos/$Repo/actions/runs/$($run.id)/logs" | Out-Null
    $logDir = Join-Path $Root "dist\logs"
    if (Test-Path $zip) { Expand-Archive -Path $zip -DestinationPath $logDir -Force }
    Write-Host "日志解到 $logDir"
    throw "构建失败：$($run.html_url)"
}

# ---------- 4. 下载产物 ----------
$artJson = Invoke-GH GET "/repos/$Repo/actions/runs/$($run.id)/artifacts"
try { $arts = ($artJson | ConvertFrom-Json).artifacts } catch { $arts = @() }
$dist = Join-Path $Root "dist"
New-Item -ItemType Directory -Force -Path $dist | Out-Null
foreach ($a in $arts) {
    $zipPath = Join-Path $dist "$($a.name).zip"
    & curl.exe -sSL --ssl-no-revoke -o $zipPath -H "Authorization: Bearer $Token" -H "User-Agent: chatbox-agent" "$ApiBase/repos/$Repo/actions/artifacts/$($a.id)/zip" | Out-Null
    Expand-Archive -Path $zipPath -DestinationPath $dist -Force
    Write-Host "已下载并解压：$dist"
}
Get-ChildItem $dist -Filter *.ipa | ForEach-Object { Write-Host ("IPA: " + $_.FullName + "  " + [math]::Round($_.Length/1MB,2) + " MB") }
