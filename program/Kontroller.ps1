# Kontroller.ps1 - OSysDoc programinin kontrol listesi.
# Tarama bloklari hicbir seyi degistirmez; yalnizca okur. Degisiklik sadece Komut metni calistirilinca olur.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$Surum = '0.9.2'   # kurulum\OSysDoc.iss ve baslatici.cs ile ayni olmali
$KayitKlasoru = Join-Path $PSScriptRoot 'Kayitlar'
$OnarimDosyasi = Join-Path $KayitKlasoru 'onarimlar.json'
$YoneticiMi = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

. (Join-Path $PSScriptRoot 'Dil.ps1')

# Toplu: "Tümünü Onar" bu satırı da çalıştırabilir (düşük riskli onarım).
function Sonuc([string]$Derece, [string]$Bulgu, [string]$Komut = '', [string]$Tur = 'Onar', [string]$Ad = '', [switch]$Toplu) {
    [pscustomobject]@{ Derece = $Derece; Bulgu = $Bulgu; Komut = $Komut; Tur = $(if ($Komut) { $Tur } else { '' }); Ad = $Ad; Toplu = [bool]$Toplu }
}
function Tirnak([string]$m) { "'" + $m.Replace("'", "''") + "'" }
function Deger([string]$yol, [string]$ad) {
    $k = Get-Item -LiteralPath $yol -ErrorAction SilentlyContinue
    if ($k) { $k.GetValue($ad, $null, 'DoNotExpandEnvironmentNames') }
}
# Olay yoksa bos doner; erisim hatasi gibi gercek hatalari yukari atar.
function Olaylar([string]$Gunluk, [string]$Kaynak, [int[]]$Id, [datetime]$Baslangic) {
    $f = @{ LogName = $Gunluk; ProviderName = $Kaynak; StartTime = $Baslangic }
    if ($Id) { $f.Id = $Id }
    try { Get-WinEvent -FilterHashtable $f }
    catch { if ($_.FullyQualifiedErrorId -notmatch 'NoMatchingEventsFound|NoMatchingProvidersFound') { throw } }
}
# Olay gunlugune bakan kontroller, son onarimdan onceki eski hatalari saymaz.
function SonOnarimdanBeri([string]$KontrolId, [int]$Gun) {
    $sinir = (Get-Date).AddDays(-$Gun)
    if (Test-Path -LiteralPath $OnarimDosyasi) {
        $z = (Get-Content -LiteralPath $OnarimDosyasi -Raw -Encoding UTF8 | ConvertFrom-Json).$KontrolId
        if ($z -and [datetime]$z -gt $sinir) { return [datetime]$z }
    }
    $sinir
}
# Kayit defterinden silmeden once anahtarin yedegini alan komut uretir.
function SilmeKomutu([string]$Anahtar, [string]$Ad) {
    $yedek = Join-Path $KayitKlasoru ("yedek-{0:yyyyMMdd-HHmmss}-{1}.reg" -f (Get-Date), [guid]::NewGuid().ToString('N').Substring(0, 6))
    # Bu engel reg.exe'yi de durdurur; yedek dosyasi elle yazilir.
    if ($Ad -eq 'DisableRegistryTools') { return "Set-Content -LiteralPath $(Tirnak $yedek) -Encoding Unicode -ErrorAction Stop -Value 'Windows Registry Editor Version 5.00', '', $(Tirnak "[$Anahtar]"), $(Tirnak ('"{0}"=dword:{1:x8}' -f $Ad, [int](Deger "Registry::$Anahtar" $Ad))); Remove-ItemProperty -LiteralPath $(Tirnak "Registry::$Anahtar") -Name $Ad" }
    "reg export $(Tirnak $Anahtar) $(Tirnak $yedek) /y; if (`$LASTEXITCODE -eq 0) { Remove-ItemProperty -LiteralPath $(Tirnak "Registry::$Anahtar") -Name $(Tirnak $Ad) }"
}
# Korumali servislerde (msiserver, BFE...) Set-Service yoneticiye de "erisim engellendi" der; ayar kayit defterine yazilir.
function ServisKomutu([string]$Ad, [string]$Tip) {
    "try { Set-Service $Ad -StartupType $Tip -ErrorAction Stop } catch { Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\$Ad' Start $(@{ Automatic = 2; Manual = 3 }[$Tip]) -Type DWord -ErrorAction Stop; `$global:OSysYeniden = `$true; `$Error.Clear(); Write-Host $(Tirnak (Cevir 'Ayar, bilgisayar yeniden başlatılınca geçerli olur.')) -ForegroundColor Yellow }"
}
# DISM'in kodu saklanir; yoksa ardindan calisan sfc onu ezer.
$DismKomutu = 'DISM /Online /Cleanup-Image /RestoreHealth; $dism = $LASTEXITCODE; sfc /scannow'

# ---- ONARIM SONUCU
# Komutun akisini degistirmeden, pencere kapanirken son hatayi yazar. trap ve try/finally kullanilmaz: hatada durmasi gereken komutu surdurur ya da tersini yaparlar.
function OnarimMetni([string]$Komut, [string]$KayitDosyasi) {
    "`$null = Register-EngineEvent PowerShell.Exiting -Action { [IO.File]::WriteAllLines($(Tirnak $KayitDosyasi), [string[]]@(`"`$global:OSysYeniden`", `"`$(if (`$global:dism) { `$global:dism } else { `$global:LASTEXITCODE })`", `"`$(if (`$global:Error.Count) { `$global:Error[0].Exception.Message -replace '\s+', ' ' })`")) }`r`n`$Error.Clear()`r`n$Komut"
}
# Kayit yoksa pencere elle kapatilmistir.
function OnarimKaydi([string]$KayitDosyasi) {
    if (!(Test-Path -LiteralPath $KayitDosyasi)) { return }
    $s = @([IO.File]::ReadAllLines($KayitDosyasi)) + '', '', ''
    [pscustomobject]@{ Yeniden = $s[0] -eq 'True'; Kod = $(if ($s[1]) { [long]$s[1] } else { 0 }); Hata = $s[2].Trim() }
}
# Suruyor: onarimdan sonraki taramada sorun hala var. Durdu: komut hata yuzunden yarida kaldi.
function OnarimSonucu([string]$Id, [string]$Ad, [string]$Komut, $Kayit, [bool]$Suruyor, [bool]$Durdu) {
    $yeniden = $Kayit.Yeniden -or $Kayit.Kod -in 3010, 1641; $sebep = ''; $oneri = ''; $kod = if ($Kayit.Kod) { '0x{0:X8}' -f ($Kayit.Kod -band 0xFFFFFFFFL) }
    if (!$Suruyor) { $durum = 'Düzeldi'; if ($yeniden) { $oneri = 'Tam olarak geçerli olması için bilgisayarı yeniden başlat.' } }
    elseif (!$Durdu -and ($yeniden -or $Komut -match 'netsh|chkdsk')) { $durum = 'Yeniden başlatma bekliyor'; $oneri = 'Bilgisayarı yeniden başlat, sonra yeniden tara.' }
    else {
        $durum = 'Düzelmedi'
        $kaynakYok = $Komut.StartsWith('DISM ', 'Ordinal') -and $kod -in '0x800F081F', '0x800F0906', '0x800F0907', '0x800F0950', '0x800F0954'
        $winreYok = $Id -eq 'WinRE' -and !(Test-Path -LiteralPath "$env:windir\System32\Recovery\Winre.wim")
        $sebep = if ($kaynakYok) { "Windows, onarım için gereken dosyaları bulamadı ($kod)." } elseif ($winreYok) { 'Kurtarma dosyası (Winre.wim) bu bilgisayarda yok.' }
            elseif ($Kayit.Hata) { "Windows'un yanıtı: $($Kayit.Hata)" } elseif ($Durdu) { 'Komut bir hata yüzünden yarıda durdu.' } elseif ($kod) { "Komut hata koduyla bitti: $kod." } else { 'Komut hatasız bitti ama sorun sürüyor.' }
        # Windows'u yeniden yuklemek, havuz icin dondurulan suruculeri degistirebilir.
        $oneri = if (($kaynakYok -or $winreYok) -and !(HavuzKilidiAktif)) { 'Ayarlar > Sistem > Kurtarma bölümündeki "Windows Update kullanarak sorunları düzelt" seçeneği Windows dosyalarını yeniler; programların ve dosyaların kalır.' }
            else { 'Bilgisayarı yeniden başlatıp yeniden tara. Sürerse "Sorun Bildir" ile rapor gönder.' }
    }
    [pscustomobject]@{ Id = $Id; Ad = $Ad; Durum = $durum; Sebep = $sebep; Oneri = $oneri }
}

# ---- GERI AL
# Yalniz eksik kayitlari geri koyar; yedekten sonra degisen veya yeniden olusan degerlere dokunmaz.
function YedekYukle([string]$Dosya) {
    $cikti = New-Object Collections.Generic.List[string]; $k = $null; $atla = $false; $n = 0
    foreach ($s in [IO.File]::ReadAllLines($Dosya)) {
        if ($s -match '^\[(.+)\]$') { $k = Get-Item -LiteralPath "Registry::$($Matches[1])" -ErrorAction SilentlyContinue; $atla = $false; if (!$k) { $n++ }; $cikti.Add('') }
        elseif ($s -match '^(@|"((?:[^"\\]|\\.)*)")=') { $ad = if ($Matches[1] -eq '@') { '' } else { $Matches[2] -replace '\\(.)', '$1' }; $atla = $k -and $k.GetValueNames() -contains $ad; if (!$atla) { $n++ } }
        if (!$atla) { $cikti.Add($s) }
    }
    if ($n) {
        $gecici = Join-Path $KayitKlasoru 'geri-yukle.reg'; [IO.File]::WriteAllLines($gecici, $cikti, [Text.Encoding]::Unicode)
        reg import $gecici; $kod = $LASTEXITCODE; Remove-Item -LiteralPath $gecici
        if ($kod) { Write-Host (Cevir 'Geri yüklenemedi; yedek yerinde duruyor.') -ForegroundColor Red; Start-Sleep 5; return }
    }
    $eski = Join-Path $KayitKlasoru 'geri-yuklenen'; $null = New-Item -ItemType Directory -Force $eski; Move-Item -LiteralPath $Dosya $eski -Force
    Write-Host (Cevir $(if ($n) { 'Geri yüklendi.' } else { 'Yedekteki kayıtların hepsi zaten yerinde; bir şey değişmedi.' })) -ForegroundColor Green
}

# ---- SORUN RAPORU. Herkese acik bir sayfaya yapistirilacagi icin kisisel bilgi tasimaz; emin olunmayan yer fazladan silinir.
function KisiselTemizle([string]$m) {
    $o = 'IgnoreCase, CultureInvariant'
    $m = [regex]::Replace($m, '[a-z]:\\[^\r\n"<>|]*', '<yol>', $o); $m = [regex]::Replace($m, '\\\\[^\s"]+', '<yol>', $o)
    # Ayni ad ı/I/i/İ veya O/Ö gibi farkli harflerle yazilmis olabilir.
    foreach ($x in @($env:USERNAME, (Split-Path $env:USERPROFILE -Leaf), $env:COMPUTERNAME, $env:USERDOMAIN) + "$env:USERNAME".Split(' ') | Where-Object { "$_".Length -gt 2 } | Select-Object -Unique) {
        $a = [regex]::Escape($x); foreach ($h in 'iıİI','oöOÖ','uüUÜ','sşSŞ','cçCÇ','gğGĞ') { $a = [regex]::Replace($a, "(?<!\\)[$h]", "[$h]") }
        $m = [regex]::Replace($m, $a, '<ad>', $o)
    }
    $m = [regex]::Replace($m, '[\w.+-]+@[\w-]+\.[\w.-]+', '<e-posta>', $o); $m = [regex]::Replace($m, 'S-1-5-[\d-]+|\{?[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}\}?', '<kimlik>', $o)
    [regex]::Replace($m, '\b\d{1,3}(\.\d{1,3}){3}\b|\b([0-9a-f]{2}[:-]){5}[0-9a-f]{2}\b|(?<![\w:])([0-9a-f]{0,4}:){3,7}[0-9a-f]{0,4}', '<adres>', $o)
}
# Yalniz bu bilgisayara ait kontroller ve kilitli satirlar rapora girmez.
function SorunRaporu($Satirlar, [string[]]$Sonuclar) {
    $v = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $m = @("OSysDoc $Surum, Windows $($v.DisplayVersion) ($($v.CurrentBuild).$($v.UBR)) $($v.EditionID), $Dil / $((Get-UICulture).Name)", '')
    $m += foreach ($x in $Satirlar | Where-Object { !$_.Arac -and $_.Derece -ne 'İyi' -and $_.Tur -ne 'Kilitli' -and $_.Id -notin $OzelKontroller.Id }) { "- $($x.Id) [$(Cevir $(if ($x.Derece -eq 'Orta') { 'Dikkat' } elseif ($x.Derece -eq 'Kötü') { 'Acil' } else { $x.Derece }))] $(Cevir $x.Ad): $(Cevir $x.Bulgu)" }
    if ($Sonuclar) { $m += @('', '--') + $Sonuclar }
    KisiselTemizle ($m -join "`r`n")
}

# Calistirma satirindan program yolunu cikarir; emin olunamazsa $null doner.
function ProgramYolu([string]$Satir) {
    $s = [Environment]::ExpandEnvironmentVariables($Satir).Trim()
    if ($s -match '^"([a-zA-Z]:\\[^"]+\.exe)"') { return $Matches[1] }
    if ($s -match '^([a-zA-Z]:\\[^"]*?\.exe)(\s|$)') { return $Matches[1] }
}

# ---- OZEL KILITLER. Istege bagli Ozel.ps1, bu bilgisayarda bir sure degismemesi gerekenleri kilitler ve kendi kontrollerini ekler.
# Dosya yoksa hicbir sey kilitlenmez.
$OzelKontroller = @(); $OzelAtlanan = @()   # OzelAtlanan: kopya aranmayacak klasor adlari
function KilitliMi([string]$Metin) { $false }
function HavuzKilidiAktif { $false }
function HavuzKosuyorMu { $false }
if (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'Ozel.ps1')) { . (Join-Path $PSScriptRoot 'Ozel.ps1') }

# ---- SURUCU GUNCELLEME (kaynak: Microsoft'un surucu katalogu; yalnizca imzali surucular)
function SurucuKatalogu([string]$Olcut) { @((New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher().Search($Olcut).Updates) }
function AygitSurucusu([string]$DonanimKimligi) {
    $aygit = @(Get-CimInstance Win32_PnPEntity -Property DeviceID, HardwareID | Where-Object { $_.HardwareID -contains $DonanimKimligi }).DeviceID
    Get-CimInstance Win32_PnPSignedDriver -Property DeviceID, DeviceName, DriverVersion, InfName | Where-Object { $_.DeviceID -in $aygit }
}
# Onarim penceresinde calisir: eski surucuyu yedekler, yenisini indirip kurar, sonucu gecmise yazar.
function SurucuKur([string]$Kimlik) {
    $baslik = $Kimlik; $not = ''
    try {
        $u = SurucuKatalogu "UpdateID='$Kimlik'" | Select-Object -First 1
        if (!$u) { throw 'Bu sürüm artık katalogda yok.' }
        $baslik = $u.Title
        if ((HavuzKilidiAktif) -and (KilitliMi "$baslik $($u.DriverProvider) $($u.DriverHardwareID)")) { throw 'Havuz dönemi bitene kadar kilitli.' }
        $eski = @(AygitSurucusu $u.DriverHardwareID); $not = "eski sürüm $($eski[0].DriverVersion)"
        foreach ($inf in $eski.InfName | Where-Object { $_ -and $_.StartsWith('oem', 'OrdinalIgnoreCase') } | Select-Object -Unique) {
            $yedek = Join-Path $KayitKlasoru ("surucu-yedek-{0:yyyyMMdd-HHmmss-fff}-{1}" -f (Get-Date), [IO.Path]::GetFileNameWithoutExtension($inf))
            Write-Host (Cevir "Eski sürücü yedekleniyor: $yedek")
            $null = New-Item -ItemType Directory $yedek
            pnputil /export-driver $inf $yedek
            if ($LASTEXITCODE) { throw 'Eski sürücü yedeklenemedi; yeni sürüm kurulmadı.' }
            $not += ", yedek $yedek"
        }
        $liste = New-Object -ComObject Microsoft.Update.UpdateColl; [void]$liste.Add($u)
        if (!$u.EulaAccepted) { $u.AcceptEula() }
        $oturum = New-Object -ComObject Microsoft.Update.Session
        Write-Host (Cevir "İndiriliyor: $baslik")
        $is = $oturum.CreateUpdateDownloader(); $is.Updates = $liste; $r = $is.Download()
        if ($r.ResultCode -ne 2) { throw "İndirilemedi (kod $($r.ResultCode), 0x$('{0:X8}' -f $r.HResult))." }
        Write-Host (Cevir 'Kuruluyor; aygıt birkaç saniye kesilebilir.')
        $is = $oturum.CreateUpdateInstaller(); $is.Updates = $liste; $r = $is.Install()
        if ($r.ResultCode -notin 2, 3) { throw "Kurulamadı (kod $($r.ResultCode), 0x$('{0:X8}' -f $r.HResult))." }
        $sonuc = if ($r.RebootRequired) { $global:OSysYeniden = $true; 'KURULDU, yeniden başlatma gerekiyor' } else { 'KURULDU' }
        Write-Host (Cevir $sonuc) -ForegroundColor Green
    } catch {
        $sonuc = "OLMADI: $($_.Exception.Message)"
        Write-Host (Cevir $sonuc) -ForegroundColor Red; Start-Sleep 8
    }
    Add-Content (Join-Path $KayitKlasoru 'surucu-gecmisi.txt') "$(Get-Date -Format 'dd.MM.yyyy HH:mm') | $baslik | $sonuc | $not" -Encoding UTF8
}

# ---- TEMIZLIK
# Bir klasorun ust duzey ogelerinden, icinde hicbir sey 2 gundur (ve son acilistan beri) degismemis olanlari verir.
# Baglantilarin (junction) icine girilmez.
function EskiOgeler([string[]]$Klasorler) {
    $sinir = (Get-Date).AddDays(-2); $acilis = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
    if ($acilis -lt $sinir) { $sinir = $acilis }
    foreach ($k in $Klasorler | Where-Object { Test-Path -LiteralPath $_ }) {
        foreach ($oge in ([IO.DirectoryInfo]$k).GetFileSystemInfos()) {
            $boyut = 0L; $eski = $true; $yigin = New-Object Collections.Generic.Stack[object]; $yigin.Push($oge)
            while ($yigin.Count -and $eski) {
                $o = $yigin.Pop(); $eski = $o.LastWriteTime -lt $sinir -and $o.CreationTime -lt $sinir
                if ($o -is [IO.FileInfo]) { $boyut += $o.Length }
                elseif (!($o.Attributes -band [IO.FileAttributes]::ReparsePoint)) { try { foreach ($x in $o.GetFileSystemInfos()) { $yigin.Push($x) } } catch { $eski = $false } }
            }
            if ($eski) { [pscustomobject]@{ Oge = $oge; Boyut = $boyut } }
        }
    }
}
# Onarim penceresinde calisir. Kullanimda olan dosya silinemez, atlanir.
function CopTemizle([string[]]$Klasorler) {
    $silinen = 0L; $atlanan = 0
    foreach ($e in EskiOgeler $Klasorler) {
        try { if ($e.Oge -is [IO.DirectoryInfo]) { [IO.Directory]::Delete($e.Oge.FullName, $true) } else { $e.Oge.Delete() }; $silinen += $e.Boyut } catch { $atlanan++ }
    }
    Write-Host (Cevir "$([Math]::Round($silinen / 1MB)) MB silindi, $atlanan öge kullanımda olduğu için atlandı.") -ForegroundColor Green
}
function CopSonuc([string]$Ad, [string[]]$Klasorler, [int]$EnAzMB, [string]$Not) {
    $l = @(EskiOgeler $Klasorler); $mb = [Math]::Round(($l | Measure-Object Boyut -Sum).Sum / 1MB)
    if ($mb -lt $EnAzMB) { return Sonuc 'İyi' "Temizlemeye değecek birikme yok ($mb MB)." -Ad $Ad }
    Sonuc 'Orta' "$($mb.ToString('N0')) MB. $Not" ". $(Tirnak (Join-Path $PSScriptRoot 'Kontroller.ps1')); CopTemizle $(($Klasorler | ForEach-Object { Tirnak $_ }) -join ',')" -Ad $Ad
}

# ---- PROGRAMLAR. Kalinti bulma fikri BCUninstaller'dan (Apache-2.0); burada yalnizca adi birebir tutanlar aday olur.
$KaldirmaKokleri = 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall','HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall','HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Uninstall'
$KalintiDosyasi = Join-Path $KayitKlasoru 'kalintilar.json'
# Kullanici klasorunun baglanti (junction) olan ikinci adi varsa yollar gercek ada cevrilir; yoksa ayni klasor iki farkli yer sanilir.
$KullaniciBaglari = @(Get-ChildItem (Split-Path $env:USERPROFILE) -Directory -Force -ErrorAction SilentlyContinue | Where-Object { $_.LinkType -and $_.Target } | ForEach-Object { , @($_.FullName, @($_.Target)[0]) })
function YolDuzelt([string]$s) { foreach ($b in $KullaniciBaglari) { $s = [regex]::Replace($s, [regex]::Escape($b[0]) + '(?=\\|$)', $b[1].Replace('$', '$$'), 'IgnoreCase, CultureInvariant') }; $s }
function KuruluProgramlar {
    foreach ($a in Get-ChildItem -LiteralPath ($KaldirmaKokleri | ForEach-Object { "Registry::$_" }) -ErrorAction SilentlyContinue) {
        $ad = "$($a.GetValue('DisplayName'))".Trim(); $kaldir = "$($a.GetValue('UninstallString'))"
        if (!$ad -or !$kaldir -or $a.GetValue('SystemComponent') -eq 1 -or $a.GetValue('ParentKeyName')) { continue }
        [pscustomobject]@{ Anahtar = $a.Name; Ad = $ad; Yayinci = "$($a.GetValue('Publisher'))".Trim(); Surum = "$($a.GetValue('DisplayVersion'))"; Tarih = "$($a.GetValue('InstallDate'))"
            MB = [Math]::Round([double]$a.GetValue('EstimatedSize', 0) / 1024); Konum = (YolDuzelt ([Environment]::ExpandEnvironmentVariables("$($a.GetValue('InstallLocation'))").Trim('"', ' '))).TrimEnd('\'); Kaldir = YolDuzelt $kaldir; Msi = $a.GetValue('WindowsInstaller') -eq 1 }
    }
}
# "7-Zip 26.03 (x64 edition)" -> "7-zip"
function AdSade([string]$s) { (($s.ToLowerInvariant() -replace '\([^)]*\)|\[[^\]]*\]|[™®©]', ' ' -replace '\b(version|sürüm|x64|x86|64-bit|32-bit)\b|\bv?\d+(\.\d+)+\b', ' ') -replace '_', ' ' -replace '\s+', ' ').Trim(' ', '-', ',', '.') }
# Kaldirilan programin adini tasiyan klasor ve kayit defteri anahtarlari. $Digerleri: kurulu kalan programlar.
function KalintiAdaylari($p, $Digerleri) {
    $ad = AdSade $p.Ad; $yayinci = AdSade $p.Yayinci
    $adlar = @($ad; if ($yayinci.Length -gt 2 -and $ad.StartsWith("$yayinci ")) { $ad.Substring($yayinci.Length + 1) }) | Where-Object { $_.Length -gt 4 -and $_ -ne $yayinci }
    if (@($Digerleri | Where-Object { (AdSade $_.Ad) -eq $ad })) { return }
    $dolu = @($Digerleri | ForEach-Object { $_.Konum; ProgramYolu $_.Kaldir } | Where-Object { $_ })
    $yasak = 'microsoft','windows','common files','packages','temp','programs','classes','clients','policies','wow6432node','registeredapplications','default','intel','nvidia','nvidia corporation'
    # Adinda baska surum yazan klasor (PyCharm 2025.2 gibi) bu programa ait sayilmaz.
    function Uygun([string]$isim) { $a = AdSade $isim; $v = [regex]::Match($isim, '\d+(\.\d+)+').Value; if ($a -in $yasak -or ($v -and "$($p.Ad) $($p.Surum)" -notlike "*$v*")) { '' } elseif ($a -in $adlar) { 'ad' } elseif ($a.Length -gt 2 -and ($a -eq $yayinci -or $yayinci.StartsWith("$a "))) { 'yayinci' } }
    $klasorler = @(
        foreach ($k in $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData, $env:LOCALAPPDATA, "$env:LOCALAPPDATA\Programs", $env:APPDATA, "$env:USERPROFILE\AppData\LocalLow") {
            foreach ($d in Get-ChildItem -LiteralPath $k -Directory -Force -ErrorAction SilentlyContinue | Where-Object { !($_.Attributes -band [IO.FileAttributes]::ReparsePoint) }) {
                switch (Uygun $d.Name) { 'ad' { $d.FullName } 'yayinci' { Get-ChildItem -LiteralPath $d.FullName -Directory -ErrorAction SilentlyContinue | Where-Object { (Uygun $_.Name) -eq 'ad' } | ForEach-Object FullName } }
            }
        }
        # Kurulum klasoru: adinda programin adindan en az bir kelime gecmeli; gecmiyorsa paylasilan bir klasor olabilir.
        $kelime = @($ad -split '[^\w-]+|_' | Where-Object { $_.Length -gt 2 }); $yaprak = if ($p.Konum) { (AdSade (Split-Path $p.Konum -Leaf)) -split '[^\w-]+|_' }
        if (($yaprak | Where-Object { $_ -in $kelime }) -and $p.Konum -match '^[a-zA-Z]:\\[^\\]+\\[^\\]+' -and !$p.Konum.StartsWith("$env:windir\", 'OrdinalIgnoreCase') -and (AdSade (Split-Path $p.Konum -Leaf)) -notin $yasak -and $p.Konum -ne $env:USERPROFILE) { $p.Konum }
    )
    foreach ($d in $klasorler | Sort-Object -Unique) {
        if (!($dolu | Where-Object { "$_\".StartsWith("$d\", 'OrdinalIgnoreCase') })) { [pscustomobject]@{ Program = $p.Ad; Tur = 'Klasör'; Yol = $d } }
    }
    foreach ($k in 'HKEY_CURRENT_USER\Software','HKEY_LOCAL_MACHINE\SOFTWARE','HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node') {
        foreach ($d in Get-ChildItem -LiteralPath "Registry::$k" -ErrorAction SilentlyContinue) {
            $y = switch (Uygun $d.PSChildName) { 'ad' { $d.Name } 'yayinci' { Get-ChildItem -LiteralPath $d.PSPath -ErrorAction SilentlyContinue | Where-Object { (Uygun $_.PSChildName) -eq 'ad' } | ForEach-Object Name } }
            foreach ($x in $y) { [pscustomobject]@{ Program = $p.Ad; Tur = 'Kayıt'; Yol = $x } }
        }
    }
}
function Kalintilar { if (Test-Path -LiteralPath $KalintiDosyasi) { Get-Content -LiteralPath $KalintiDosyasi -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ } } }
function KlasorMB([string]$Yol) {
    $b = 0L; $y = New-Object Collections.Generic.Stack[object]; $y.Push([IO.DirectoryInfo]$Yol)
    while ($y.Count) { try { foreach ($x in $y.Pop().GetFileSystemInfos()) { if ($x -is [IO.FileInfo]) { $b += $x.Length } elseif (!($x.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $y.Push($x) } } } catch { } }
    [Math]::Round($b / 1MB)
}
function KalintiVar($k) { Test-Path -LiteralPath $(if ($k.Tur -eq 'Kayıt') { "Registry::$($k.Yol)" } else { $k.Yol }) }
# Onarim penceresinde calisir: programin kendi kaldiricisini acar, bitmesini bekler, geride kalanlari not eder.
function ProgramKaldir([string]$Anahtar) {
    $hepsi = @(KuruluProgramlar); $p = $hepsi | Where-Object Anahtar -eq $Anahtar | Select-Object -First 1
    if (!$p) { Write-Host (Cevir 'Bu program zaten kaldırılmış.'); return }
    Write-Host (Cevir "$($p.Ad) kendi kaldırma programı açılıyor. Adımları orada tamamla; bu pencere bekler.")
    $bas = (Get-Date).AddSeconds(-2); $exe = ProgramYolu $p.Kaldir; $kod = Split-Path $Anahtar -Leaf
    if ($p.Msi -and $kod -like '{*}') { $s = Start-Process msiexec.exe "/x $kod" -PassThru }
    elseif ($exe) {
        $arg = $p.Kaldir.Trim(); $arg = if ($arg[0] -eq '"') { $arg.Substring($arg.IndexOf('"', 1) + 1).Trim() } else { [Environment]::ExpandEnvironmentVariables($arg).Substring($exe.Length).Trim() }
        $o = @{ FilePath = $exe; PassThru = $true }; if ($arg) { $o.ArgumentList = $arg }; $s = Start-Process @o
    } else { $s = Start-Process cmd.exe "/c $($p.Kaldir)" -PassThru }
    # Kaldiricilarin cogu kendini gecici klasore kopyalayip oradan surer; alt islemlerin hepsi beklenir.
    $aile = New-Object Collections.Generic.HashSet[int]; [void]$aile.Add($s.Id)
    do {
        Start-Sleep 1; $canli = @(Get-CimInstance Win32_Process -Property ProcessId, ParentProcessId, CreationDate | Where-Object { $_.CreationDate -ge $bas })
        do { $n = $aile.Count; foreach ($x in $canli) { if ($aile.Contains([int]$x.ParentProcessId)) { [void]$aile.Add([int]$x.ProcessId) } } } while ($aile.Count -gt $n)
        $suren = @($canli | Where-Object { $aile.Contains([int]$_.ProcessId) })
    } while ($suren -and (Test-Path -LiteralPath "Registry::$Anahtar"))
    Start-Sleep 2
    if (Test-Path -LiteralPath "Registry::$Anahtar") { Write-Host (Cevir 'Program hâlâ kurulu görünüyor (vazgeçilmiş olabilir).') -ForegroundColor Yellow; return }
    $k = @(KalintiAdaylari $p @($hepsi | Where-Object { $_.Anahtar -ne $Anahtar }) | Where-Object { KalintiVar $_ })
    ConvertTo-Json -InputObject @(@(Kalintilar | Where-Object { $_.Yol -notin $k.Yol }) + $k) | Set-Content -LiteralPath $KalintiDosyasi -Encoding UTF8
    Write-Host (Cevir "Kaldırıldı. Geride kalan: $($k.Count) öge$(if ($k) { ' (Temizlik menüsünde listelenir)' }).") -ForegroundColor Green
}
# Klasorler Geri Donusum Kutusu'na gider, kayit defteri anahtarlarinin yedegi alinir.
function KalintiSil([string]$Program) {
    Add-Type -AssemblyName Microsoft.VisualBasic
    foreach ($k in Kalintilar | Where-Object { $_.Program -eq $Program -and (KalintiVar $_) }) {
        try {
            if ($k.Tur -eq 'Kayıt') {
                $yedek = Join-Path $KayitKlasoru ("yedek-{0:yyyyMMdd-HHmmss}-{1}.reg" -f (Get-Date), [guid]::NewGuid().ToString('N').Substring(0, 6))
                $null = reg export $k.Yol $yedek /y; if ($LASTEXITCODE) { throw 'yedek alınamadı' }
                Remove-Item -LiteralPath "Registry::$($k.Yol)" -Recurse
            } elseif ((KlasorMB $k.Yol) -gt 4000) { throw '4 GB üstü; Geri Dönüşüm Kutusu almayabilir, klasörü elle sil' }
            else { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($k.Yol, 'OnlyErrorDialogs', 'SendToRecycleBin', 'DoNothing') }
            Write-Host (Cevir "Temizlendi: $($k.Yol)") -ForegroundColor Green
        } catch { Write-Host (Cevir "Atlandı: $($k.Yol) ($($_.Exception.Message))") -ForegroundColor Yellow }
    }
}

# ---- BASLANGIC. Gorev Yoneticisi ile ayni anahtar kullanilir; kayit silinmez, yalnizca acilir veya kapatilir.
function BaslangicAyarla([string]$Anahtar, [string]$Ad, [bool]$Acik) {
    if (!(Test-Path -LiteralPath "Registry::$Anahtar")) { $null = New-Item -Path "Registry::$Anahtar" -Force }
    Set-ItemProperty -LiteralPath "Registry::$Anahtar" -Name $Ad -Type Binary -Value $(if ($Acik) { [byte[]](2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0) } else { [byte[]]@(3, 0, 0, 0) + [BitConverter]::GetBytes((Get-Date).ToFileTime()) })
    Write-Host (Cevir "$Ad $(if ($Acik) { 'açıldı' } else { 'kapatıldı' }).") -ForegroundColor Green
}
function BaslangicAcik([string]$Anahtar, [string]$Ad) { $v = Deger "Registry::$Anahtar" $Ad; !$v -or !($v[0] -band 1) }

# ---- GIZLILIK. Degerler Win11Debloat projesinden (MIT, Lisanslar.txt). Onceki degerler saklanir, geri alinabilir.
$GizlilikDosyasi = Join-Path $PSScriptRoot 'Gizlilik.json'
$GizlilikYedegi = Join-Path $KayitKlasoru 'gizlilik-yedek.json'
function GizlilikAyarlari { Get-Content -LiteralPath $GizlilikDosyasi -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ } }
function GizlilikYedekleri { if (Test-Path -LiteralPath $GizlilikYedegi) { Get-Content -LiteralPath $GizlilikYedegi -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ } } }
function GizlilikUygula([string]$Id) {
    $a = GizlilikAyarlari | Where-Object Id -eq $Id
    # Yalniz degisecek degerler yedeklenir; Vardi degilse geri alirken silinir.
    $degisen = @($a.Degerler | Where-Object { (Deger "Registry::$($_.Yol)" $_.Ad) -ne $_.Deger } | ForEach-Object { [pscustomobject]@{ Id = $Id; Yol = $_.Yol; Ad = $_.Ad; Vardi = $null -ne (Deger "Registry::$($_.Yol)" $_.Ad); Eski = [int](Deger "Registry::$($_.Yol)" $_.Ad) } })
    $onceki = @(GizlilikYedekleri)
    ConvertTo-Json -InputObject @($onceki + @($degisen | Where-Object { $d = $_; !($onceki | Where-Object { $_.Yol -eq $d.Yol -and $_.Ad -eq $d.Ad }) })) | Set-Content -LiteralPath $GizlilikYedegi -Encoding UTF8
    foreach ($d in $a.Degerler) {
        if (!(Test-Path -LiteralPath "Registry::$($d.Yol)")) { $null = New-Item -Path "Registry::$($d.Yol)" -Force }
        Set-ItemProperty -LiteralPath "Registry::$($d.Yol)" -Name $d.Ad -Value $d.Deger -Type DWord
    }
    Write-Host (Cevir "Kapatıldı: $($a.Ad). Bazıları oturum yeniden açılınca etkili olur.") -ForegroundColor Green
}
function GizlilikGeriAl([string]$Id) {
    $y = @(GizlilikYedekleri)
    foreach ($d in $y | Where-Object Id -eq $Id) {
        if (!$d.Vardi) { Remove-ItemProperty -LiteralPath "Registry::$($d.Yol)" -Name $d.Ad -ErrorAction SilentlyContinue }
        else { Set-ItemProperty -LiteralPath "Registry::$($d.Yol)" -Name $d.Ad -Value $d.Eski -Type DWord }
    }
    ConvertTo-Json -InputObject @($y | Where-Object { $_.Id -ne $Id }) | Set-Content -LiteralPath $GizlilikYedegi -Encoding UTF8
    Write-Host (Cevir 'Eski ayarlar geri kondu.') -ForegroundColor Green
}
# Arac satiri: saglik sorunu degildir, sayilara katilmaz. Dugme bos ise yalniz bilgi verir.
function Arac([string]$Derece, [string]$Ad, [string]$Bulgu, [string]$Komut = '', [string]$Dugme = '') {
    $s = Sonuc $Derece $Bulgu $(if ($Komut) { ". $(Tirnak (Join-Path $PSScriptRoot 'Kontroller.ps1')); $Komut" }) -Ad $Ad
    $s | Add-Member Dugme $Dugme; $s
}

# Havuz surerken Python 3.11 ve calisma parcalari da kaldirilamaz.
$PaylasilanDesen = 'Visual C\+\+|\.NET |Windows Desktop Runtime|Windows SDK|Software Development Kit|Update Health Tools|System CLR|XNA Framework|OpenAL|GameInput|Chipset|Management Engine|Serial IO|Realtek|Wireless Bluetooth|Compatibility Fix|vs_CoreEditorFonts|HD Audio Driver'
function ProgramSatiri($p) {
    $t = if ($p.Tarih -match '^(\d{4})(\d\d)(\d\d)$') { "$($Matches[3]).$($Matches[2]).$($Matches[1])" }
    $s = Arac 'Program' $p.Ad ((@($p.Yayinci; if ($p.Surum) { "sürüm $($p.Surum)" }; if ($p.MB -ge 1) { "$($p.MB.ToString('N0')) MB" }; if ($t) { "kurulum $t" }) | Where-Object { $_ }) -join ', ') "ProgramKaldir $(Tirnak $p.Anahtar)" 'Kaldır'
    if ((HavuzKilidiAktif) -and $p.Ad -match 'Python (3\.11|Launcher)|Visual C\+\+ v14') { $s.Komut = ''; $s.Tur = 'Kilitli'; $s.Bulgu += '. Havuz dönemi bitene kadar kilitli.' }
    $s
}

# ---- DISK ANALIZI. Yalnizca okur. Kopya aramasi program, oyun, proje ve yedek klasorlerine girmez.
$DiskKodu = @'
using System; using System.Collections.Generic; using System.IO; using System.Linq; using System.Runtime.InteropServices; using System.Security.Cryptography; using System.Threading.Tasks;
public class OSysDisk {
    [StructLayout(LayoutKind.Sequential, Pack = 4, CharSet = CharSet.Unicode)] struct Bul { public uint Oz; public long C, E, Y; public uint BU, BA, Etiket, R1; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string Ad; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 14)] public string Kisa; }
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr FindFirstFileExW(string d, int b, out Bul v, int o, IntPtr f, int ek);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool FindNextFileW(IntPtr h, out Bul v);
    [DllImport("kernel32.dll")] static extern bool FindClose(IntPtr h);
    [StructLayout(LayoutKind.Sequential, Pack = 4)] struct Bilgi { public uint Oz; public long C, E, Y; public uint Seri, BU, BA, Bag, KU, KA; }
    [DllImport("kernel32.dll")] static extern bool GetFileInformationByHandle(IntPtr h, out Bilgi b);
    public class Dosya { public string Yol; public long Boyut; public DateTime Tarih; }
    public class Klasor { public string Yol; public long Boyut; }
    public List<Klasor> Klasorler = new List<Klasor>(); public List<Dosya> Adaylar = new List<Dosya>(); public List<Dosya> Buyukler = new List<Dosya>();
    public long EsikKlasor = 1L << 30, EsikDosya = 1L << 20, EsikBuyuk = 500L << 20;
    public HashSet<string> YasakAd = new HashSet<string>(StringComparer.OrdinalIgnoreCase), YasakYol = new HashSet<string>(StringComparer.OrdinalIgnoreCase), Kisisel = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
    static readonly string[] Paket = { ".dll", ".sys", ".cab", ".cat", ".ocx", ".mui" };
    // Adi baska yeri gosteren baglantilar (junction, symlink) izlenmez; OneDrive klasorleri izlenir.
    static bool Baglanti(Bul v) { return (v.Oz & 0x400) != 0 && (v.Etiket & 0x20000000) != 0; }
    public long Gez(string yol, bool kopya, bool kok) {
        Bul v; IntPtr h = FindFirstFileExW(@"\\?\" + yol.TrimEnd('\\') + @"\*", 1, out v, 0, IntPtr.Zero, 2); if (h == new IntPtr(-1)) return 0;
        long t = 0; bool exe = false, dll = false, proje = false; var alt = new List<string>(); var dosya = new List<Dosya>(); string onek = yol.TrimEnd('\\') + "\\";
        do {
            if (v.Ad == "." || v.Ad == "..") continue;
            if ((v.Oz & 0x10) != 0) { if (!Baglanti(v)) { alt.Add(v.Ad); if (v.Ad == ".git") proje = true; } continue; }
            // Yalniz bulutta duran dosya diskte yer kaplamaz ve acilirsa iner: atlanir.
            if ((v.Oz & (0x400000 | 0x40000 | 0x1000)) != 0 || Baglanti(v)) continue;
            long b = ((long)v.BU << 32) + v.BA; t += b; string u = Path.GetExtension(v.Ad).ToLowerInvariant();
            if (u == ".exe") exe = true; else if (u == ".dll") dll = true; else if (v.Ad == "pyvenv.cfg" || v.Ad == "package.json" || u == ".sln") proje = true;
            // Kurulum paketlerinin parcalari kopya sayilmaz; .exe ve .msi ancak adinda kopya izi varsa silinmeye aday olur (Kopya kontrolu).
            if (b >= EsikDosya && Array.IndexOf(Paket, u) < 0) dosya.Add(new Dosya { Yol = onek + v.Ad, Boyut = b, Tarih = DateTime.FromFileTime(Math.Max(0, v.Y)) });
        } while (FindNextFileW(h, out v));
        FindClose(h);
        if (YasakYol.Contains(yol) || ((proje || (exe && dll)) && !kok && !Kisisel.Contains(yol))) kopya = false;
        lock (Buyukler) { foreach (var d in dosya) { if (d.Boyut >= EsikBuyuk) Buyukler.Add(d); if (kopya) Adaylar.Add(d); } }
        foreach (var a in alt) t += Gez(onek + a, kopya && a[0] != '.' && a[0] != '$' && !YasakAd.Contains(a), false);
        if (t >= EsikKlasor && !kok) lock (Klasorler) Klasorler.Add(new Klasor { Yol = yol, Boyut = t });
        return t;
    }
    public void Tara(string[] kokler, string[] kopyasiz) { Parallel.ForEach(kokler, new ParallelOptions { MaxDegreeOfParallelism = 3 }, k => Gez(k, !kopyasiz.Contains(k), true)); }
    static FileStream Ac(string y) { return new FileStream(y, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete, 1 << 16, FileOptions.SequentialScan); }
    // Kucuk dosyanin tamami, buyugun 32 noktasindan ornek okunur; tam karsilastirma silmeden once yapilir.
    static string Ozet(Dosya d, HashSet<string> gorulen) {
        try { using (var f = Ac(d.Yol)) using (var s = SHA256.Create()) {
            Bilgi b; if (GetFileInformationByHandle(f.SafeFileHandle.DangerousGetHandle(), out b) && b.Bag > 1) lock (gorulen) if (!gorulen.Add(b.Seri + ":" + b.KU + ":" + b.KA)) return null;
            if (f.Length != d.Boyut) return null; if (f.Length <= 8 << 20) return Convert.ToBase64String(s.ComputeHash(f));
            var t = new byte[1 << 16]; for (int i = 0; i < 32; i++) { f.Position = (f.Length - t.Length) / 31 * i; int n = 0, r; while (n < t.Length && (r = f.Read(t, n, t.Length - n)) > 0) n += r; s.TransformBlock(t, 0, n, null, 0); }
            s.TransformFinalBlock(t, 0, 0); return Convert.ToBase64String(s.Hash);
        } } catch { return null; }
    }
    public List<Dosya[]> Kopyalar() {
        var c = new List<Dosya[]>(); var g = new HashSet<string>();
        Parallel.ForEach(Adaylar.GroupBy(d => d.Boyut).Where(x => x.Count() > 1), new ParallelOptions { MaxDegreeOfParallelism = 2 }, x => {
            foreach (var y in x.Select(d => new { D = d, O = Ozet(d, g) }).Where(z => z.O != null).GroupBy(z => z.O).Where(z => z.Count() > 1)) lock (c) c.Add(y.Select(z => z.D).ToArray()); });
        return c;
    }
    public static bool Ayni(string a, string b) {
        using (var x = Ac(a)) using (var y = Ac(b)) { if (x.Length != y.Length) return false; var p = new byte[1 << 20]; var q = new byte[1 << 20]; int n;
            while ((n = Oku(x, p)) > 0) { if (Oku(y, q) != n) return false; for (int i = 0; i < n; i++) if (p[i] != q[i]) return false; } return true; }
    }
    static int Oku(Stream s, byte[] t) { int n = 0, r; while (n < t.Length && (r = s.Read(t, n, t.Length - n)) > 0) n += r; return n; }
}
'@
function DiskKoduYukle { if (!('OSysDisk' -as [type])) { Add-Type -TypeDefinition $DiskKodu -ReferencedAssemblies System.Core } }
# Uc disk kontrolu ayni taramayi paylasir. Cikarilabilir suruculere bakilmaz.
function DiskVerisi {
    if ($script:disk) { return $script:disk }
    DiskKoduYukle; $d = New-Object OSysDisk
    $script:suruculer = @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | Where-Object Size)
    foreach ($x in $OzelAtlanan + 'Windows','Program Files','Program Files (x86)','ProgramData','AppData','System Volume Information','Recovery','node_modules','site-packages','__pycache__','steamapps','SteamLibrary','XboxGames','Epic Games','WindowsApps','OSysDoc','uv-cache') { [void]$d.YasakAd.Add($x) }
    foreach ($p in KuruluProgramlar) { if ($p.Konum) { [void]$d.YasakYol.Add($p.Konum) } }
    foreach ($x in 'Desktop','MyDocuments','MyPictures','MyMusic','MyVideos','UserProfile') { [void]$d.Kisisel.Add([Environment]::GetFolderPath($x)) }; [void]$d.Kisisel.Add("$env:USERPROFILE\Downloads")
    $yedek = @($script:suruculer | Where-Object { [regex]::IsMatch("$($_.VolumeName)", 'back.?up|yedek|image', 'IgnoreCase, CultureInvariant') } | ForEach-Object DeviceID)
    $d.Tara([string[]]@($script:suruculer.DeviceID), [string[]]$yedek)
    $script:disk = $d; $d
}
function Boy([double]$b) { if ($b -ge 1GB) { "$(($b / 1GB).ToString('N1')) GB" } else { "$(($b / 1MB).ToString('N0')) MB" } }
function DiskSatiri([string]$Tur, [string]$Yol, [string]$Bulgu, [double]$Oran, [string]$Komut) {
    $s = Sonuc $Tur $Bulgu $Komut 'Aç' -Ad $Yol; $s | Add-Member Oran $Oran; $s
}
# Silinecek dosya Geri Donusum Kutusu'na sigmiyorsa Windows onu kalici siler; boyle dosya atlanir.
function KutuyaSigar([string]$Yol) {
    $k = (Get-CimInstance Win32_Volume -Filter "DriveLetter='$($Yol.Substring(0, 2))'").DeviceID -replace '^.*(\{[^}]+\}).*$', '$1'
    $a = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\BitBucket\Volume\$k"; $en = Deger $a MaxCapacity
    if ((Deger $a NukeOnDelete) -eq 1 -or !$en) { return $false }
    [IO.FileInfo]::new($Yol).Length / 1MB -lt $en
}
function KopyaSil([string]$Yol, [string]$Kalan) {
    DiskKoduYukle; Add-Type -AssemblyName Microsoft.VisualBasic
    try {
        if (!(Test-Path -LiteralPath $Yol) -or !(Test-Path -LiteralPath $Kalan)) { throw 'dosyalardan biri artık yok' }
        if ($Yol -eq $Kalan -or ![OSysDisk]::Ayni($Yol, $Kalan)) { throw 'dosyalar birebir aynı değil' }
        if (!(KutuyaSigar $Yol)) { throw 'Geri Dönüşüm Kutusu''na sığmıyor, kalıcı silinirdi' }
        [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($Yol, 'OnlyErrorDialogs', 'SendToRecycleBin', 'DoNothing')
        Write-Host (Cevir "Geri Dönüşüm Kutusu'na gönderildi: $Yol") -ForegroundColor Green
    } catch { Write-Host (Cevir "Atlandı: $Yol ($($_.Exception.Message))") -ForegroundColor Yellow }
}
# Hangi kopya kalsin: gizli olmayan, adinda "kopya" yazmayan, Indirilenler veya masaustunde olmayan, eski ve kisa yollu olan.
function Gizli([string]$Yol) { try { [IO.File]::GetAttributes($Yol).HasFlag([IO.FileAttributes]::Hidden) } catch { $false } }
function KopyaPuani($d) {
    $p = 0; if ([regex]::IsMatch([IO.Path]::GetFileNameWithoutExtension($d.Yol), '\(\d+\)$|kopya|copy', 'IgnoreCase, CultureInvariant')) { $p += 4 }
    if ($d.Yol -like '*\Downloads\*' -or $d.Yol -like '*\Desktop\*' -or $d.Yol -like '*\Temp\*') { $p += 2 }
    if (Gizli $d.Yol) { $p += 8 }
    $p
}

$Kontroller = $OzelKontroller + @(
# ---------------------------------------------------------------- SURUCULER
@{ Id='Aygit'; Kategori='Sürücüler ve Donanım'; Ad='Aygıt sürücüleri'; Tara={
    $hatali = @(Get-CimInstance Win32_PnPEntity -Filter 'ConfigManagerErrorCode<>0' | Where-Object ConfigManagerErrorCode -ne 45)
    if (!$hatali) { return Sonuc 'İyi' 'Tüm aygıtlar sorunsuz çalışıyor.' }
    foreach ($a in $hatali) {
        $id = Tirnak $a.DeviceID; $kod = $a.ConfigManagerErrorCode
        switch ($kod) {
            22 { Sonuc 'Orta' 'Aygıt devre dışı bırakılmış. Bilerek kapattıysan dokunma.' "pnputil /enable-device $id" -Ad $a.Name }
            28 { Sonuc 'Kötü' 'Sürücüsü yüklü değil (kod 28).' 'Start-Process ms-settings:windowsupdate-optionalupdates' 'Aç' $a.Name }
            default { Sonuc 'Kötü' "Aygıt hata veriyor (kod $kod)." "pnputil /restart-device $id; pnputil /scan-devices" -Ad $a.Name -Toplu }
        }
    } } }
@{ Id='Imza'; Kategori='Sürücüler ve Donanım'; Ad='Sürücü imzaları'; Tara={
    $s = @(Get-CimInstance Win32_PnPSignedDriver | Where-Object DriverVersion)
    $yok = @($s | Where-Object { $_.IsSigned -eq $false })
    if (!$yok) { return Sonuc 'İyi' "$($s.Count) sürücünün tamamı imzalı." }
    Sonuc 'Orta' "$($yok.Count) imzasız sürücü: $(($yok.DeviceName | Select-Object -Unique -First 5) -join ', ')" 'Start-Process devmgmt.msc' 'Aç' } }
@{ Id='Ekran'; Kategori='Sürücüler ve Donanım'; Ad='Ekran sürücüsü çökmeleri'; Tara={
    $b = (Get-Date).AddDays(-7)
    $n = @(Olaylar System Display 4101 $b).Count
    foreach ($p in 'nvlddmkm','amdkmdag','amdwddmg','igfx') { $n += @(Olaylar System $p @() $b | Where-Object Level -in 1,2).Count }
    if (!$n) { return Sonuc 'İyi' 'Son 7 günde ekran sürücüsü hatası yok.' }
    Sonuc $(if ($n -ge 5) {'Kötü'} else {'Orta'}) "Son 7 günde $n ekran sürücüsü hatası.$(if (!(HavuzKilidiAktif)) { ' Sürerse üreticinin güncel sürücüsünü kur.' })" 'Start-Process devmgmt.msc' 'Aç' } }
@{ Id='Whea'; Kategori='Sürücüler ve Donanım'; Ad='İşlemci / RAM donanım hataları'; Tara={
    $o = @(Olaylar System 'Microsoft-Windows-WHEA-Logger' @() (Get-Date).AddDays(-30) | Where-Object Level -in 1,2,3)
    if (!$o) { return Sonuc 'İyi' 'Son 30 günde donanım hatası kaydı yok.' }
    $agir = @($o | Where-Object Level -in 1,2).Count
    Sonuc $(if ($agir) {'Kötü'} else {'Orta'}) "Son 30 günde $($o.Count) donanım hatası ($agir ciddi). Yazılımla onarılamaz; bellek testi yap." 'Start-Process mdsched.exe' 'Aç' } }

@{ Id='SurucuGuncel'; Kategori='Sürücü Güncellemeleri'; Ad='Sürücü sürümleri'; Tara={
    $l = @(SurucuKatalogu "IsInstalled=0 and Type='Driver'" | Where-Object { !$_.IsHidden })
    if (!$l) { return Sonuc 'İyi' 'Microsoft sürücü kataloğunda daha yeni sürüm yok.' }
    foreach ($u in $l) {
        $eski = @(AygitSurucusu $u.DriverHardwareID)[0]
        $ad = if ($eski.DeviceName) { $eski.DeviceName } else { $u.DriverModel }
        $yeni = if ($u.Title -match '\(([\d.]+)\)\s*$') { $Matches[1] } else { "$($u.DriverVerDate.ToString('dd.MM.yyyy')) tarihli" }
        $uretici = if ($u.DriverHardwareID -match 'VEN_10DE') { 'NVIDIA' } else { $u.DriverProvider }
        $bulgu = "Yeni sürüm var: $yeni$(if ($eski.DriverVersion) { " (şu an $($eski.DriverVersion))" }). $uretici, $([Math]::Max(1, [Math]::Round($u.MaxDownloadSize / 1MB))) MB."
        if ($u.DriverClass -eq 'Firmware') { Sonuc 'Orta' "$bulgu Bu bir aygıt yazılımı (BIOS gibi); üreticinin kendi aracıyla güncelle." -Ad $ad }
        else { Sonuc 'Orta' $bulgu ". $(Tirnak (Join-Path $PSScriptRoot 'Kontroller.ps1')); SurucuKur '$($u.Identity.UpdateID)'" -Ad $ad }
    } } }
# ---------------------------------------------------------------- DEPOLAMA
@{ Id='DiskSaglik'; Kategori='Disk ve Depolama'; Ad='Disk sağlığı'; Tara={
    $d = @(Get-PhysicalDisk); $kotu = @($d | Where-Object HealthStatus -ne 'Healthy')
    if (!$d) { return Sonuc 'Bilinmiyor' 'Disk listesi okunamadı.' }
    if (!$kotu) { return Sonuc 'İyi' "$($d.Count) disk sağlıklı görünüyor." }
    foreach ($x in $kotu) { Sonuc $(if ("$($x.HealthStatus)" -eq 'Unhealthy') {'Kötü'} else {'Orta'}) "Durum: $($x.HealthStatus) / $($x.OperationalStatus). Hemen yedek al; komutla onarılamaz." -Ad $x.FriendlyName } } }
@{ Id='DiskAsinma'; Kategori='Disk ve Depolama'; Ad='SSD aşınması, sıcaklık, okuma hataları'; Yonetici=$true; Tara={
    $sorun = 0; $d = @(Get-PhysicalDisk)
    if (!$d) { return Sonuc 'Bilinmiyor' 'Disk listesi okunamadı.' }
    foreach ($x in $d) {
        $r = $x | Get-StorageReliabilityCounter -ErrorAction SilentlyContinue
        if (!$r) { continue }
        $m = @(); $agir = $false
        if ($r.Wear -ge 80) { $m += "aşınma %$($r.Wear)"; $agir = $r.Wear -ge 95 }
        if ($r.Temperature -ge 70) { $m += "sıcaklık $($r.Temperature)°C" }
        if ($r.ReadErrorsUncorrected -gt 0) { $m += "$($r.ReadErrorsUncorrected) düzeltilemeyen okuma hatası"; $agir = $true }
        if ($m) { $sorun++; Sonuc $(if ($agir) {'Kötü'} else {'Orta'}) "$($m -join ', '). Yedek al; komutla onarılamaz." -Ad $x.FriendlyName }
    }
    if (!$sorun) { Sonuc 'İyi' 'Disklerin bildirdiği değerlerde sorun yok.' } } }
@{ Id='BosAlan'; Kategori='Disk ve Depolama'; Ad='Boş disk alanı'; Tara={
    $sorun = 0; $v = @(Get-Volume | Where-Object { $_.DriveType -eq 'Fixed' -and $_.DriveLetter -and $_.Size })
    if (!$v) { return Sonuc 'Bilinmiyor' 'Disk listesi okunamadı.' }
    foreach ($x in $v) {
        $gb = $x.SizeRemaining / 1GB; $y = 100 * $x.SizeRemaining / $x.Size
        $derece = if ($y -lt 5 -or $gb -lt 5) {'Kötü'} elseif ($y -lt 10 -or $gb -lt 15) {'Orta'}
        if ($derece) { $sorun++; Sonuc $derece ('{0:N0} GB boş (%{1:N0}).' -f $gb, $y) 'Start-Process ms-settings:storagesense' 'Aç' "$($x.DriveLetter): sürücüsü" }
    }
    if (!$sorun) { Sonuc 'İyi' "$($v.Count) sürücünün hepsinde yeterli boş alan var." } } }
@{ Id='DosyaSistemi'; Kategori='Disk ve Depolama'; Ad='Dosya sistemi'; Tara={
    $kirli = @(Get-CimInstance Win32_Volume | Where-Object { $_.DriveLetter -and $_.DirtyBitSet } | ForEach-Object { $_.DriveLetter.TrimEnd(':') })
    $bozuk = @(Get-Volume | Where-Object { $_.DriveLetter -and $_.FileSystem -and "$($_.HealthStatus)" -ne 'Healthy' } | ForEach-Object { "$($_.DriveLetter)" })
    $hepsi = @($kirli + $bozuk | Select-Object -Unique)
    if (!$hepsi) { return Sonuc 'İyi' 'Hiçbir sürücü hatalı olarak işaretlenmemiş.' }
    foreach ($h in $hepsi) { Sonuc 'Kötü' 'Dosya sistemi hatalı işaretli. Sistem sürücüsünde yeniden başlatma isteyebilir.' "chkdsk ${h}: /f" -Ad "${h}: sürücüsü" } } }
@{ Id='DiskOlay'; Kategori='Disk ve Depolama'; Ad='Disk okuma/yazma hataları'; Tara={
    $b = (Get-Date).AddDays(-30)
    $agir = @(Olaylar System disk 7 $b).Count + @(Olaylar System 'Microsoft-Windows-Ntfs' 55 $b).Count + @(Olaylar System Ntfs 55 $b).Count
    $hafif = @(Olaylar System disk 11,51,153 $b).Count + @(Olaylar System storahci 129 $b).Count + @(Olaylar System stornvme 11,129 $b).Count
    if (!$agir -and !$hafif) { return Sonuc 'İyi' 'Son 30 günde disk hatası kaydı yok.' }
    $no = @(Olaylar System disk @(7,11,51,153) $b | ForEach-Object { if ("$($_.Properties[0].Value)" -match 'Harddisk(\d+)') { [int]$Matches[1] } } | Select-Object -Unique)
    $hangi = @(foreach ($n in $no) { "Disk $n (şu an: $((Get-Disk -Number $n -ErrorAction SilentlyContinue).FriendlyName))." }) -join ' '
    Sonuc $(if ($agir) {'Kötü'} else {'Orta'}) "Son 30 günde $agir ciddi, $hafif geçici disk hatası. $hangi Yedek al, bağlantıyı kontrol et." 'Start-Process eventvwr.msc' 'Aç' } }
@{ Id='Trim'; Kategori='Disk ve Depolama'; Ad='SSD TRIM'; Tara={
    if ((Deger 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' 'DisableDeleteNotification') -eq 1) {
        Sonuc 'Orta' 'TRIM kapalı; SSD zamanla yavaşlar.' 'fsutil behavior set DisableDeleteNotify 0' -Toplu
    } else { Sonuc 'İyi' 'TRIM açık.' } } }
@{ Id='DerinDisk'; Kategori='Disk ve Depolama'; Ad='C: çevrimiçi dosya sistemi taraması'; Yonetici=$true; Derin=$true; Tara={
    $r = "$(Repair-Volume -DriveLetter $env:SystemDrive[0] -Scan)"
    if ($r -eq 'NoErrorsFound') { Sonuc 'İyi' 'Tarama hata bulmadı.' }
    else { Sonuc 'Kötü' "Tarama sonucu: $r. Onarım yeniden başlatma isteyebilir." "chkdsk $env:SystemDrive /spotfix" } } }

# ---------------------------------------------------------------- SISTEM DOSYALARI
@{ Id='Dism'; Kategori='Sistem Dosyaları'; Ad='Windows bileşen deposu'; Yonetici=$true; Tara={
    $h = "$((Repair-WindowsImage -Online -CheckHealth).ImageHealthState)"
    if ($h -eq 'Healthy') { Sonuc 'İyi' 'Bozulma kaydı yok (ayrıntılısı derin taramada).' }
    else { Sonuc 'Kötü' "Bileşen deposu durumu: $h" $DismKomutu -Toplu } } }
@{ Id='DerinDism'; Kategori='Sistem Dosyaları'; Ad='Bileşen deposu (ayrıntılı)'; Yonetici=$true; Derin=$true; Tara={
    $h = "$((Repair-WindowsImage -Online -ScanHealth).ImageHealthState)"
    if ($h -eq 'Healthy') { Sonuc 'İyi' 'Ayrıntılı taramada bozulma bulunmadı.' }
    else { Sonuc 'Kötü' "Bileşen deposu durumu: $h" $DismKomutu -Toplu } } }
@{ Id='DerinSfc'; Kategori='Sistem Dosyaları'; Ad='Korunan sistem dosyaları (SFC)'; Yonetici=$true; Derin=$true; Tara={
    $bas = Get-Date; SfcYorumla ((& sfc.exe /verifyonly) -join ' ') $bas } }
@{ Id='WinRE'; Kategori='Sistem Dosyaları'; Ad='Kurtarma ortamı (WinRE)'; Yonetici=$true; Tara={
    # Metin dile gore degisir; ortam aciksa konum satirinda aygit yolu bulunur.
    if (((& reagentc.exe /info) -join ' ') -match 'GLOBALROOT') { Sonuc 'İyi' 'Kurtarma ortamı açık.' }
    else { Sonuc 'Orta' 'Kurtarma ortamı kapalı; Windows açılmazsa onarım ekranı gelmez.' 'reagentc /enable' -Toplu } } }
@{ Id='GeriYukleme'; Kategori='Sistem Dosyaları'; Ad='Sistem geri yükleme'; Yonetici=$true; Tara={
    if ((Deger 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' 'RPSessionInterval') -ne 1) {
        return Sonuc 'Orta' 'Sistem koruması kapalı; onarımlar geri alınamaz. Önce bunu aç.' "Enable-ComputerRestore -Drive '$env:SystemDrive\'" -Toplu }
    Sonuc 'İyi' "Açık; $(@(Get-ComputerRestorePoint).Count) geri yükleme noktası var." } }
@{ Id='Wmi'; Kategori='Sistem Dosyaları'; Ad='WMI deposu'; Yonetici=$true; Tara={
    $c = (& winmgmt.exe /verifyrepository) -join ' '
    if ($c -match 'not consistent|inconsistent|tutarsız|tutarlı değil') { Sonuc 'Kötü' 'WMI deposu tutarsız.' 'winmgmt /salvagerepository' }
    elseif ($c -match 'consistent|tutarlı') { Sonuc 'İyi' 'WMI deposu tutarlı.' }
    else {
        # Diger dillerde yanit, winmgmt.exe'nin kendi metin tablosuyla karsilastirilir (207 tutarli, 208 tutarsiz).
        $m = Add-Type -PassThru -Namespace OSysDoc -Name Metin -MemberDefinition '[DllImport("kernel32", CharSet = CharSet.Unicode)] public static extern IntPtr LoadLibraryEx(string dosya, IntPtr bos, uint bayrak); [DllImport("user32", CharSet = CharSet.Unicode)] public static extern int LoadString(IntPtr modul, uint no, System.Text.StringBuilder metin, int boy);'
        $modul = $m::LoadLibraryEx("$env:windir\System32\wbem\winmgmt.exe", [IntPtr]::Zero, 2)
        $metin = @(foreach ($no in 207, 208) { $s = New-Object Text.StringBuilder 500; $null = $m::LoadString($modul, $no, $s, 500); "$s".Trim() })
        if ($metin[0] -and $c.Trim() -eq $metin[0]) { Sonuc 'İyi' 'WMI deposu tutarlı.' }
        elseif ($metin[1] -and $c.Trim() -eq $metin[1]) { Sonuc 'Kötü' 'WMI deposu tutarsız.' 'winmgmt /salvagerepository' }
        else { Sonuc 'Bilinmiyor' "Yorumlanamayan yanıt: $c" } } } }
@{ Id='Appx'; Kategori='Sistem Dosyaları'; Ad='Windows uygulamaları (Store)'; Tara={
    $k = @(Get-AppxPackage | Where-Object { "$($_.Status)" -ne 'Ok' })
    if (!$k) { return Sonuc 'İyi' 'Tüm uygulama paketleri sağlam.' }
    foreach ($p in $k) { Sonuc 'Orta' "Paket durumu: $($p.Status)" "Get-AppxPackage $(Tirnak $p.Name) | ForEach-Object { Add-AppxPackage -DisableDevelopmentMode -Register (Join-Path `$_.InstallLocation 'AppxManifest.xml') }" -Ad $p.Name -Toplu } } }
@{ Id='Lisans'; Kategori='Sistem Dosyaları'; Ad='Windows etkinleştirme'; Tara={
    # Lisans servisi yeni uyanirken bos veya gecici durum donebilir; "etkin degil" demeden once yeniden sor.
    foreach ($deneme in 1..3) {
        $l = @(Get-CimInstance SoftwareLicensingProduct -Filter "ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f' AND PartialProductKey IS NOT NULL")
        if ($l.LicenseStatus -contains 1) { return Sonuc 'İyi' 'Windows etkin.' }
        if ($deneme -lt 3) { Start-Sleep 2 }
    }
    if (!$l) { Sonuc 'Bilinmiyor' 'Etkinleştirme durumu okunamadı.' 'Start-Process ms-settings:activation' 'Aç' }
    else { Sonuc 'Orta' 'Windows etkinleştirilmemiş.' 'Start-Process ms-settings:activation' 'Aç' } } }

# ---------------------------------------------------------------- KAYIT DEFTERI
@{ Id='RegKurtarma'; Kategori='Kayıt Defteri'; Ad='Kayıt defteri bozulmaları'; Tara={
    $o = @(Olaylar System 'Microsoft-Windows-Kernel-General' 5 (SonOnarimdanBeri RegKurtarma 30))
    if (!$o) { return Sonuc 'İyi' 'Son 30 günde bozulma kaydı yok.' }
    Sonuc 'Orta' "$($o.Count) kez bozuk kayıt defteri dosyası Windows tarafından kurtarılmış. Diski de kontrol et." $DismKomutu -Toplu } }
@{ Id='RegAcilis'; Kategori='Kayıt Defteri'; Ad='Oturum açma ayarları'; Tara={
    $y = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'; $sorun = 0
    $s = Deger $y Shell
    if ("$s".Trim() -ne 'explorer.exe') { $sorun++; Sonuc 'Kötü' "Shell değeri beklenenden farklı: '$s'. Zararlı yazılım belirtisi olabilir." "Set-ItemProperty '$y' Shell 'explorer.exe'" -Ad 'Winlogon Shell' }
    $u = Deger $y Userinit
    if ([Environment]::ExpandEnvironmentVariables("$u").Trim().TrimEnd(',') -ne "$env:windir\system32\userinit.exe") { $sorun++; Sonuc 'Kötü' "Userinit değeri beklenenden farklı: '$u'. Zararlı yazılım belirtisi olabilir." "Set-ItemProperty '$y' Userinit '$env:windir\system32\userinit.exe,'" -Ad 'Winlogon Userinit' }
    if (!$sorun) { Sonuc 'İyi' 'Shell ve Userinit değerleri doğru.' } } }
@{ Id='RegExe'; Kategori='Kayıt Defteri'; Ad='.exe dosya ilişkisi'; Tara={
    $a = Deger 'HKLM:\SOFTWARE\Classes\.exe' ''; $k = Deger 'HKLM:\SOFTWARE\Classes\exefile\shell\open\command' ''
    if ($a -eq 'exefile' -and $k -eq '"%1" %*') { Sonuc 'İyi' 'Programlar doğru şekilde açılıyor.' }
    else { Sonuc 'Kötü' 'Program açma ilişkisi bozulmuş.' "Set-Item 'HKLM:\SOFTWARE\Classes\.exe' 'exefile'; Set-Item 'HKLM:\SOFTWARE\Classes\exefile\shell\open\command' '`"%1`" %*'" } } }
@{ Id='RegKisit'; Kategori='Kayıt Defteri'; Ad='Engellenmiş sistem araçları'; Tara={
    $sorun = 0
    # DisableRegistryTools basta: acikken digerlerinin yedegi (reg export) alinamaz.
    foreach ($p in @(@('System','DisableRegistryTools'), @('System','DisableTaskMgr'), @('Explorer','NoControlPanel'))) {
        foreach ($kok in 'HKEY_CURRENT_USER','HKEY_LOCAL_MACHINE') {
            $y = "$kok\Software\Microsoft\Windows\CurrentVersion\Policies\$($p[0])"
            if (Deger "Registry::$y" $p[1]) { $sorun++; Sonuc 'Orta' "$($p[1]) ayarı açık ($kok). Bilerek yapmadıysan kaldır." (SilmeKomutu $y $p[1]) -Ad $p[1] }
        }
    }
    foreach ($e in 'taskmgr','regedit','sethc','utilman','msconfig','cmd') {
        $y = "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\$e.exe"
        $v = Deger "Registry::$y" Debugger
        if ($v) { $sorun++; Sonuc 'Kötü' "$e.exe yerine başka program açılıyor: $v" (SilmeKomutu $y Debugger) -Ad "$e.exe yönlendirmesi" }
    }
    if (!$sorun) { Sonuc 'İyi' 'Görev Yöneticisi, regedit ve benzerleri engellenmemiş.' } } }
@{ Id='RegBaslangic'; Kategori='Kayıt Defteri'; Ad='Başlangıç kayıtları'; Tara={
    $sorun = 0; $n = 0
    foreach ($y in 'HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Run','HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Run','HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run') {
        $k = Get-Item -LiteralPath "Registry::$y" -ErrorAction SilentlyContinue
        if (!$k) { continue }
        foreach ($ad in $k.GetValueNames() | Where-Object { $_ }) {
            $n++; $exe = ProgramYolu $k.GetValue($ad)
            # Surucu takili degilse program silinmis sayilmaz.
            if ($exe -and (Test-Path -LiteralPath $exe.Substring(0, 3)) -and !(Test-Path -LiteralPath $exe)) {
                $sorun++; Sonuc 'Orta' "Silinmiş programı açmaya çalışıyor: $exe" (SilmeKomutu $y $ad) -Ad "Başlangıç: $ad" -Toplu
            }
        }
    }
    if (!$sorun) { Sonuc 'İyi' "$n başlangıç kaydında kırık yol yok." } } }
@{ Id='RegPath'; Kategori='Kayıt Defteri'; Ad='Sistem PATH değişkeni'; Tara={
    $p = Deger 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment' Path
    $l = [Environment]::ExpandEnvironmentVariables("$p") -split ';' | ForEach-Object { $_.Trim().TrimEnd('\') }
    if ($l -contains "$env:windir\system32") { Sonuc 'İyi' 'System32 PATH içinde.' }
    else { Sonuc 'Kötü' 'System32 PATH içinde değil; komutlar bulunamaz.' '$k = Get-Item ''HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment''; $v = $k.GetValue(''Path'', '''', ''DoNotExpandEnvironmentNames''); Set-ItemProperty $k.PSPath Path "%SystemRoot%\system32;%SystemRoot%;$v" -Type ExpandString' } } }

# ---------------------------------------------------------------- TEMIZLIK
@{ Id='Cop'; Kategori='Temizlik ve Arka Plan'; Ad='Gereksiz dosyalar'; Tara={
    CopSonuc 'Geçici dosyalar' @($env:TEMP, "$env:windir\Temp", "$env:LOCALAPPDATA\CrashDumps", "$env:ProgramData\Microsoft\Windows\WER\ReportArchive", "$env:ProgramData\Microsoft\Windows\WER\ReportQueue") 100 'En az iki gündür dokunulmamış geçici dosyalar ve eski hata raporları. Silinen geri gelmez.'
    if (Test-Path "$env:LOCALAPPDATA\NVIDIA\DXCache") { CopSonuc 'NVIDIA gölge önbelleği' @("$env:LOCALAPPDATA\NVIDIA\DXCache") 1000 'Oyunların hızlandırma dosyaları; silinirse oyunlar ilk açılışta yeniden oluşturur.' } } }
@{ Id='RegArtik'; Kategori='Temizlik ve Arka Plan'; Ad='Kayıt defteri artıkları'; Tara={
    $n = 0; $sorun = 0
    foreach ($y in 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion','HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion','HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion') {
        foreach ($tur in 'Uninstall','App Paths') {
            foreach ($a in Get-ChildItem -LiteralPath "Registry::$y\$tur" -ErrorAction SilentlyContinue) {
                $n++; $konum = [Environment]::ExpandEnvironmentVariables("$($a.GetValue('InstallLocation'))").Trim('"')
                $exe = if ($tur -eq 'Uninstall') { ProgramYolu "$($a.GetValue('UninstallString'))" } else { ProgramYolu "`"$("$($a.GetValue(''))".Trim('"'))`"" }
                # Surucu takili degilse ya da program klasoru duruyorsa artik sayilmaz; Windows'un kendi kayitlarina dokunulmaz.
                if (!$exe -or $exe.StartsWith("$env:windir\", 'OrdinalIgnoreCase') -or !(Test-Path -LiteralPath $exe.Substring(0, 3)) -or (Test-Path -LiteralPath $exe) -or ($konum -and (Test-Path -LiteralPath $konum))) { continue }
                $ad = if ($a.GetValue('DisplayName')) { $a.GetValue('DisplayName') } else { $a.PSChildName }
                $yedek = Join-Path $KayitKlasoru ("yedek-{0:yyyyMMdd-HHmmss}-{1}.reg" -f (Get-Date), [guid]::NewGuid().ToString('N').Substring(0, 6))
                $sorun++; Sonuc 'Orta' "Program silinmiş, kaydı kalmış: $exe. Önce yedeği alınır." "reg export $(Tirnak $a.Name) $(Tirnak $yedek) /y; if (`$LASTEXITCODE -eq 0) { Remove-Item -LiteralPath $(Tirnak "Registry::$($a.Name)") -Recurse }" -Ad "Artık kayıt: $ad"
            }
        }
    }
    if (!$sorun) { Sonuc 'İyi' "$n program kaydında silinmiş programdan kalan yok." } } }
@{ Id='ArkaPlan'; Kategori='Temizlik ve Arka Plan'; Ad='Kendiliğinden çalışan programlar'; Tara={
    # Kullanicinin istegi: bu iki program yalnizca elle acilinca calissin, kapatilinca kapansin.
    $sorun = 0
    $g = @(Get-ScheduledTask | Where-Object { $_.State -ne 'Disabled' -and "$($_.Actions.Execute)" -like '*\Driver Booster\*' -and $_.Triggers })
    if ($g) { $sorun++; Sonuc 'Orta' "Windows açılınca kendiliğinden başlıyor ($($g.Count) zamanlanmış görev). Programın kendisi elle açılmaya devam eder." (($g | ForEach-Object { "Disable-ScheduledTask -TaskName $(Tirnak $_.TaskName) -TaskPath $(Tirnak $_.TaskPath)" }) -join '; ') -Ad 'Driver Booster: otomatik başlama' }
    $s = 'HKLM:\SYSTEM\CurrentControlSet\Services\CoworkVMService'
    if ((Deger $s Start) -eq 2) { $sorun++; Sonuc 'Orta' 'Claude servisi Windows ile başlıyor. Onarım "gerektiğinde başlat" yapar; Claude güncellenince geri dönebilir.' "Set-ItemProperty '$s' Start 3 -Type DWord" -Ad 'Claude: otomatik başlama' }
    foreach ($p in @(@('Driver Booster', '*\Driver Booster\*', ''), @('Claude', '*\WindowsApps\Claude_*', 'Stop-Service CoworkVMService -ErrorAction SilentlyContinue; '))) {
        $l = @(Get-Process | Where-Object { $_.Path -like $p[1] -and $_.Name -ne 'chrome-native-host' })
        if ($l -and !($l | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero })) {
            $sorun++; Sonuc 'Orta' "Penceresi kapalı ama $($l.Count) işlemi çalışıyor. Arka planda iş yaptırıyorsan kapatma." "$($p[2])Get-Process | Where-Object { `$_.Path -like '$($p[1])' -and `$_.Name -ne 'chrome-native-host' } | Stop-Process -Force" -Ad "$($p[0]): arka planda açık"
        }
    }
    if (!$sorun) { Sonuc 'İyi' 'Driver Booster ve Claude yalnızca sen açınca çalışıyor.' } } }

# ---------------------------------------------------------------- ARACLAR (saglik derecesi almaz)
@{ Id='Kalinti'; Kategori='Temizlik ve Arka Plan'; Ad='Kaldırılan programların kalıntıları'; Tara={
    $kurulu = @(KuruluProgramlar | ForEach-Object Ad)
    $g = @(Kalintilar | Where-Object { $_.Program -notin $kurulu -and (KalintiVar $_) } | Group-Object Program)
    if (!$g) { return Sonuc 'İyi' 'Bu programla kaldırdıklarından geriye kalan yok.' }
    foreach ($x in $g) { Sonuc 'Orta' "Geride kalan: $(($x.Group | ForEach-Object { if ($_.Tur -eq 'Klasör') { "$($_.Yol) ($((KlasorMB $_.Yol).ToString('N0')) MB)" } else { $_.Yol } }) -join ', '). İçinde ayarların veya oyun kayıtların olabilir. Klasörler Geri Dönüşüm Kutusu'na gider." ". $(Tirnak (Join-Path $PSScriptRoot 'Kontroller.ps1')); KalintiSil $(Tirnak $x.Name)" -Ad "Kalıntı: $($x.Name)" } } }
@{ Id='Programlar'; Kategori='Programlar'; Ad='Kurulu programlar'; Arac=$true; Tara={
    foreach ($p in KuruluProgramlar | Where-Object { $_.Ad -notmatch $PaylasilanDesen } | Sort-Object Ad) { ProgramSatiri $p } } }
@{ Id='Magaza'; Kategori='Programlar: Microsoft Store uygulamaları'; Ad='Store uygulamaları'; Arac=$true; Tara={
    $paket = @{}; foreach ($x in Get-AppxPackage | Where-Object { !$_.IsFramework -and !$_.NonRemovable -and $_.Name -ne 'Microsoft.WindowsStore' }) { $paket[$x.PackageFamilyName] = $x }
    foreach ($u in Get-StartApps | Where-Object { $_.AppID -like '*!*' } | Sort-Object Name) {
        $x = $paket[$u.AppID.Split('!')[0]]
        if ($x) { $paket.Remove($x.PackageFamilyName); Arac 'Uygulama' $u.Name "$($x.Name), sürüm $($x.Version). Store'dan yeniden kurulabilir." "Get-AppxPackage -Name $(Tirnak $x.Name) | Remove-AppxPackage" 'Kaldır' }
    } } }
@{ Id='Parcalar'; Kategori='Programlar: Paylaşılan parçalar (başka programlar kullanıyor, kaldırma)'; Ad='Paylaşılan parçalar'; Arac=$true; Tara={
    foreach ($p in KuruluProgramlar | Where-Object { $_.Ad -match $PaylasilanDesen } | Sort-Object Ad) { ProgramSatiri $p } } }
@{ Id='Baslangic'; Kategori='Başlangıç'; Ad='Windows ile açılanlar'; Arac=$true; Tara={
    function Satir([bool]$Acik, [string]$Ad, [string]$Bulgu, [string]$Kapat, [string]$Etkin) { if ($Bulgu -match 'Trend Micro|TinyWall|SecurityHealth') { $Bulgu = "Güvenlik programı, açık kalsın. $Bulgu" }; if ($Acik) { Arac 'Açık' $Ad $Bulgu $Kapat 'Kapat' } else { Arac 'Kapalı' $Ad $Bulgu $Etkin 'Etkinleştir' } }
    $onay = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved'
    foreach ($y in @('HKEY_CURRENT_USER','Software\Microsoft\Windows\CurrentVersion\Run','Run'), @('HKEY_LOCAL_MACHINE','SOFTWARE\Microsoft\Windows\CurrentVersion\Run','Run'), @('HKEY_LOCAL_MACHINE','SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run','Run32')) {
        $k = Get-Item -LiteralPath "Registry::$($y[0])\$($y[1])" -ErrorAction SilentlyContinue; $o = "$($y[0])\$onay\$($y[2])"
        foreach ($ad in $k.Property | Where-Object { $_ -and $_ -ne '(default)' }) { Satir (BaslangicAcik $o $ad) $ad "$($k.GetValue($ad))" "BaslangicAyarla $(Tirnak $o) $(Tirnak $ad) `$false" "BaslangicAyarla $(Tirnak $o) $(Tirnak $ad) `$true" }
    }
    foreach ($y in @('HKEY_CURRENT_USER','Startup'), @('HKEY_LOCAL_MACHINE','CommonStartup')) {
        $o = "$($y[0])\$onay\StartupFolder"
        foreach ($d in Get-ChildItem -LiteralPath ([Environment]::GetFolderPath($y[1])) -File -ErrorAction SilentlyContinue | Where-Object Name -ne 'desktop.ini') { Satir (BaslangicAcik $o $d.Name) $d.BaseName "Başlangıç klasöründeki kısayol: $($d.FullName)" "BaslangicAyarla $(Tirnak $o) $(Tirnak $d.Name) `$false" "BaslangicAyarla $(Tirnak $o) $(Tirnak $d.Name) `$true" }
    }
    foreach ($g in Get-ScheduledTask | Where-Object { $_.TaskPath -notlike '\Microsoft\*' -and $_.Triggers -and @($_.Triggers | Where-Object { $_.CimClass.CimClassName -in 'MSFT_TaskLogonTrigger','MSFT_TaskBootTrigger' }) }) {
        $t = "-TaskName $(Tirnak $g.TaskName) -TaskPath $(Tirnak $g.TaskPath)"
        Satir ($g.State -ne 'Disabled') $g.TaskName "Zamanlanmış görev: $($g.Actions.Execute -join ', ')" "`$null = Disable-ScheduledTask $t" "`$null = Enable-ScheduledTask $t"
    }
    $u = @{}; foreach ($x in Get-StartApps | Where-Object { $_.AppID -like '*!*' }) { $u[$x.AppID.Split('!')[0]] = $x.Name }
    $kok = 'HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData'
    foreach ($p in Get-ChildItem -LiteralPath $kok -ErrorAction SilentlyContinue | Where-Object { $u[$_.PSChildName] }) {
        foreach ($t in Get-ChildItem -LiteralPath $p.PSPath -ErrorAction SilentlyContinue | Where-Object { $_.GetValue('State') -in 0, 1, 2 -and $null -ne $_.GetValue('UserEnabledStartupOnce') }) {
            $n = "Set-ItemProperty -LiteralPath $(Tirnak "Registry::$($t.Name)") -Name State -Type DWord -Value"
            Satir ($t.GetValue('State') -eq 2) $u[$p.PSChildName] "Store uygulaması ($($t.PSChildName))" "$n 1" "$n 2"
        }
    } } }
@{ Id='Gizlilik'; Kategori='Gizlilik'; Ad='Gizlilik ayarları'; Arac=$true; Tara={
    $yedekli = @(GizlilikYedekleri | ForEach-Object Id)
    foreach ($a in GizlilikAyarlari) {
        if (@($a.Degerler | Where-Object { (Deger "Registry::$($_.Yol)" $_.Ad) -ne $_.Deger })) { Arac 'Açık' $a.Ad $a.Bulgu "GizlilikUygula '$($a.Id)'" 'Kapat' }
        elseif ($a.Id -in $yedekli) { Arac 'Kapalı' $a.Ad 'Bu programla kapattın; eski hâline döndürebilirsin.' "GizlilikGeriAl '$($a.Id)'" 'Geri al' }
        else { Arac 'Kapalı' $a.Ad 'Zaten kapalı.' }
    } } }

@{ Id='GeriAl'; Kategori='Geri Al'; Ad='Yedekler'; Arac=$true; Tara={
    $say = 0; $tarih = { if ($args[0] -match '-(\d{8}-\d{6})') { [datetime]::ParseExact($Matches[1], 'yyyyMMdd-HHmmss', $null).ToString('dd.MM.yyyy HH:mm:ss') } }
    foreach ($f in Get-ChildItem -LiteralPath $KayitKlasoru -Filter 'yedek-*.reg' -File -ErrorAction SilentlyContinue | Sort-Object Name -Descending) {
        $anahtar = @([IO.File]::ReadAllLines($f.FullName) | Where-Object { $_ -match '^\[.+\]$' })[0]; if (!$anahtar) { continue }
        $say++; $anahtar = $anahtar.Trim('[', ']')
        Arac 'Yedek' "$(Split-Path $anahtar -Leaf) ($(& $tarih $f.Name))" "Silinmeden önce yedeklenen kayıt: $anahtar. Yalnız eksik olanlar geri konur; sonradan değişenlere dokunulmaz." "YedekYukle $(Tirnak $f.FullName)" 'Geri yükle'
    }
    $gecmis = @(Get-Content -LiteralPath (Join-Path $KayitKlasoru 'surucu-gecmisi.txt') -Encoding UTF8 -ErrorAction SilentlyContinue)
    foreach ($f in Get-ChildItem -LiteralPath $KayitKlasoru -Filter 'surucu-yedek-*' -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending) {
        $say++; $p = @($gecmis | Where-Object { $_.Contains($f.Name) })[0] -split ' \| '
        $s = Sonuc 'Yedek' "Eski sürücü yedekte$(if ("$($p[3])" -match 'eski sürüm ([\d.]+)') { " (sürüm $($Matches[1]))" }). Geri dönmek için Aygıt Yöneticisi'nde aygıtın Sürücü sekmesindeki `"Sürücüyü Geri Al`" düğmesini kullan." 'Start-Process devmgmt.msc' 'Aç' -Ad "$(if ($p[1]) { $p[1] } else { $f.Name }) ($(& $tarih $f.Name))"
        $s
    }
    # Windows'u geri yuklemek, havuz icin dondurulan ayarlari da degistirebilir.
    if ($YoneticiMi -and !(HavuzKilidiAktif)) {
        $n = @(Get-ComputerRestorePoint -ErrorAction SilentlyContinue).Count
        if ($n) { $say++; Sonuc 'Windows' "$n geri yükleme noktası var. Bir onarım Windows'u bozduysa önceki güne dönmek için kullan; dosyaların kalır, sonradan kurulan programlar kalkar." 'Start-Process rstrui.exe' 'Aç' -Ad 'Sistem geri yükleme' }
    }
    if (!$say) { Arac 'Yedek' 'Henüz yedek yok' 'Program bir kaydı silmeden veya bir sürücüyü değiştirmeden önce yedeğini alır; yedekler burada görünür.' } } }
@{ Id='DiskKlasor'; Kategori='Disk: En çok yer kaplayan klasörler'; Ad='Klasör boyutları'; Arac=$true; Istek=$true; Tara={
    $d = DiskVerisi
    foreach ($s in $script:suruculer) { $dolu = $s.Size - $s.FreeSpace; DiskSatiri 'Sürücü' "$($s.DeviceID) $($s.VolumeName)" "$(Boy $dolu) dolu, $(Boy $s.FreeSpace) boş" ($dolu / $s.Size) "Start-Process explorer.exe '$($s.DeviceID)\'" }
    # Buyuklugu tek bir alt klasorden gelen ust klasor yerine o alt klasor gosterilir.
    $l = @($d.Klasorler | Sort-Object Boyut -Descending); $alt = @{}
    foreach ($k in $l) { $u = [IO.Path]::GetDirectoryName($k.Yol); $alt[$u] = $k.Boyut + $alt[$u] }
    foreach ($k in $l | Where-Object { $alt[$_.Yol] -lt $_.Boyut * .5 } | Select-Object -First 40) {
        $s = $script:suruculer | Where-Object DeviceID -eq $k.Yol.Substring(0, 2); $o = $k.Boyut / $s.Size
        DiskSatiri 'Klasör' $k.Yol "$(Boy $k.Boyut), sürücünün %$([Math]::Round($o * 100)) kadarı$(if ($k.Yol -like "$env:windir*") { '. Windows klasörü; elle silme.' })" $o "Start-Process explorer.exe $(Tirnak "`"$($k.Yol)`"")"
    } } }
@{ Id='DiskDosya'; Kategori='Disk: En büyük dosyalar'; Ad='Büyük dosyalar'; Arac=$true; Istek=$true; Tara={
    $l = @((DiskVerisi).Buyukler | Sort-Object Boyut -Descending | Select-Object -First 25)
    foreach ($f in $l) { DiskSatiri 'Dosya' $f.Yol "$(Boy $f.Boyut), son değişiklik $($f.Tarih.ToString('dd.MM.yyyy'))$(if ($f.Yol -match '\\(pagefile|hiberfil|swapfile)\.sys$') { '. Windows''un kendi dosyası.' })" ($f.Boyut / $l[0].Boyut) "Start-Process explorer.exe $(Tirnak "/select,`"$($f.Yol)`"")" } } }
@{ Id='Kopya'; Kategori='Disk: Aynı dosyanın kopyaları'; Ad='Kopya dosyalar'; Arac=$true; Istek=$true; Tara={
    $n = 0; $onedrive = "$env:OneDrive\"
    foreach ($g in (DiskVerisi).Kopyalar() | Sort-Object { $_[0].Boyut * ($_.Count - 1) } -Descending) {
        $kalan, $diger = $g | Sort-Object { KopyaPuani $_ }, Tarih, { $_.Yol.Length }
        foreach ($f in $diger) {
            if ($f.Yol -match '\.(exe|msi)$' -and ((KopyaPuani $f) -band 4) -eq 0) { continue }
            if (++$n -gt 200) { return }
            Arac 'Kopya' $f.Yol "$(Boy $f.Boyut)$(if (Gizli $f.Yol) { ', gizli dosya' }). Aynısı kalacak: $($kalan.Yol)$(if ($onedrive.Length -gt 1 -and $f.Yol.StartsWith($onedrive, 'OrdinalIgnoreCase')) { '. OneDrive''da: buluttan da silinir.' })" "KopyaSil $(Tirnak $f.Yol) $(Tirnak $kalan.Yol)" 'Sil'
        }
    } } }

# ---------------------------------------------------------------- SERVISLER
@{ Id='ServisTemel'; Kategori='Servisler'; Ad='Temel servisler'; Tara={
    $temel = 'RpcSs','DcomLaunch','EventLog','Winmgmt','CryptSvc','Dhcp','Dnscache','nsi','LanmanWorkstation','mpssvc','BFE','Schedule','ProfSvc','Power','PlugPlay','Audiosrv','AudioEndpointBuilder','UserManager'
    $s = @(Get-CimInstance Win32_Service); $sorun = 0
    foreach ($ad in $temel) {
        $x = $s | Where-Object Name -eq $ad
        if (!$x) { $sorun++; Sonuc 'Kötü' 'Servis sistemde bulunamadı.' $DismKomutu -Ad $ad }
        elseif ($x.State -ne 'Running') { $sorun++
            $tip = if ($ad -eq 'PlugPlay') {'Manual'} else {'Automatic'}
            Sonuc 'Kötü' "$($x.DisplayName): $($x.State), başlangıç: $($x.StartMode)" "$(ServisKomutu $ad $tip); Start-Service $ad" -Ad $ad -Toplu }
    }
    if (!$sorun) { Sonuc 'İyi' "$($temel.Count) temel servisin tamamı çalışıyor." } } }
@{ Id='ServisKapali'; Kategori='Servisler'; Ad='Devre dışı bırakılmış servisler'; Tara={
    # Bunlar gerektiginde baslar; durmus olmalari normal, devre disi olmalari sorundur.
    $varsayilan = [ordered]@{ wuauserv='Manual'; BITS='Manual'; UsoSvc='Automatic'; msiserver='Manual'; TrustedInstaller='Manual'; W32Time='Manual'; VSS='Manual'; swprv='Manual'; Spooler='Automatic'; wscsvc='Automatic' }
    $s = @(Get-CimInstance Win32_Service -Filter "StartMode='Disabled'"); $sorun = 0
    foreach ($ad in $varsayilan.Keys) {
        $x = $s | Where-Object Name -eq $ad
        if ($x) { $sorun++
            Sonuc $(if ($ad -in 'wuauserv','BITS','TrustedInstaller','msiserver') {'Kötü'} else {'Orta'}) "$($x.DisplayName) devre dışı. Bilerek kapattıysan dokunma." (ServisKomutu $ad $varsayilan[$ad]) -Ad $ad }
    }
    if (!$sorun) { Sonuc 'İyi' 'Güncelleme, yükleme, yedekleme ve yazıcı servisleri kullanılabilir.' } } }
@{ Id='ServisHata'; Kategori='Servisler'; Ad='Hata ile duran servisler'; Tara={
    # 0 = normal durus, 1077 = acilistan beri hic baslatilmadi. MapsBroker istek uzerine calisir.
    $k = @(Get-CimInstance Win32_Service -Filter "StartMode='Auto' AND State='Stopped'" | Where-Object { $_.ExitCode -notin 0,1077 -and $_.Name -ne 'MapsBroker' })
    if (!$k) { return Sonuc 'İyi' 'Otomatik servislerden hatayla duran yok.' }
    foreach ($x in $k) { Sonuc 'Orta' "$($x.DisplayName) hata koduyla durmuş: $($x.ExitCode)" "Start-Service $(Tirnak $x.Name)" -Ad $x.Name -Toplu } } }
@{ Id='ServisKirik'; Kategori='Servisler'; Ad='Dosyası silinmiş servis ve sürücüler'; Tara={
    $sorun = 0
    $hatali = @(Olaylar System 'Service Control Manager' 7000 (Get-Date).AddDays(-7) | ForEach-Object { "$($_.Properties[0].Value)" } | Select-Object -Unique)
    foreach ($k in Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Services' -ErrorAction SilentlyContinue) {
        $yol = "$($k.GetValue('ImagePath'))"; $bas = $k.GetValue('Start')
        # Açılışta başlayanlar ile son 7 günde başlatılamayıp hata verenler; gerisi zararsız.
        if (!$yol -or $null -eq $bas -or $bas -gt 3 -or ($bas -eq 3 -and $k.PSChildName -notin $hatali -and "$($k.GetValue('DisplayName'))" -notin $hatali)) { continue }
        $p = [Environment]::ExpandEnvironmentVariables($yol).Trim() -replace '^\\\?\?\\', '' -replace '^\\?SystemRoot\\', "$env:windir\" -replace '^system32\\', "$env:windir\system32\"
        if ($p -match '^"([a-zA-Z]:\\[^"]+)"' -or $p -match '^([a-zA-Z]:\\.*?\.(exe|sys))(\s|$)') { $dosya = $Matches[1] } else { continue }
        if ((Test-Path -LiteralPath $dosya.Substring(0, 3)) -and ![IO.File]::Exists($dosya)) {
            # Yetki yoksa "yok" ile "goremiyorum" ayrilamaz; klasoru okunamayani sayma.
            $klasor = Split-Path $dosya
            if (Test-Path -LiteralPath $klasor) { try { $null = [IO.Directory]::GetFiles($klasor, '*.yok') } catch { continue } }
            $sorun++; Sonuc 'Orta' "Dosyası yok: $dosya. Onarım kaydı silmez, yalnızca devre dışı bırakır." "Set-ItemProperty -LiteralPath $(Tirnak "Registry::$($k.Name)") -Name Start -Value 4 -Type DWord" -Ad $k.PSChildName
        }
    }
    if (!$sorun) { Sonuc 'İyi' 'Kullanılan servislerin dosyaları yerinde.' } } }
@{ Id='ServisOlay'; Kategori='Servisler'; Ad='Tekrarlayan servis hataları'; Tara={
    $kapali = @(Get-CimInstance Win32_BaseService -Filter "StartMode='Disabled'" | ForEach-Object { $_.Name; $_.DisplayName })
    $harita = (Get-Service MapsBroker -ErrorAction SilentlyContinue).DisplayName   # duraklaması zararsız
    $g = @(Olaylar System 'Service Control Manager' 7000,7001,7009,7011,7022,7023,7024,7031,7034 (Get-Date).AddDays(-7) |
        Group-Object { $p = $_.Properties; if ($_.Id -in 7009,7011) { "$($p[1].Value)" } else { "$($p[0].Value)" } } | Where-Object { $_.Count -ge 3 -and $_.Name -ne $harita -and $_.Name -notin $kapali } | Sort-Object Count -Descending)
    if (!$g) { return Sonuc 'İyi' 'Son 7 günde 3 ve üzeri hata veren servis yok.' }
    foreach ($x in $g | Select-Object -First 5) { Sonuc $(if ($x.Count -ge 20) {'Kötü'} else {'Orta'}) "Son 7 günde $($x.Count) hata. Ait olduğu programı güncelle veya yeniden kur." 'Start-Process services.msc' 'Aç' $x.Name } } }

# ---------------------------------------------------------------- WINDOWS UPDATE
@{ Id='WuTarih'; Kategori='Windows Update'; Ad='Son güncelleme'; Tara={
    $t = Get-HotFix | Where-Object InstalledOn | Sort-Object InstalledOn | Select-Object -Last 1
    if (!$t) { return Sonuc 'Bilinmiyor' 'Yüklü güncelleme tarihi okunamadı.' }
    $g = [int]((Get-Date) - $t.InstalledOn).TotalDays
    if ($g -le 45) { Sonuc 'İyi' "$($t.HotFixID), $g gün önce yüklenmiş." }
    else { Sonuc $(if ($g -gt 90) {'Kötü'} else {'Orta'}) "Son güncelleme $g gün önce." 'Start-Process ms-settings:windowsupdate' 'Aç' } } }
@{ Id='WuHata'; Kategori='Windows Update'; Ad='Başarısız güncellemeler'; Tara={
    $b = SonOnarimdanBeri WuHata 30
    $tamam = @(Olaylar System 'Microsoft-Windows-WindowsUpdateClient' 19 $b)
    # 0x80073D02 = uygulama o sırada açıktı; Store kendiliğinden yeniden dener, hata sayılmaz.
    $kalan = @(Olaylar System 'Microsoft-Windows-WindowsUpdateClient' 20 $b | Where-Object { ('{0:X}' -f $_.Properties[0].Value) -notmatch '80073D02$' } | Group-Object { "$($_.Properties[1].Value)" } | Where-Object {
        $h = $_.Group[0]; !($tamam | Where-Object { "$($_.Properties[0].Value)" -eq "$($h.Properties[1].Value)" -and $_.TimeCreated -gt $h.TimeCreated }) })
    if (!$kalan) { return Sonuc 'İyi' 'Çözülmemiş güncelleme hatası yok.' }
    $ad = "$($kalan[0].Group[0].Properties[1].Value)"
    Sonuc $(if ($kalan.Count -ge 3) {'Kötü'} else {'Orta'}) "$($kalan.Count) güncelleme yüklenemedi. Örnek: $ad" 'Stop-Service UsoSvc,wuauserv,bits,cryptsvc -Force; Rename-Item "$env:windir\SoftwareDistribution" "SoftwareDistribution.eski-$(Get-Date -Format yyyyMMddHHmmss)"; Start-Service cryptsvc,bits,wuauserv,UsoSvc' -Toplu } }
@{ Id='WuYeniden'; Kategori='Windows Update'; Ad='Bekleyen yeniden başlatma'; Tara={
    if ((Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')) {
        Sonuc 'Orta' 'Güncelleme yeniden başlatma bekliyor. Açık işlerini kaydet.' 'shutdown /r /t 60'
    } else { Sonuc 'İyi' 'Bekleyen yeniden başlatma yok.' } } }
@{ Id='WuAyar'; Kategori='Windows Update'; Ad='Güncelleme ayarları'; Tara={
    $durak = Deger 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings' PauseUpdatesExpiryTime
    if ((Deger 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' NoAutoUpdate) -eq 1) { Sonuc 'Orta' 'Otomatik güncelleme bir ilkeyle kapatılmış.' 'Start-Process ms-settings:windowsupdate' 'Aç' }
    elseif ($durak -and [datetime]$durak -gt (Get-Date)) { Sonuc 'Orta' "Güncellemeler $(([datetime]$durak).ToString('dd.MM.yyyy')) tarihine kadar duraklatılmış." 'Start-Process ms-settings:windowsupdate' 'Aç' }
    else { Sonuc 'İyi' 'Otomatik güncelleme açık.' } } }

# ---------------------------------------------------------------- AG
@{ Id='Internet'; Kategori='Ağ ve İnternet'; Ad='Bağlantı ve DNS'; Tara={
    if (!(Get-NetAdapter -Physical | Where-Object Status -eq 'Up')) { return Sonuc 'Kötü' 'Bağlı ağ kartı yok. Kabloyu veya Wi-Fi''yi kontrol et.' 'Start-Process ms-settings:network' 'Aç' }
    try { $null = Resolve-DnsName www.msftconnecttest.com -Type A -DnsOnly; $dns = $true } catch { $dns = $false }
    if ($dns) {
        try { $w = Invoke-WebRequest http://www.msftconnecttest.com/connecttest.txt -UseBasicParsing -TimeoutSec 10; if ("$($w.Content)" -match 'Microsoft Connect Test') { return Sonuc 'İyi' 'DNS ve internet çalışıyor.' } } catch { }
        return Sonuc 'Orta' 'DNS çalışıyor ama internet testi başarısız. Onarım sonrası yeniden başlat.' 'netsh winsock reset; netsh int ip reset' }
    $elle = @(foreach ($a in Get-NetAdapter -Physical | Where-Object Status -eq 'Up') { foreach ($t in 'Tcpip','Tcpip6') {
        if ($d = Deger "HKLM:\SYSTEM\CurrentControlSet\Services\$t\Parameters\Interfaces\$($a.InterfaceGuid)" NameServer) { [pscustomobject]@{ No = $a.ifIndex; Adres = $d } } } })
    if ($elle) { return Sonuc 'Kötü' "Adresler çözülemiyor ve DNS sunucusu elle girilmiş: $($elle.Adres -join ', '). Onarım otomatik adrese döner." "$(($elle.No | Select-Object -Unique | ForEach-Object { "Set-DnsClientServerAddress -InterfaceIndex $_ -ResetServerAddresses" }) -join '; '); ipconfig /flushdns" }
    Sonuc 'Kötü' 'Ağ bağlı ama adresler çözülemiyor (DNS).' 'ipconfig /flushdns; ipconfig /renew; ipconfig /registerdns' -Toplu } }
@{ Id='Proxy'; Kategori='Ağ ve İnternet'; Ad='Vekil sunucu (proxy)'; Tara={
    $y = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
    if ((Deger $y ProxyEnable) -ne 1) { return Sonuc 'İyi' 'Proxy kapalı.' }
    $p = "$(Deger $y ProxyServer)"
    if ($p -match '(127\.0\.0\.1|localhost):(\d+)' -and !(Get-NetTCPConnection -State Listen -LocalPort $Matches[2] -ErrorAction SilentlyContinue)) {
        return Sonuc 'Kötü' "Proxy çalışmayan bir programa yönleniyor: $p" "Set-ItemProperty '$y' ProxyEnable 0" -Toplu }
    Sonuc 'İyi' "Proxy açık: $p" } }
@{ Id='Hosts'; Kategori='Ağ ve İnternet'; Ad='Hosts dosyası'; Tara={
    $h = "$env:windir\System32\drivers\etc\hosts"
    if (!(Test-Path $h)) { return Sonuc 'İyi' 'Hosts dosyası yok; Windows varsayılanı kullanıyor.' }
    $s = @(Get-Content $h | Where-Object { $_ -match '^\s*[^#\s]+\s+[^#]*(windowsupdate\.com|update\.microsoft\.com|mp\.microsoft\.com|download\.microsoft\.com|msftconnecttest\.com|login\.live\.com|login\.microsoftonline\.com)' })
    if (!$s) { return Sonuc 'İyi' 'Güncelleme ve oturum açma adresleri engellenmemiş.' }
    Sonuc 'Orta' "$($s.Count) satır güncelleme veya oturum açma adreslerini engelliyor." "Start-Process notepad.exe '$h'" 'Aç' } }

# ---------------------------------------------------------------- GUVENLIK
@{ Id='Antivirus'; Kategori='Güvenlik'; Ad='Virüs koruması'; Tara={
    $u = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct)
    $acik = @($u | Where-Object { $_.productState -band 0x1000 })
    if (!$acik) { return Sonuc 'Kötü' 'Etkin virüs koruması yok.' 'Start-Process windowsdefender:' 'Aç' }
    $eski = @($acik | Where-Object { $_.productState -band 0x10 })
    if (!$eski) { return Sonuc 'İyi' "$($acik.displayName -join ', ') açık ve güncel." }
    if ($eski.displayName -match 'Defender') { Sonuc 'Orta' 'Defender tanımları eski.' 'Update-MpSignature' -Toplu }
    else { Sonuc 'Orta' "$($eski.displayName -join ', ') tanımları eski; programın içinden güncelle." 'Start-Process windowsdefender:' 'Aç' } } }
@{ Id='Duvar'; Kategori='Güvenlik'; Ad='Güvenlik duvarı'; Tara={
    $k = @(Get-NetFirewallProfile -PolicyStore ActiveStore | Where-Object { "$($_.Enabled)" -ne 'True' })
    if (!$k) { return Sonuc 'İyi' 'Üç profilde de açık.' }
    $diger = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName FirewallProduct | Where-Object { $_.productState -band 0x1000 })
    if ($diger) { return Sonuc 'İyi' "Başka bir güvenlik duvarı etkin: $($diger.displayName -join ', ')" }
    Sonuc 'Kötü' "Kapalı profil: $($k.Name -join ', ')" 'Set-NetFirewallProfile -All -Enabled True' -Toplu } }
@{ Id='GuvenliOnyukleme'; Kategori='Güvenlik'; Ad='Güvenli Önyükleme'; Tara={
    if ((Deger 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State' UEFISecureBootEnabled) -eq 1) { Sonuc 'İyi' 'Açık.' }
    else { Sonuc 'Orta' 'Kapalı veya desteklenmiyor. Yalnızca BIOS/UEFI ayarından açılır.' } } }

# ---------------------------------------------------------------- KARARLILIK
@{ Id='MaviEkran'; Kategori='Kararlılık ve Performans'; Ad='Mavi ekran ve ani kapanma'; Tara={
    $b = (Get-Date).AddDays(-30)
    $mavi = @(Olaylar System 'Microsoft-Windows-WER-SystemErrorReporting' 1001 $b); $m = $mavi.Count; $k = @(Olaylar System 'Microsoft-Windows-Kernel-Power' 41 $b).Count
    if (!$m -and !$k) { return Sonuc 'İyi' 'Son 30 günde yok.' }
    $neden = ''
    if ($m -and "$($mavi[0].Properties[0].Value)" -match '0x0*([0-9a-f]+)') {
        $kod = $Matches[1].ToUpper()
        $anlam = @{ '116'='ekran kartı/sürücüsü'; '119'='ekran kartı/sürücüsü'; '124'='donanım (işlemci, RAM, güç)'; '1A'='RAM veya sürücü'; '50'='RAM veya sürücü'; 'D1'='sürücü'; '9F'='sürücü güç yönetimi'; '133'='sürücü veya disk'; '7A'='disk'; 'F4'='disk veya sistem süreci'; '154'='disk' }[$kod]
        $neden = " Son hata kodu 0x$kod$(if ($anlam) { "; olası kaynak: $anlam" })."
    }
    Sonuc $(if ($m -ge 2 -or $k -ge 4) {'Kötü'} else {'Orta'}) "Son 30 günde $m mavi ekran, $k beklenmedik kapanma.$neden" 'Start-Process perfmon.exe /rel' 'Aç' } }
@{ Id='Cokme'; Kategori='Kararlılık ve Performans'; Ad='Çöken programlar'; Tara={
    $g = @(Olaylar Application 'Application Error' 1000 (Get-Date).AddDays(-7) | Group-Object { "$($_.Properties[0].Value)" } | Where-Object Count -ge 3 | Sort-Object Count -Descending)
    if (!$g) { return Sonuc 'İyi' 'Son 7 günde 3 ve üzeri kez çöken program yok.' }
    foreach ($x in $g | Select-Object -First 5) { Sonuc $(if ($x.Count -ge 10) {'Kötü'} else {'Orta'}) "Son 7 günde $($x.Count) kez çöktü. Güncelle veya yeniden kur." 'Start-Process ms-settings:appsfeatures' 'Aç' $x.Name } } }
@{ Id='Bellek'; Kategori='Kararlılık ve Performans'; Ad='Bellek kullanımı'; Tara={
    $o = Get-CimInstance Win32_OperatingSystem; $y = 100 * $o.FreePhysicalMemory / $o.TotalVisibleMemorySize
    $m = 'Belleğin %{0:N0} kadarı boş ({1:N0} GB toplam).' -f $y, ($o.TotalVisibleMemorySize / 1MB)
    if ($y -ge 15) { Sonuc 'İyi' $m } else { Sonuc $(if ($y -lt 5) {'Kötü'} else {'Orta'}) $m 'Start-Process taskmgr.exe' 'Aç' } } }
@{ Id='Acilis'; Kategori='Kararlılık ve Performans'; Ad='Açılış süresi'; Yonetici=$true; Tara={
    $o = if (Get-WinEvent -ListLog 'Microsoft-Windows-Diagnostics-Performance/Operational' -ErrorAction SilentlyContinue) { Olaylar 'Microsoft-Windows-Diagnostics-Performance/Operational' 'Microsoft-Windows-Diagnostics-Performance' 100 (Get-Date).AddDays(-60) | Select-Object -First 1 }
    if (!$o) { return Sonuc 'Bilinmiyor' 'Windows son 60 günde açılış süresi kaydetmemiş.' }
    $ms = ([xml]$o.ToXml()).Event.EventData.Data | Where-Object Name -eq BootTime
    $sn = [int]([double]$ms.'#text' / 1000)
    if ($sn -lt 60) { Sonuc 'İyi' "Son ölçülen açılış $sn saniye." }
    else { Sonuc $(if ($sn -ge 150) {'Kötü'} else {'Orta'}) "Son ölçülen açılış $sn saniye. Gereksiz başlangıç programlarını kapat." 'Start-Process ms-settings:startupapps' 'Aç' } } }
@{ Id='Saat'; Kategori='Kararlılık ve Performans'; Ad='Saat doğruluğu'; Tara={
    $c = (& w32tm.exe /stripchart /computer:time.windows.com /samples:1 /dataonly) -join ' '
    if ($c -notmatch '([+-]\d+[.,]\d+)s') { return Sonuc 'Bilinmiyor' 'Zaman sunucusuna ulaşılamadı.' }
    $f = [math]::Abs([double]::Parse($Matches[1].Replace(',', '.'), [Globalization.CultureInfo]::InvariantCulture))
    if ($f -lt 5) { Sonuc 'İyi' ('Saat doğru (fark {0:N2} sn).' -f $f) }
    else { Sonuc $(if ($f -ge 120) {'Kötü'} else {'Orta'}) ('Saat {0:N0} saniye kaymış.' -f $f) 'Start-Service w32time; w32tm /resync /force' -Toplu } } }
@{ Id='Yazici'; Kategori='Kararlılık ve Performans'; Ad='Yazdırma kuyruğu'; Tara={
    $i = @(Get-CimInstance Win32_PrintJob | Where-Object { $_.TimeSubmitted -and $_.TimeSubmitted -lt (Get-Date).AddHours(-1) })
    if (!$i) { return Sonuc 'İyi' 'Takılı yazdırma işi yok.' }
    Sonuc 'Orta' "$($i.Count) iş bir saatten uzun süredir bekliyor. Onarım kuyruktaki tüm işleri siler." 'Stop-Service Spooler -Force; Remove-Item "$env:windir\System32\spool\PRINTERS\*" -Force; Start-Service Spooler' } }
# ---------------------------------------------------------------- PROGRAMIN KENDISI
@{ Id='Surum'; Kategori='OSysDoc'; Ad='Program sürümü'; Tara={
    # GitHub'dan yalniz surum numarasi okunur; acilacak adres sabittir.
    try { $l = Invoke-RestMethod 'https://api.github.com/repos/jack0356/OSysDoc/releases?per_page=10' -UserAgent 'OSysDoc' -TimeoutSec 10 } catch { return Sonuc 'Bilinmiyor' "Yeni sürüm olup olmadığına bakılamadı. Kurulu sürüm: $Surum." }
    $son = $l | Where-Object { !$_.draft -and $_.tag_name -match '^v\d+\.\d+\.\d+' } | ForEach-Object { [version]($_.tag_name -replace '^v(\d+\.\d+\.\d+).*', '$1') } | Sort-Object -Descending | Select-Object -First 1
    if ($son -gt [version]$Surum) { Sonuc 'Orta' "Yeni sürüm var: $son (şu an $Surum). Sayfadan indirip eskisinin üzerine kur." "Start-Process explorer.exe 'https://github.com/jack0356/OSysDoc/releases'" 'Aç' }
    else { Sonuc 'İyi' "Program güncel ($Surum)." } } }
)

function SfcYorumla([string]$cikti, [datetime]$bas = (Get-Date), [string]$gunluk = "$env:windir\Logs\CBS\CBS.log") {
    $c = $cikti.Replace("`0", '')   # sfc ciktisi UTF-16'dir
    if ($c -match 'did not find any integrity violations|bütünlük ihlali bulamadı') { Sonuc 'İyi' 'Korunan dosyaların tamamı sağlam.' }
    elseif ($c -match 'found integrity violations|bütünlük ihlalleri buldu|bütünlük ihlali buldu') { Sonuc 'Kötü' 'Bozuk veya değiştirilmiş sistem dosyaları var.' $DismKomutu -Toplu }
    else {
        # Diger dillerde sonuc gunlukten okunur; [SR] satirlari her dilde Ingilizcedir.
        $ilk = $bas.ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture)
        $sr = @(Select-String -LiteralPath $gunluk -Pattern '[SR]' -SimpleMatch -ErrorAction SilentlyContinue | ForEach-Object Line | Where-Object { [string]::CompareOrdinal($_, $ilk) -ge 0 })
        if ($sr -match 'Cannot (verify|repair)|Could not reproject') { Sonuc 'Kötü' 'Bozuk veya değiştirilmiş sistem dosyaları var.' $DismKomutu -Toplu }
        elseif ($sr -match 'Verify complete') { Sonuc 'İyi' 'Korunan dosyaların tamamı sağlam.' }
        else { Sonuc 'Bilinmiyor' 'SFC yanıtı yorumlanamadı. Elle çalıştır: sfc /verifyonly' }
    }
}

# Bir kontrolu calistirir; kontrol patlarsa "İyi" demez, "Bilinmiyor" der.
function Invoke-Kontrol($k) {
    if ($k.Yonetici -and !$YoneticiMi) { $r = Sonuc 'Bilinmiyor' 'Yönetici yetkisi gerekir.' }
    else { try { $r = @(& $k.Tara) } catch { $r = Sonuc 'Bilinmiyor' "Kontrol edilemedi: $($_.Exception.Message)" } }
    $kilit = HavuzKilidiAktif
    foreach ($x in $r) {
        if ($kilit -and $x.Komut -and ($k.Id -eq 'Ekran' -or (KilitliMi "$($x.Ad) $($x.Bulgu) $($x.Komut)"))) {
            $x.Komut = ''; $x.Tur = 'Kilitli'; $x.Toplu = $false; $x.Bulgu += ' Havuz dönemi bitene kadar kilitli; güncelleme veya değiştirme.'
        }
        [pscustomobject]@{ Id = $k.Id; Kategori = $k.Kategori; Ad = $(if ($x.Ad) { $x.Ad } else { $k.Ad }); Derece = $x.Derece; Bulgu = $x.Bulgu; Komut = $x.Komut; Tur = $x.Tur; Toplu = $x.Toplu; Dugme = "$($x.Dugme)"; Arac = [bool]$k.Arac; Oran = [double]$x.Oran }
    }
}