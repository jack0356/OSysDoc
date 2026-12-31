# Windows Sandbox'i acar ve icinde onarim-dene.ps1'i calistirir. Sonuclar: cikti\deneme. Sandbox kapaninca icindeki her sey silinir.
# -Pencere: onarim-dene.ps1 yerine pencere-dene.ps1 (programin kendi penceresi, dugmelere basilir).
param([switch]$Pencere)
$ErrorActionPreference = 'Stop'
$kok = Split-Path $PSScriptRoot; $sonuc = Join-Path $kok 'cikti\deneme'
if (!(Test-Path "$env:windir\System32\WindowsSandbox.exe")) { throw 'Windows Sandbox kurulu degil.' }
if (Test-Path $sonuc) { Rename-Item $sonuc "deneme-$((Get-Item $sonuc).LastWriteTime.ToString('yyyyMMdd-HHmmss'))" }
$null = New-Item -ItemType Directory $sonuc
function Klasor($ev, $ic, $salt) { "<MappedFolder><HostFolder>$([Security.SecurityElement]::Escape($ev))</HostFolder><SandboxFolder>$ic</SandboxFolder><ReadOnly>$salt</ReadOnly></MappedFolder>" }
$wsb = Join-Path $kok 'cikti\deneme.wsb'
# vGPU kapali: ekran kartina dokunulmaz.
Set-Content $wsb -Encoding UTF8 @"
<Configuration>
<VGpu>Disable</VGpu><Networking>Enable</Networking><AudioInput>Disable</AudioInput><VideoInput>Disable</VideoInput><ClipboardRedirection>Disable</ClipboardRedirection><PrinterRedirection>Disable</PrinterRedirection><MemoryInMB>$(if ($Pencere) { 4096 } else { 8192 })</MemoryInMB>
<MappedFolders>
$(Klasor (Join-Path $kok 'cikti') 'C:\deneme-kurulum' 'true')
$(Klasor (Join-Path $kok 'program') 'C:\deneme-program' 'true')
$(Klasor $PSScriptRoot 'C:\deneme-betik' 'true')
$(Klasor $sonuc 'C:\deneme-sonuc' 'false')
</MappedFolders>
<LogonCommand><Command>powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Start-Process powershell.exe -Verb RunAs -ArgumentList '-NoExit -NoProfile -ExecutionPolicy Bypass -File C:\deneme-betik\$(if ($Pencere) { 'pencere-dene' } else { 'onarim-dene' }).ps1'"</Command></LogonCommand>
</Configuration>
"@
Start-Process "$env:windir\System32\WindowsSandbox.exe" "`"$wsb`""
"Sandbox acildi. Sonuc: $sonuc\sonuc.txt"
