# Flutter APK 构建脚本 - 自动重命名输出文件
# 用法: .\build_apk.ps1

Write-Host ">>> 开始构建 APK..." -ForegroundColor Cyan

# 从 pubspec.yaml 读取版本号（需在构建前解析，以便通过 dart-define 注入）
$pubspec = Get-Content "pubspec.yaml" | Select-String "^version:\s*(.+)"
if ($pubspec) {
    $rawVersion = $pubspec.Matches[0].Groups[1].Value -replace '[\r\n\s]', ''
    # 解析 version+buildNumber -> version.buildNumber（保留原始格式如 001）
    if ($rawVersion -match "^([^+]+)\+(.+)$") {
        $versionName = $Matches[1]
        $buildNumber = $Matches[2]
        $fullVersion = "$versionName.$buildNumber"
    } else {
        $fullVersion = $rawVersion
    }
} else {
    Write-Host ">>> 无法读取版本号，使用默认名称" -ForegroundColor Yellow
    $fullVersion = "unknown"
}

# 清理旧构建产物
$apkDir = "build\app\outputs\flutter-apk"
if (Test-Path $apkDir) {
    Get-ChildItem $apkDir -Filter "*.apk" | Remove-Item
    Get-ChildItem $apkDir -Filter "*.sha1" | Remove-Item
}

# 分别构建 32 位（armeabi-v7a，约 38MB）与 64 位（arm64-v8a，约 42MB）单架构包。
# 关键：不能用 --split-per-abi —— 它会按 ABI 给 versionCode 叠加 +1000/+2000 偏移，
# 破坏 build.gradle 里「版本名编码 versionCode」的规则，导致降级误判；
# 分开构建两次时，两个包的 versionCode 都是编码值（如 1.0.3.100 → 10030100），完全一致。
$apkDir = "build\app\outputs\flutter-apk"
$apk = Join-Path $apkDir "app-release.apk"

function Build-Apk([string]$targetPlatform, [string]$targetAbi, [string]$newName) {
    Write-Host ">>> 正在构建 $targetPlatform（仅 $targetAbi）..." -ForegroundColor Cyan
    # ABI 过滤由 android/app/build.gradle 依据 Flutter 传入的 target-platform 自动完成
    flutter build apk --release --target-platform $targetPlatform --dart-define=FULL_VERSION=$fullVersion
    if ($LASTEXITCODE -ne 0) {
        Write-Host ">>> $targetPlatform 构建失败!" -ForegroundColor Red
        exit 1
    }
    if (-not (Test-Path $apk)) {
        Write-Host ">>> 未找到 app-release.apk（$targetPlatform）" -ForegroundColor Red
        exit 1
    }
    Rename-Item -Path $apk -NewName $newName -Force
    $sizeMB = [math]::Round((Get-Item (Join-Path $apkDir $newName)).Length / 1MB, 2)
    Write-Host ">>> $newName ($sizeMB MB)" -ForegroundColor Green
}

# 清理旧版校验文件
Get-ChildItem $apkDir -Filter "*.sha1" -ErrorAction SilentlyContinue | Remove-Item

Build-Apk "android-arm" "armeabi-v7a" "ylx_boss_flutter_${fullVersion}_32.apk"
Build-Apk "android-arm64" "arm64-v8a" "ylx_boss_flutter_${fullVersion}_64.apk"

Write-Host ">>> 构建完成：ylx_boss_flutter_${fullVersion}_32.apk / ylx_boss_flutter_${fullVersion}_64.apk" -ForegroundColor Cyan
