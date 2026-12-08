# Chạy thử Web PWA trên máy này với dữ liệu mẫu bịa (không dữ liệu thật, không cloud, không phát sinh chi phí).
#   .\scripts\qa-web.ps1            tạo (nếu chưa có) dữ liệu mẫu, chạy API local :8787 và Web :8080
#   .\scripts\qa-web.ps1 -Reset     xóa dữ liệu QA cũ, tạo lại từ đầu với mật khẩu mới
#   .\scripts\qa-web.ps1 -Stop      dừng API + Web QA
#   .\scripts\qa-web.ps1 -Rebuild   build lại giao diện Web (sau khi sửa mã Flutter)
param([switch]$Reset, [switch]$Stop, [switch]$Rebuild)
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
$api = Join-Path $repoRoot 'api'
$qa = Join-Path $repoRoot 'artifacts/qa-web'           # đã gitignore
$persist = Join-Path $api '.wrangler/qa-web'           # đã gitignore
$site = Join-Path $qa 'site'
$pidFile = Join-Path $qa 'pids.json'
$apiOrigin = 'http://localhost:8787'
$webOrigin = 'http://localhost:8080'

function Stop-Qa {
  if (Test-Path -LiteralPath $pidFile) {
    foreach ($id in (Get-Content -LiteralPath $pidFile -Raw | ConvertFrom-Json)) {
      & cmd.exe /c "taskkill /PID $id /T /F >nul 2>&1"
    }
    Remove-Item -LiteralPath $pidFile
  }
  # Dừng cả tiến trình đang giữ cổng QA (wrangler/workerd có thể tách khỏi cmd.exe).
  foreach ($port in 8787, 8080) {
    foreach ($c in @(Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue)) {
      & cmd.exe /c "taskkill /PID $($c.OwningProcess) /T /F >nul 2>&1"
    }
  }
  Get-Process workerd -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 2
}
function Wait-Http($url) {
  for ($i = 0; $i -lt 40; $i++) {
    try { Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 10 | Out-Null; return } catch {
      if ($_.Exception.Response) { return }   # có phản hồi (401/404) nghĩa là đã lên
      Start-Sleep -Seconds 1
    }
  }
  throw "Không mở được $url"
}
function Invoke-Npx([string[]]$arguments, [string]$cwd) {
  Push-Location $cwd
  try { & npx.cmd --no-install @arguments; if ($LASTEXITCODE) { throw "Lệnh thất bại: $($arguments -join ' ')" } } finally { Pop-Location }
}

Stop-Qa
if ($Stop) { Write-Output 'Đã dừng API + Web QA.'; return }
New-Item -ItemType Directory -Force -Path $qa | Out-Null
if ($Reset -and (Test-Path -LiteralPath $persist)) { Remove-Item -LiteralPath $persist -Recurse -Force }
if ($Reset -and (Test-Path -LiteralPath (Join-Path $qa 'accounts.json'))) { Remove-Item -LiteralPath (Join-Path $qa 'accounts.json') }

$seededFlag = Join-Path $qa 'seeded.flag'
$fresh = !(Test-Path -LiteralPath (Join-Path $qa 'accounts.json')) -or !(Test-Path -LiteralPath $persist)
if ($fresh) {
  # Cơ sở dữ liệu mới thì phải nạp lại dữ liệu mẫu: bỏ cờ của lần trước.
  if (Test-Path -LiteralPath $seededFlag) { Remove-Item -LiteralPath $seededFlag }
  if (Test-Path -LiteralPath $persist) { Remove-Item -LiteralPath $persist -Recurse -Force }
  Invoke-Npx @('wrangler', 'd1', 'migrations', 'apply', 'DB', '--local', '--persist-to', $persist) $api
  & node (Join-Path $api 'scripts/seed-qa-local.mjs') sql $qa
  if ($LASTEXITCODE) { throw 'Không tạo được tài khoản QA.' }
  Invoke-Npx @('wrangler', 'd1', 'execute', 'DB', '--local', '--persist-to', $persist, '--file', (Join-Path $qa 'base.sql')) $api
}

$started = @()
$apiProc = Start-Process -FilePath 'cmd.exe' -ArgumentList "/c npx.cmd --no-install wrangler dev --local --port 8787 --persist-to `"$persist`" > `"$(Join-Path $qa 'api.log')`" 2>&1" -WorkingDirectory $api -WindowStyle Hidden -PassThru
$started += $apiProc.Id
ConvertTo-Json -InputObject @($started) | Set-Content -LiteralPath $pidFile
Wait-Http "$apiOrigin/auth/me"
if (!(Test-Path -LiteralPath $seededFlag)) {
  $env:QA_API_ORIGIN = $apiOrigin; $env:QA_WEB_ORIGIN = $webOrigin
  & node (Join-Path $api 'scripts/seed-qa-local.mjs') http $qa
  if ($LASTEXITCODE) { Stop-Qa; throw 'Nạp dữ liệu mẫu thất bại. Chạy lại với -Reset.' }
  Set-Content -LiteralPath $seededFlag -Value (Get-Date -Format o)
}

if ($Rebuild -or !(Test-Path -LiteralPath (Join-Path $site 'index.html'))) {
  $flutterCommand = Get-Command flutter -ErrorAction SilentlyContinue
  $flutter = if ($flutterCommand) { $flutterCommand.Source } elseif (Test-Path 'D:\development\flutter\bin\flutter.bat') { 'D:\development\flutter\bin\flutter.bat' } else { throw 'Chưa tìm thấy Flutter.' }
  Push-Location (Join-Path $repoRoot 'app')
  try {
    $ErrorActionPreference = 'Continue'   # flutter ghi ghi chú vào stderr; chỉ mã thoát mới quyết định lỗi
    & $flutter build web --release --output $site
    $ErrorActionPreference = 'Stop'
    if ($LASTEXITCODE) { throw 'Build Web thất bại.' }
  } finally { Pop-Location }
}
$web = Start-Process -FilePath 'node' -ArgumentList @("`"$(Join-Path $api 'scripts/qa-static-proxy.mjs')`"", "`"$site`"", '8080', '8787') -WindowStyle Hidden -PassThru
$started += $web.Id
ConvertTo-Json -InputObject @($started) | Set-Content -LiteralPath $pidFile
Wait-Http $webOrigin
Write-Output "Web QA:  $webOrigin (cùng origin với API qua proxy)"
Write-Output "API QA:  $apiOrigin (chỉ local)"
Write-Output "Tài khoản + mã trình duyệt: $(Join-Path $qa 'TAI-KHOAN-QA.txt')"
Write-Output 'Dừng: .\scripts\qa-web.ps1 -Stop'
