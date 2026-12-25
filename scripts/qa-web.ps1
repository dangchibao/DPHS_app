# Chạy thử Web PWA trên máy này với dữ liệu mẫu bịa (không dữ liệu thật, không cloud, không phát sinh chi phí).
#   .\scripts\qa-web.ps1            tạo (nếu chưa có) dữ liệu mẫu, chạy API local :8787 và Web :8080
#   .\scripts\qa-web.ps1 -Reset     lưu riêng dữ liệu QA cũ rồi tạo bộ mới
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
# Mỗi tệp migration là một bản dữ liệu, bản mới nhất bằng số tệp.
$schema = @(Get-ChildItem -LiteralPath (Join-Path $api 'migrations') -Filter '*.sql').Count

# Không dừng theo tên workerd, cổng hoặc một PID đã được Windows dùng lại.
function Get-QaProcess([string]$role) {
  if (!(Test-Path -LiteralPath $pidFile)) { return }
  foreach ($record in @(Get-Content -LiteralPath $pidFile -Raw | ConvertFrom-Json)) {
    if ($record.role -ne $role) { continue }
    $proc = Get-Process -Id $record.id -ErrorAction SilentlyContinue
    if ($proc -and $proc.ProcessName -eq 'node' -and
        [string]$proc.StartTime.ToUniversalTime().Ticks -eq $record.start) { return $proc }
  }
}
function Save-QaProcesses {
  $items = @(foreach ($role in @('api','web')) {
    $proc = $running[$role]
    if ($proc -and !$proc.HasExited) {
      [ordered]@{role=$role; id=$proc.Id; start=[string]$proc.StartTime.ToUniversalTime().Ticks}
    }
  })
  ConvertTo-Json -InputObject $items | Set-Content -LiteralPath $pidFile
}
function Stop-Qa {
  foreach ($role in @('web','api')) {
    $proc = Get-QaProcess $role
    if ($proc) {
      & taskkill.exe /PID $proc.Id /T /F | Out-Null
      if ($LASTEXITCODE) { throw "Không dừng được tiến trình QA $role." }
    }
  }
  if (Test-Path -LiteralPath $pidFile) { Remove-Item -LiteralPath $pidFile }
}
function Confirm-QaPortFree([int]$port) {
  $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, $port)
  try { $listener.Start() }
  catch { throw "Cổng $port đang được sử dụng. Không can thiệp vào chương trình khác." }
  finally { $listener.Stop() }
}
function Wait-Http($url) {
  $url = $url.Replace('://localhost:', '://127.0.0.1:')
  for ($i = 0; $i -lt 40; $i++) {
    try {
      $response = Invoke-RestMethod -Uri $url -TimeoutSec 5
      if ($response.ok -eq $true -and $response.schemaVersion -eq $schema) { return }
      throw 'Phản hồi kiểm tra máy chủ không đúng.'
    } catch {
      Start-Sleep -Seconds 1
    }
  }
  throw "Không mở được $url"
}
function Invoke-Npx([string[]]$arguments, [string]$cwd) {
  Push-Location $cwd
  try { & npx.cmd --no-install @arguments; if ($LASTEXITCODE) { throw "Lệnh thất bại: $($arguments -join ' ')" } } finally { Pop-Location }
}
# Bộ dữ liệu QA từ bản trước: lưu lại một bản rồi mới chạy các migration còn
# thiếu. API đang mở vẫn chạy, không cần dừng.
function Update-QaDatabase {
  $tool = Join-Path $api 'scripts/qa-local-db.mjs'
  $current = & node $tool version $persist
  if ($LASTEXITCODE) { throw 'Không đọc được bản dữ liệu QA.' }
  if ([int]$current -eq $schema) { return }
  if ([int]$current -gt $schema) { throw "Dữ liệu QA thuộc bản mới hơn ($current). Cập nhật mã nguồn trước." }
  $backup = Join-Path $repoRoot ('artifacts/qa-web-backup/{0}-schema{1}' -f (Get-Date -Format 'yyyyMMdd-HHmmss'), $current)
  $saved = & node $tool backup $persist $backup
  if ($LASTEXITCODE) { throw 'Chưa lưu được dữ liệu QA cũ nên chưa nâng cấp.' }
  Write-Output "Đã lưu dữ liệu QA cũ: $saved"
  $ci = $env:CI
  try {
    $env:CI = 'true'   # Wrangler không dừng lại hỏi
    Invoke-Npx @('wrangler', 'd1', 'migrations', 'apply', 'DB', '--local', '--persist-to', $persist) $api
  } finally { $env:CI = $ci }
}

$env:WRANGLER_SEND_METRICS = 'false'
$env:QA_API_ORIGIN = $apiOrigin
$env:QA_WEB_ORIGIN = $webOrigin
if ($Stop -or $Reset) { Stop-Qa }
if ($Stop) { Write-Output 'Đã dừng API + Web QA.'; return }
$running = @{}
foreach ($role in @('api','web')) { $running[$role] = Get-QaProcess $role }
if (!$running['api']) { Confirm-QaPortFree 8787 }
if (!$running['web']) { Confirm-QaPortFree 8080 }
if ($Reset) {
  $suffix = '.old-' + [Guid]::NewGuid().ToString('N')
  foreach ($dir in @($qa,$persist)) {
    if (!(Test-Path -LiteralPath $dir)) { continue }
    $item = Get-Item -LiteralPath $dir
    if ($item.FullName -ne $dir -or $item.LinkType -or
        !$item.FullName.StartsWith($repoRoot + [IO.Path]::DirectorySeparatorChar)) {
      throw "Thư mục QA không hợp lệ: $dir"
    }
    Rename-Item -LiteralPath $item.FullName -NewName ($item.Name + $suffix)
  }
}
New-Item -ItemType Directory -Force -Path $qa | Out-Null
$seededFlag = Join-Path $qa 'seeded.flag'
$accountFile = Join-Path $qa 'accounts.json'
$qaEnv = Join-Path $qa '.env'
if (!(Test-Path -LiteralPath $qaEnv)) {
  # Chỉ dùng cho mô phỏng trên máy này. Không truyền khóa trong tham số tiến trình.
  $key = & node -e "process.stdout.write(require('node:crypto').randomBytes(32).toString('hex'))"
  if ($LASTEXITCODE -or $key -notmatch '^[0-9a-f]{64}$') { throw 'Không tạo được khóa QA.' }
  [IO.File]::WriteAllText($qaEnv, "SESSION_SECRET=$key`n")
}
if ((Test-Path -LiteralPath $accountFile) -ne (Test-Path -LiteralPath $persist)) {
  throw 'Thiếu một phần dữ liệu QA. Đã giữ nguyên các tệp để kiểm tra. Có thể dùng -Reset để lưu riêng bộ cũ rồi tạo bộ mới.'
}
if (!(Test-Path -LiteralPath $accountFile)) {
  Invoke-Npx @('wrangler', 'd1', 'migrations', 'apply', 'DB', '--local', '--persist-to', $persist) $api
  & node (Join-Path $api 'scripts/seed-qa-local.mjs') sql $qa
  if ($LASTEXITCODE) { throw 'Không tạo được tài khoản QA.' }
  Invoke-Npx @('wrangler', 'd1', 'execute', 'DB', '--local', '--persist-to', $persist, '--file', (Join-Path $qa 'base.sql')) $api
} else { Update-QaDatabase }

if (!$running['api']) {
  $wrangler = Join-Path $api 'node_modules/wrangler/bin/wrangler.js'
  $arguments = @(('"'+$wrangler+'"'), 'dev', '--local', '--ip', '127.0.0.1', '--port', '8787',
    '--persist-to', ('"'+$persist+'"'), '--env-file', ('"'+$qaEnv+'"'))
  $running['api'] = Start-Process -FilePath node -ArgumentList $arguments -WorkingDirectory $api -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $qa 'api.log') -RedirectStandardError (Join-Path $qa 'api.err')
  Save-QaProcesses
}
Wait-Http "$apiOrigin/health"
if (!(Test-Path -LiteralPath $seededFlag)) {
  & node (Join-Path $api 'scripts/seed-qa-local.mjs') http $qa
  if ($LASTEXITCODE) { throw 'Nạp dữ liệu mẫu thất bại. Chạy lại với -Reset để lưu bộ cũ rồi tạo lại.' }
  Set-Content -LiteralPath $seededFlag -Value (Get-Date -Format o)
}

$installed = Join-Path $site 'version.json'
$sourceVersion = (Get-Content -LiteralPath (Join-Path $repoRoot 'app/pubspec.yaml') | Where-Object { $_ -match '^version: ' }) -replace '^version: ', ''
if (Test-Path -LiteralPath $installed) {
  $previous = Get-Content -LiteralPath $installed -Raw | ConvertFrom-Json
  $Rebuild = $Rebuild -or "$($previous.version)+$($previous.build_number)" -ne $sourceVersion
}
if ($Rebuild -or !(Test-Path -LiteralPath $installed) -or !(Test-Path -LiteralPath (Join-Path $site 'index.html'))) {
  $flutterCommand = Get-Command flutter -ErrorAction SilentlyContinue
  $flutter = if ($flutterCommand) { $flutterCommand.Source } elseif (Test-Path 'D:\development\flutter\bin\flutter.bat') { 'D:\development\flutter\bin\flutter.bat' } else { throw 'Chưa tìm thấy Flutter.' }
  Push-Location (Join-Path $repoRoot 'app')
  try {
    $ErrorActionPreference = 'Continue'   # flutter ghi ghi chú vào stderr; chỉ mã thoát mới quyết định lỗi
    & $flutter build web --release --no-web-resources-cdn --output $site
    $ErrorActionPreference = 'Stop'
    if ($LASTEXITCODE) { throw 'Build Web thất bại.' }
  } finally { Pop-Location }
}
if (!$running['web']) {
  $proxy = Join-Path $api 'scripts/qa-static-proxy.mjs'
  $arguments = @(('"'+$proxy+'"'), ('"'+$site+'"'), '8080', '8787')
  $running['web'] = Start-Process -FilePath node -ArgumentList $arguments -WorkingDirectory $api -WindowStyle Hidden -PassThru
  Save-QaProcesses
}
Wait-Http "$webOrigin/health"
$version = Invoke-RestMethod -Uri "http://127.0.0.1:8080/version.json" -TimeoutSec 5
if ($version.app_name -ne 'ngoc_thanh_pos' -or "$($version.version)+$($version.build_number)" -ne $sourceVersion) { throw 'Không nhận diện được phiên bản Web.' }
Write-Output "Đồng phục Ngọc Thanh · $($version.version)+$($version.build_number)"
Write-Output "Web QA:  $webOrigin (cùng origin với API qua proxy)"
Write-Output "API QA:  $apiOrigin (chỉ local)"
Write-Output "Tài khoản thử: $(Join-Path $qa 'TAI-KHOAN-QA.txt')"
Write-Output 'Dừng: .\scripts\qa-web.ps1 -Stop'
