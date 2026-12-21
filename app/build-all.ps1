param(
    [switch]$SkipApatch,
    [switch]$SkipNative,
    [switch]$SkipKernelPatch,
    [switch]$ForceApatch,
    [string]$ApatchTag = "11282",
    [string]$Ndk = "",
    [string]$KernelDir = "",
    [string]$KpDir = ""
)

$ErrorActionPreference = "Stop"
$Root = $PSScriptRoot
$RepoRoot = Split-Path $Root -Parent

function Convert-ToWslPath([string]$Value) {
    if (!$Value) { return "" }
    if ($Value -match '^[A-Za-z]:[\\/]') {
        $win = $Value -replace '\\', '/'
        return (& wsl.exe wslpath -a -u $win).Trim()
    }
    return $Value
}

function Invoke-WslScript([string]$ScriptName, [hashtable]$EnvVars) {
    $wslRoot = (& wsl.exe wslpath -a -u ($RepoRoot -replace '\\', '/')).Trim()
    if ($LASTEXITCODE -ne 0 -or !$wslRoot) {
        throw "wsl.exe/wslpath is not available; run from WSL or install WSL."
    }
    $parts = @("cd '$wslRoot' &&")
    foreach ($key in $EnvVars.Keys) {
        $value = $EnvVars[$key]
        if ($value) {
            $escaped = $value.ToString().Replace("'", "'`"'`"'")
            $parts += "$key='$escaped'"
        }
    }
    $parts += "./app/$ScriptName"
    $command = $parts -join " "
    Write-Host "== $ScriptName =="
    & wsl.exe bash -lc $command
    if ($LASTEXITCODE -ne 0) {
        throw "$ScriptName failed"
    }
}

if (-not $SkipApatch) {
    Write-Host "== fetch-apatch.ps1 =="
    $fetchScript = Join-Path $Root "fetch-apatch.ps1"
    if ($ForceApatch) {
        & $fetchScript -Tag $ApatchTag -Force
    } else {
        & $fetchScript -Tag $ApatchTag
    }
    if ($LASTEXITCODE -ne 0) {
        throw "fetch-apatch.ps1 failed"
    }
}

if (-not $SkipNative) {
    Invoke-WslScript "build-native.sh" @{ "NDK" = (Convert-ToWslPath $Ndk) }
}

if (-not $SkipKernelPatch) {
    Invoke-WslScript "build-kernelpatch.sh" @{
        "KERNEL_DIR" = (Convert-ToWslPath $KernelDir)
        "KP_DIR" = (Convert-ToWslPath $KpDir)
    }
}

Write-Host "== build.ps1 =="
& (Join-Path $Root "build.ps1")
