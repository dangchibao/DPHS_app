param([ValidateSet('windows','chrome','web-server','android')][string]$Target = 'windows', [string]$DeviceId)
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
$envPath = Join-Path $repoRoot '.env'
if (Test-Path -LiteralPath $envPath) {
  foreach ($line in Get-Content -LiteralPath $envPath) {
    if ($line -match '^([A-Z_]+)=(.*)$') { [Environment]::SetEnvironmentVariable($Matches[1], $Matches[2], 'Process') }
  }
}
$flutterCommand = Get-Command flutter -ErrorAction SilentlyContinue
$flutterPath = if ($flutterCommand) { $flutterCommand.Source } elseif (Test-Path 'D:\development\flutter\bin\flutter.bat') { 'D:\development\flutter\bin\flutter.bat' } else { throw 'Chưa tìm thấy Flutter. Thêm Flutter SDK vào PATH.' }
Push-Location (Join-Path $repoRoot 'api')
try {
  if (!(Test-Path 'node_modules')) { & npm.cmd ci; if ($LASTEXITCODE) { throw 'npm ci thất bại' } }
  & npm.cmd run migrate:local
  if ($LASTEXITCODE) { throw 'Migration API thất bại' }
  if ($env:BOOTSTRAP_PASSWORD) {
    $varsPath = Join-Path $repoRoot 'api/.dev.vars'
    $varsText = if (Test-Path -LiteralPath $varsPath) { [IO.File]::ReadAllText($varsPath) } else { '' }
    $passwordQuote = @("'", '`', '"') | Where-Object {
      !$env:BOOTSTRAP_PASSWORD.Contains($_) -and
        ($_ -ne '"' -or $env:BOOTSTRAP_PASSWORD -notmatch '\\[nr]')
    } | Select-Object -First 1
    if (!$passwordQuote) { throw 'Mật khẩu bootstrap không thể biểu diễn an toàn trong dotenv. Đặt trực tiếp trong api/.dev.vars và bỏ BOOTSTRAP_PASSWORD khỏi môi trường chạy.' }
    # Consume other multiline values too, so their contents cannot become assignments.
    $assignmentPattern = @'
(?m)^[\t ]*(?:export[\t ]+)?(?<key>[\w.-]+)[\t ]*(?:=[\t ]*|:[\t ]+)(?:'(?:\\'|[^'])*'|"(?:\\"|[^"])*"|`(?:\\`|[^`])*`|[^#\r\n]*)[\t ]*(?:#[^\r\n]*)?(?:\r?\n|$)
'@
    $varsText = [regex]::Replace($varsText, $assignmentPattern, [Text.RegularExpressions.MatchEvaluator]{
      param($match)
      if ($match.Groups['key'].Value -ceq 'BOOTSTRAP_PASSWORD') { return '' }
      return $match.Value
    })
    if ($varsText -and !$varsText.EndsWith("`n")) { $varsText += "`n" }
    $varsText += "BOOTSTRAP_PASSWORD=$passwordQuote$($env:BOOTSTRAP_PASSWORD)$passwordQuote`n"
    $varsTemp = Join-Path (Split-Path $varsPath) ('.dev.vars-' + [Guid]::NewGuid().ToString('N') + '.tmp')
    try {
      [IO.File]::WriteAllText($varsTemp, $varsText)
      if (Test-Path -LiteralPath $varsPath) { [IO.File]::Replace($varsTemp, $varsPath, [NullString]::Value) }
      else { [IO.File]::Move($varsTemp, $varsPath) }
    } finally {
      if (Test-Path -LiteralPath $varsTemp) { Remove-Item -LiteralPath $varsTemp }
    }
  }
  $apiProcess = Start-Process -FilePath 'cmd.exe' -ArgumentList '/c npm.cmd run dev' -WorkingDirectory (Join-Path $repoRoot 'api') -WindowStyle Hidden -PassThru
} finally { Pop-Location }
$appLocationPushed = $false
try {
  Push-Location (Join-Path $repoRoot 'app')
  $appLocationPushed = $true
  & $flutterPath pub get
  if ($LASTEXITCODE) { throw 'flutter pub get thất bại' }
  $deviceTarget = if ($DeviceId) { $DeviceId } else { $Target }
  if ($Target -eq 'android' -and !$DeviceId) {
    $availableDevices = & $flutterPath devices --machine | ConvertFrom-Json
    if ($LASTEXITCODE) { throw 'Không đọc được thiết bị Flutter.' }
    $androidDevices = @($availableDevices | Where-Object { $_.targetPlatform -like 'android*' })
    if ($androidDevices.Count -ne 1) { throw 'Cần kết nối đúng một máy Android hoặc truyền -DeviceId theo flutter devices.' }
    $deviceTarget = $androidDevices[0].id
  }
  $runArguments = @('run','-d',$deviceTarget)
  if ($Target -in @('chrome','web-server')) {
    $webApiUrl = if ($env:API_BASE_URL) { $env:API_BASE_URL } else { 'http://localhost:8787' }
    $runArguments += @('--web-port','8080','--web-hostname','localhost','--dart-define',"API_URL=$webApiUrl")
  }
  & $flutterPath @runArguments
  if ($LASTEXITCODE) { throw 'Không chạy được Flutter.' }
} finally {
  if ($appLocationPushed) { Pop-Location }
  if ($apiProcess -and !$apiProcess.HasExited) { & taskkill /PID $apiProcess.Id /T /F 2>$null | Out-Null }
}
