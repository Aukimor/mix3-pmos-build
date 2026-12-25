#requires -Version 5.1
<#
.SYNOPSIS
  Guided fastboot installer for postmarketOS on Xiaomi MIX 3 (perseus).
.DESCRIPTION
  Validates images and device identity, optionally temp-boots boot.img for a
  preflight check, then requires explicit confirmation before erasing dtbo and
  writing boot + userdata.
#>
[CmdletBinding()]
param(
    [string]$ImageDir = (Get-Location).Path,
    [string]$Fastboot = '',
    [switch]$SkipTempBoot,
    [switch]$SkipDtboErase
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Stop-WithMessage([string]$Message) {
    Write-Host "ERROR: $Message" -ForegroundColor Red
    exit 1
}

function Read-Choice([string]$Prompt) {
    $answer = Read-Host "$Prompt [y/N]"
    return ($answer.Trim().ToLowerInvariant() -in @('y','yes'))
}

function Invoke-Fastboot([string[]]$Arguments) {
    Write-Host ('> ' + $Fastboot + ' ' + ($Arguments -join ' ')) -ForegroundColor DarkGray
    & $Fastboot @Arguments
    if ($LASTEXITCODE -ne 0) {
        Stop-WithMessage "fastboot failed (exit $LASTEXITCODE): $($Arguments -join ' ')"
    }
}

function Wait-For-Fastboot([int]$TimeoutSeconds = 180) {
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        $out = (& $Fastboot devices 2>&1 | Out-String).Trim()
        if ($out -match '\S+\s+fastboot') {
            Write-Host $out
            return
        }
        Start-Sleep -Seconds 2
    }
    Stop-WithMessage 'No fastboot device found within the timeout.'
}

function Assert-PerseusFastboot {
    $product = (& $Fastboot getvar product 2>&1 | Out-String).Trim()
    Write-Host $product
    if ($LASTEXITCODE -ne 0 -or $product -notmatch '(?im)^\s*(?:\(bootloader\)\s*)?product:\s*perseus\s*$') {
        Stop-WithMessage 'Device product is not confirmed as perseus. Nothing was flashed.'
    }
    $info = (& $Fastboot oem device-info 2>&1 | Out-String).Trim()
    Write-Host $info
    if ($LASTEXITCODE -ne 0 -or $info -notmatch '(?i)unlocked\s*:\s*true') {
        Stop-WithMessage 'Bootloader unlock is not confirmed. Nothing was flashed.'
    }
}

Write-Host ''
Write-Host 'MIX 3 / perseus postmarketOS installer' -ForegroundColor Cyan
Write-Host '========================================' -ForegroundColor Cyan

$ImageDir = [System.IO.Path]::GetFullPath($ImageDir)
$bootImage = Join-Path $ImageDir 'boot.img'
$rootfsImage = Join-Path $ImageDir 'xiaomi-perseus.img'
if (-not (Test-Path -LiteralPath $bootImage -PathType Leaf)) {
    $foundBoot = Get-ChildItem -LiteralPath $ImageDir -Recurse -File -Filter 'boot.img' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($foundBoot) {
        $bootImage = $foundBoot.FullName
        $rootfsImage = Join-Path $foundBoot.DirectoryName 'xiaomi-perseus.img'
        $ImageDir = $foundBoot.DirectoryName
    }
}
foreach ($f in @($bootImage, $rootfsImage)) {
    if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { Stop-WithMessage "Missing image: $f" }
}

if ([string]::IsNullOrWhiteSpace($Fastboot)) {
    $cmd = Get-Command fastboot.exe -ErrorAction SilentlyContinue
    if (-not $cmd) { $cmd = Get-Command fastboot -ErrorAction SilentlyContinue }
    if ($cmd) { $Fastboot = $cmd.Source }
}
if ([string]::IsNullOrWhiteSpace($Fastboot)) {
    Stop-WithMessage 'fastboot not found. Install Android Platform-Tools, add it to PATH, or pass -Fastboot C:\platform-tools\fastboot.exe.'
}
Write-Host "Fastboot: $Fastboot"
Write-Host "Images:   $ImageDir"
try { & $Fastboot --version; if ($LASTEXITCODE -ne 0) { throw 'non-zero exit' } } catch { Stop-WithMessage 'fastboot --version failed.' }

Write-Host ''
Write-Host 'Put the phone in bootloader fastboot mode (Volume Down + Power), connect USB.' -ForegroundColor Yellow
Wait-For-Fastboot
Assert-PerseusFastboot

Write-Host ''
Write-Host 'WARNING: flashing userdata erases Android user data.' -ForegroundColor Red
Write-Host 'Keep stock boot.img and dtbo.img for rollback.' -ForegroundColor Red

if (-not $SkipTempBoot) {
    if (Read-Choice 'Temporarily boot this boot.img first (recommended; no partition is written)') {
        Invoke-Fastboot @('boot', $bootImage)
        Write-Host ''
        Write-Host 'Phone is now running pmOS. Verify USB network + SSH:' -ForegroundColor Yellow
        Write-Host '  host: 172.16.42.2   phone: 172.16.42.1   user: user'
        Write-Host '  ssh -i <private-key> user@172.16.42.1'
        Write-Host 'Check: cat /sys/kernel/security/lsm  (must contain landlock)'
        if (-not (Read-Choice 'Did temporary boot and SSH/Landlock checks pass')) {
            Write-Host 'Stopped; no partition was flashed.' -ForegroundColor Green
            exit 0
        }
        Write-Host ''
        Write-Host 'The phone is in pmOS, not fastboot. Power off, then hold Volume Down + Power.' -ForegroundColor Yellow
        Write-Host 'Reconnect USB and press Enter here when fastboot is active.'
        [void](Read-Host)
        Wait-For-Fastboot
        Assert-PerseusFastboot
    }
}

Write-Host ''
Write-Host 'Destructive operations:' -ForegroundColor Red
if (-not $SkipDtboErase) { Write-Host '  fastboot erase dtbo' -ForegroundColor Red }
Write-Host '  fastboot flash boot boot.img' -ForegroundColor Red
Write-Host '  fastboot -S 64M flash userdata xiaomi-perseus.img' -ForegroundColor Red
Write-Host 'Stock Android will not boot normally until its boot.img + dtbo.img are restored.' -ForegroundColor Red
 $confirm = Read-Host 'Type exactly FLASH PERSEUS to continue'
 if ($confirm -cne 'FLASH PERSEUS') {
     Write-Host 'Cancelled; no destructive command was run.' -ForegroundColor Green
     exit 0
}

if (-not $SkipDtboErase) { Invoke-Fastboot @('erase','dtbo') }
Invoke-Fastboot @('flash','boot',$bootImage)
Invoke-Fastboot @('-S','64M','flash','userdata',$rootfsImage)
Invoke-Fastboot @('reboot')
Write-Host ''
Write-Host 'Done. After pmOS boots, connect with: ssh -i <private-key> user@172.16.42.1' -ForegroundColor Green
