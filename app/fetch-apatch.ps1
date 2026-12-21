param(
    [string]$Tag = "11282",
    [switch]$UseLatest,
    [string]$OutDir = "",
    [string]$ExpectedSha256 = "",
    [switch]$Force
)

$ErrorActionPreference = "Stop"

$DefaultPinnedTag = "11282"
$DefaultPinnedSha256 = "d6bf0dbcab95fb9a3aa111c35efd945267bcce3a41377c3297c3c1a9eab421a5"

if (-not $OutDir) {
    $OutDir = Join-Path $PSScriptRoot "assets"
}

if (-not $ExpectedSha256 -and -not $UseLatest -and $Tag -eq $DefaultPinnedTag) {
    $ExpectedSha256 = $DefaultPinnedSha256
}

$ApkOut = Join-Path $OutDir "APatch.apk"
$ApdOut = Join-Path $OutDir "apd"
$BusyboxOut = Join-Path $OutDir "busybox"
$KpOut = Join-Path $OutDir "kernelpatch.ko"

if (-not $Force) {
    $allPresent = (Test-Path $ApkOut) -and (Test-Path $ApdOut) -and (Test-Path $BusyboxOut)
    if ($allPresent) {
        Write-Host "[*] APatch.apk, apd, and busybox already exist in $OutDir (use -Force to re-download)."
        if (-not (Test-Path $KpOut)) {
            Write-Host "[!] Note: kernelpatch.ko is not in $OutDir. It is not included in APatch Manager releases and must be supplied separately."
        }
        exit 0
    }
}

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$apiUrl = if ($UseLatest) {
    "https://api.github.com/repos/bmax121/APatch/releases/latest"
} else {
    "https://api.github.com/repos/bmax121/APatch/releases/tags/$Tag"
}

Write-Host "[*] Fetching release metadata: $apiUrl"
$headers = @{
    "User-Agent" = "ghostlock-fetch-apatch"
    "Accept"     = "application/vnd.github+json"
}
$release = Invoke-RestMethod -Uri $apiUrl -Headers $headers -Method Get

$apkAsset = $release.assets |
    Where-Object { $_.name -like "*.apk" -and $_.name -notlike "*debug*" } |
    Select-Object -First 1

if (-not $apkAsset) {
    $apkAsset = $release.assets | Where-Object { $_.name -like "*.apk" } | Select-Object -First 1
}
if (-not $apkAsset) {
    throw "No APK asset found in release '$($release.tag_name)'."
}

$tmpApk = Join-Path ([System.IO.Path]::GetTempPath()) ("apatch-" + [Guid]::NewGuid().ToString("N") + ".apk")
try {
    Write-Host "[*] Downloading $($apkAsset.name) ($($release.tag_name))..."
    Invoke-WebRequest -Uri $apkAsset.browser_download_url -Headers @{ "User-Agent" = "ghostlock-fetch-apatch" } -OutFile $tmpApk -UseBasicParsing

    $actualHash = (Get-FileHash -Path $tmpApk -Algorithm SHA256).Hash.ToLowerInvariant()
    Write-Host "[*] SHA-256: $actualHash"
    if ($ExpectedSha256) {
        $want = $ExpectedSha256.Trim().ToLowerInvariant()
        if ($actualHash -ne $want) {
            throw "SHA-256 mismatch! Expected: $want, Actual: $actualHash"
        }
        Write-Host "[+] SHA-256 verified."
    }

    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [System.IO.Compression.ZipFile]::OpenRead($tmpApk)
    try {
        $entries = @(
            @{ Source = "lib/arm64-v8a/libapd.so";     Dest = $ApdOut;     Label = "apd" },
            @{ Source = "lib/arm64-v8a/libbusybox.so"; Dest = $BusyboxOut; Label = "busybox" }
        )
        foreach ($item in $entries) {
            $entry = $zip.GetEntry($item.Source)
            if (-not $entry) {
                throw "Missing entry '$($item.Source)' inside $($apkAsset.name)."
            }
            Write-Host "[*] Extracting $($item.Source) -> $($item.Dest)"
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $item.Dest, $true)
        }
    } finally {
        $zip.Dispose()
    }

    Copy-Item -Path $tmpApk -Destination $ApkOut -Force
    Write-Host "[+] Saved APatch.apk, apd, and busybox to $OutDir"
} finally {
    if (Test-Path $tmpApk) {
        Remove-Item -Path $tmpApk -Force -ErrorAction SilentlyContinue
    }
}

if (-not (Test-Path $KpOut)) {
    Write-Host "[!] Note: kernelpatch.ko is not in $OutDir. It is not included in APatch Manager releases and must be supplied separately."
}
