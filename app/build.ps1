$ErrorActionPreference = "Stop"

$Root = $PSScriptRoot

$SDK = $env:ANDROID_SDK_ROOT
if (!$SDK) { $SDK = $env:ANDROID_HOME }
if (!$SDK -and $env:LOCALAPPDATA) {
    $candidate = Join-Path $env:LOCALAPPDATA "Android\Sdk"
    if (Test-Path $candidate) { $SDK = $candidate }
}
if (!$SDK) { throw "Set ANDROID_SDK_ROOT or ANDROID_HOME to your Android SDK directory" }

$JBR = $env:JAVA_HOME
if (!$JBR) {
    $candidate = "C:\Program Files\Android\Android Studio\jbr"
    if (Test-Path $candidate) { $JBR = $candidate }
}
if (!$JBR) { throw "Set JAVA_HOME to a JDK 17+ (Android Studio JBR is fine)" }

$BuildToolsVersion = if ($env:ANDROID_BUILD_TOOLS) { $env:ANDROID_BUILD_TOOLS } else { "37.0.0" }
$PlatformVersion = if ($env:ANDROID_PLATFORM) { $env:ANDROID_PLATFORM } else { "android-36" }
$BT = Join-Path $SDK "build-tools\$BuildToolsVersion"
$Platform = Join-Path $SDK "platforms\$PlatformVersion\android.jar"
if ((!(Test-Path $BT)) -or (!(Test-Path $Platform))) {
    if ($env:LOCALAPPDATA) {
        $fallbackSdk = Join-Path $env:LOCALAPPDATA "Android\Sdk"
        $fallbackBT = Join-Path $fallbackSdk "build-tools\$BuildToolsVersion"
        $fallbackPlatform = Join-Path $fallbackSdk "platforms\$PlatformVersion\android.jar"
        if ((Test-Path $fallbackBT) -and (Test-Path $fallbackPlatform)) {
            $SDK = $fallbackSdk
            $BT = $fallbackBT
            $Platform = $fallbackPlatform
        }
    }
}
if (!(Test-Path $BT)) { throw "build-tools $BuildToolsVersion not found under $SDK (set ANDROID_BUILD_TOOLS)" }
if (!(Test-Path $Platform)) { throw "platform $PlatformVersion not found under $SDK (set ANDROID_PLATFORM)" }
$Build = Join-Path $Root "build"

$env:JAVA_HOME = $JBR
$env:PATH = "$JBR\bin;$env:PATH"

foreach ($p in @(
    (Join-Path $Root "assets\kernelpatch.ko"),
    (Join-Path $Root "assets\apd"),
    (Join-Path $Root "assets\busybox"),
    (Join-Path $Root "assets\APatch.apk"),
    (Join-Path $Root "native\armeabi-v7a\libghostlock.so")
)) {
    if (!(Test-Path $p)) { throw "missing prebuilt file: $p" }
}

if (Test-Path $Build) { Remove-Item -Recurse -Force $Build }
New-Item -ItemType Directory -Path $Build | Out-Null
$Classes = Join-Path $Build "classes"
$Dex = Join-Path $Build "dex"
$Gen = Join-Path $Build "gen"
New-Item -ItemType Directory -Path $Classes | Out-Null
New-Item -ItemType Directory -Path $Dex | Out-Null
New-Item -ItemType Directory -Path $Gen | Out-Null

Write-Host "== aapt2 compile =="
$aapt2 = Join-Path $BT "aapt2.exe"
$resZip = Join-Path $Build "res.zip"
& $aapt2 compile --dir (Join-Path $Root "res") -o $resZip
if ($LASTEXITCODE -ne 0) { throw "aapt2 compile failed" }

Write-Host "== aapt2 link =="
$baseApk = Join-Path $Build "base.apk"
& $aapt2 link -o $baseApk -I $Platform --manifest (Join-Path $Root "AndroidManifest.xml") `
    --min-sdk-version 29 --target-sdk-version 29 --version-code 1 --version-name 1.0 `
    -A (Join-Path $Root "assets") --java $Gen $resZip
if ($LASTEXITCODE -ne 0) { throw "aapt2 link failed" }

Write-Host "== javac =="
$javaFiles = @(Get-ChildItem (Join-Path $Root "src") -Recurse -Filter *.java | ForEach-Object { $_.FullName })
$javaFiles += @(Get-ChildItem $Gen -Recurse -Filter *.java | ForEach-Object { $_.FullName })
& (Join-Path $JBR "bin\javac.exe") -encoding UTF-8 -source 8 -target 8 `
    -bootclasspath $Platform -classpath $Platform -d $Classes $javaFiles
if ($LASTEXITCODE -ne 0) { throw "javac failed" }

Write-Host "== jar + d8 =="
$classesJar = Join-Path $Build "classes.jar"
& (Join-Path $JBR "bin\jar.exe") cf $classesJar -C $Classes .
if ($LASTEXITCODE -ne 0) { throw "jar failed" }
$d8bat = Join-Path $BT "d8.bat"
& cmd.exe /c "`"$d8bat`" --min-api 29 --lib `"$Platform`" --output `"$Dex`" `"$classesJar`""
if ($LASTEXITCODE -ne 0) { throw "d8 failed" }
$dexFile = Join-Path $Dex "classes.dex"
if (!(Test-Path $dexFile)) { throw "classes.dex missing" }

Write-Host "== add classes.dex and native lib =="
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::Open($baseApk, [System.IO.Compression.ZipArchiveMode]::Update)
try {
    [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
        $zip, $dexFile, "classes.dex", [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
    [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
        $zip, (Join-Path $Root "native\armeabi-v7a\libghostlock.so"),
        "lib/armeabi-v7a/libghostlock.so", [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
} finally {
    $zip.Dispose()
}

Write-Host "== zipalign =="
$aligned = Join-Path $Build "aligned.apk"
& (Join-Path $BT "zipalign.exe") -f -p 4 $baseApk $aligned
if ($LASTEXITCODE -ne 0) { throw "zipalign failed" }

Write-Host "== apksigner =="
$ks = Join-Path $Root "debug.keystore"
if (!(Test-Path $ks)) {
    & (Join-Path $JBR "bin\keytool.exe") -genkeypair -keystore $ks -storepass android -keypass android `
        -alias androiddebugkey -dname "CN=Android Debug,O=Android,C=US" -keyalg RSA -keysize 2048 -validity 10000
    if ($LASTEXITCODE -ne 0) { throw "keytool failed" }
}
$outApk = Join-Path $Build "XZ3GhostLock-debug.apk"
$apksigner = Join-Path $BT "apksigner.bat"
& cmd.exe /c "`"$apksigner`" sign --ks `"$ks`" --ks-pass pass:android --key-pass pass:android --out `"$outApk`" `"$aligned`""
if ($LASTEXITCODE -ne 0) { throw "apksigner failed" }

Write-Host "== verify =="
& cmd.exe /c "`"$apksigner`" verify --verbose `"$outApk`""
if ($LASTEXITCODE -ne 0) { throw "apksigner verify failed" }
Write-Host "APK: $outApk"
Get-Item $outApk | Select-Object FullName, Length
