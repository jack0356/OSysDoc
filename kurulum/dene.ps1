# Uretilen kurulumu dener: kurar, saglik kontrollerini calistirir (yalniz okur), kaldirir. Bos bir bilgisayarda calistirilmali.
$ErrorActionPreference = 'Stop'
if (!$env:GITHUB_ACTIONS) { throw 'Bu betik yalniz GitHub Actions icindir; bu bilgisayardaki OSysDoc kurulumunu kaldirir.' }
$kur = Get-ChildItem (Join-Path (Split-Path $PSScriptRoot) 'cikti\OSysDoc-Setup-*.exe') | Select-Object -First 1
$sessiz = '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART'; $yer = "$env:ProgramFiles\OSysDoc"
$p = Start-Process $kur.FullName $sessiz -PassThru; if (!$p.WaitForExit(120000) -or $p.ExitCode) { throw "Kurulamadi: $($p.ExitCode)" }
foreach ($f in 'OSysDoc.exe', 'OSysDoc.ps1', 'Kontroller.ps1', 'Haftalik.ps1', 'Dil.ps1', 'Diller\en.txt', 'Sahneler\SSaglik1.xaml') { if (!(Test-Path "$yer\$f")) { throw "Eksik dosya: $f" } }
"Kuruldu: $(@(Get-ChildItem $yer -Recurse -File).Count) dosya"

$null = New-Item -ItemType Directory -Force "$yer\Kayitlar"
. "$yer\Kontroller.ps1"
if ($kur.Name -ne "OSysDoc-Setup-$Surum.exe") { throw "Surum numaralari tutmuyor: $($kur.Name), Kontroller.ps1 $Surum" }
$sonuc = @(foreach ($k in $Kontroller | Where-Object { !$_.Derin -and !$_.Arac }) { Invoke-Kontrol $k })
$sonuc | Group-Object Derece | ForEach-Object { "$($_.Name): $($_.Count)" }
$sonuc | Where-Object { $_.Derece -ne 'İyi' } | ForEach-Object { "$($_.Derece) - $($_.Ad): $($_.Bulgu)" }
if ($sonuc.Count -lt 30) { throw "Beklenenden az sonuc: $($sonuc.Count)" }

$p = Start-Process "$yer\unins000.exe" $sessiz -PassThru; if (!$p.WaitForExit(120000)) { throw 'Kaldirma bitmedi.' }
Start-Sleep 3
if (Test-Path "$yer\OSysDoc.exe") { throw 'Kaldirilamadi.' }
'Kaldirildi.'
exit 0   # hatalar yukarıda throw ile durur; netsh gibi araçların çıkış kodu sayılmaz
