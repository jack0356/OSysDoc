# OSysDoc.exe'yi ve kurulum dosyasini cikti klasorune uretir. Gereken: Inno Setup 6.
# -Kisisel <klasor>: icinde Ozel.ps1 ve Ozel-en.txt bulunan klasor; yalniz kendi bilgisayarina kurmak icin.
# -Imza <signtool secenekleri>: exe, betik ve kurulum dosyalarini imzalar. Ornek:
#   -Imza '/sha1 <sertifika parmak izi> /fd sha256 /tr http://time.certum.pl /td sha256'
param([string]$Kisisel, [string]$Izin = 'admin', [string]$Imza)
$ErrorActionPreference = 'Stop'
$kok = Split-Path $PSScriptRoot; $cikti = Join-Path $kok 'cikti'; $null = New-Item -ItemType Directory -Force $cikti
$bildirim = Join-Path $PSScriptRoot 'OSysDoc.manifest'
if ($Izin -ne 'admin') { $bildirim = Join-Path $cikti 'deneme.manifest'; (Get-Content (Join-Path $PSScriptRoot 'OSysDoc.manifest') -Raw).Replace('requireAdministrator', 'asInvoker') | Set-Content $bildirim -Encoding UTF8 }
& "$env:windir\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /optimize /out:"$cikti\OSysDoc.exe" /win32icon:"$kok\program\OSysDoc.ico" /win32manifest:"$bildirim" /reference:System.Windows.Forms.dll "$PSScriptRoot\baslatici.cs"
if ($LASTEXITCODE) { throw 'OSysDoc.exe derlenemedi.' }
$ek = @("/DIzin=$Izin"); if ($Kisisel) { $ek += "/DKisisel=$((Resolve-Path $Kisisel).Path)" }
if ($Imza) {
    $signtool = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\signtool.exe" | Sort-Object FullName | Select-Object -Last 1 -ExpandProperty FullName
    if (!$signtool) { throw 'signtool.exe bulunamadi (Windows SDK).' }
    if (Test-Path "$cikti\program") { Remove-Item "$cikti\program" -Recurse }
    Copy-Item "$kok\program" "$cikti\program" -Recurse   # kaynak dosyalar imzasiz kalsin
    & $signtool sign /q @(-split $Imza) "$cikti\OSysDoc.exe" @(Get-ChildItem "$cikti\program\*.ps1" | ForEach-Object FullName)
    if ($LASTEXITCODE) { throw 'Imzalanamadi.' }
    $ek += '/DImzali', "/DProgram=$cikti\program", "/Simza=`$q$signtool`$q sign /q $Imza `$f"
}
$iscc = @("$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe", "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:ProgramFiles\Inno Setup 6\ISCC.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (!$iscc) { throw 'Inno Setup 6 bulunamadi: https://jrsoftware.org/isdl.php' }
& $iscc /Qp @ek (Join-Path $PSScriptRoot 'OSysDoc.iss')
if ($LASTEXITCODE) { throw 'Kurulum dosyasi derlenemedi.' }
Get-ChildItem $cikti -Filter *.exe | Select-Object Name, Length
