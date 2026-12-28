# Kontroller.ps1 - OSysDoc programinin kontrol listesi.
# Tarama bloklari hicbir seyi degistirmez; yalnizca okur. Degisiklik sadece Komut metni calistirilinca olur.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$Surum = '0.15.0'   # kurulum\OSysDoc.iss ve baslatici.cs ile ayni olmali
$KayitKlasoru = Join-Path $PSScriptRoot 'Kayitlar'
$OnarimDosyasi = Join-Path $KayitKlasoru 'onarimlar.json'
$YoneticiMi = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

. (Join-Path $PSScriptRoot 'Dil.ps1')

# Toplu: "Tümünü Onar" bu satırı da çalıştırabilir (düşük riskli onarım).
function Sonuc([string]$Derece, [string]$Bulgu, [string]$Komut = '', [string]$Tur = 'Onar', [string]$Ad = '', [switch]$Toplu) {
    [pscustomobject]@{ Derece = $Derece; Bulgu = $Bulgu; Komut = $Komut; Tur = $(if ($Komut) { $Tur } else { '' }); Ad = $Ad; Toplu = [bool]$Toplu }
}
# PowerShell kivrik tirnaklari da (‘ ’ ‚ ‛) tirnak sayar; cogaltilmazsa "Baldur’s Gate" gibi bir ad komutu boler, adin devami kod gibi calisir.
function Tirnak([string]$m) { "'" + ($m -replace "['\u2018-\u201B]", '$0$0') + "'" }
function Deger([string]$yol, [string]$ad) {
    $k = Get-Item -LiteralPath $yol -ErrorAction SilentlyContinue
    if ($k) { $k.GetValue($ad, $null, 'DoNotExpandEnvironmentNames') }
}
# Kayitlar'daki listeleri okur. Elektrik kesintisinde yarim kalan dosya programi acilmaz hale getirmesin: kopyasi saklanir, liste bos sayilir.
function JsonOku([string]$Dosya) {
    if (!(Test-Path -LiteralPath $Dosya)) { return }
    try { Get-Content -LiteralPath $Dosya -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ } }
    catch { Copy-Item -LiteralPath $Dosya "$Dosya.bozuk" -Force -ErrorAction Ignore }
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
    $z = (JsonOku $OnarimDosyasi).$KontrolId
    if ($z -and [datetime]$z -gt $sinir) { return [datetime]$z }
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
# DISM'in kodu saklanir; yoksa ardindan calisan sfc onu ezer. sfc bozuk dosyayi yeniden baslatmada degistirir; DISM hata verdiyse sonuc o hatadir.
$DismKomutu = 'DISM /Online /Cleanup-Image /RestoreHealth; $dism = $LASTEXITCODE; sfc /scannow; if (!$dism -and (Test-Path ''HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'')) { $OSysYeniden = $true }'

# ---- ONARIM SONUCU
# Komutun akisini degistirmeden, pencere kapanirken son hatayi yazar. trap ve try/finally kullanilmaz: hatada durmasi gereken komutu surdurur ya da tersini yaparlar.
function OnarimMetni([string]$Komut, [string]$KayitDosyasi) {
    "`$null = Register-EngineEvent PowerShell.Exiting -Action { [IO.File]::WriteAllLines($(Tirnak $KayitDosyasi), [string[]]@(`"`$global:OSysYeniden`", `"`$(if (`$global:dism) { `$global:dism } else { `$global:LASTEXITCODE })`", `"`$(if (`$global:Error.Count) { `$global:Error[0].Exception.Message -replace '\s+', ' ' })`")) }`r`ntry { `$null = Start-Transcript -LiteralPath $(Tirnak ([IO.Path]::ChangeExtension($KayitDosyasi, 'log'))) -Force } catch { }`r`n`$Error.Clear()`r`n$Komut"
}
# Hata komutu yarida keserse PowerShell onu $Error'a yazmadan kapanir; sebep yalniz pencerenin dokumunde kalir. Son satir gecerlidir, oncekiler yakalanmis hatalar olabilir.
function DurmaSebebi([string]$KayitDosyasi) {
    $l = @(Get-Content -LiteralPath ([IO.Path]::ChangeExtension($KayitDosyasi, 'log')) -Encoding UTF8 -ErrorAction Ignore | Where-Object { $_ -cmatch '^(PS|>).*?TerminatingError\([^)]*\): "' })
    if ($l) { ($l[-1] -creplace '^.*?TerminatingError\([^)]*\): "(.*? Stop: )?' -replace '"$').Trim() }
}
# Kayit yoksa pencere elle kapatilmistir.
function OnarimKaydi([string]$KayitDosyasi) {
    if (!(Test-Path -LiteralPath $KayitDosyasi)) { return }
    $s = @([IO.File]::ReadAllLines($KayitDosyasi)) + '', '', ''
    [pscustomobject]@{ Yeniden = $s[0] -eq 'True'; Kod = $(if ($s[1]) { [long]$s[1] } else { 0 }); Hata = $s[2].Trim(); Durma = "$(DurmaSebebi $KayitDosyasi)" }
}
# Suruyor: onarimdan sonraki taramada sorun hala var. Durdu: komut hata yuzunden yarida kaldi.
function OnarimSonucu([string]$Id, [string]$Ad, [string]$Komut, $Kayit, [bool]$Suruyor, [bool]$Durdu) {
    $yeniden = $Kayit.Yeniden -or $Kayit.Kod -in 3010, 1641; $sebep = ''; $oneri = ''; $kod = if ($Kayit.Kod) { '0x{0:X8}' -f ($Kayit.Kod -band 0xFFFFFFFFL) }
    # winget eski dosyalari silip yarida kalirsa satir listeden cikar; guncellendi sayilmaz. 0x8A15002B: zaten guncel.
    if ($Komut -match 'ProgramGuncelle' -and $kod -and !$yeniden -and $kod -ne '0x8A15002B') { $Suruyor = $true }
    if (!$Suruyor) { $durum = 'Düzeldi'; if ($yeniden) { $oneri = 'Tam olarak geçerli olması için bilgisayarı yeniden başlat.' } }
    elseif (!$Durdu -and ($yeniden -or $Komut -match 'netsh|chkdsk')) { $durum = 'Yeniden başlatma bekliyor'; $oneri = 'Bilgisayarı yeniden başlat, sonra yeniden tara.' }
    else {
        $durum = 'Düzelmedi'
        $kaynakYok = $Komut.StartsWith('DISM ', 'Ordinal') -and $kod -in '0x800F081F', '0x800F0906', '0x800F0907', '0x800F0950', '0x800F0954'
        $winreYok = $Id -eq 'WinRE' -and !(Test-Path -LiteralPath "$env:windir\System32\Recovery\Winre.wim")
        $wingetSebep = @{ '0x8A150101' = 'Program şu an açık. Kapatıp yeniden dene.'; '0x8A150103' = 'Program şu an açık. Kapatıp yeniden dene.'; '0x8A150102' = 'Başka bir kurulum sürüyor. Bitince yeniden dene.'; '0x8A150107' = 'İnternet bağlantısı yok.'; '0x8A15010A' = 'Önce bilgisayarı yeniden başlatmak gerekiyor.'; '0x8A15010C' = 'Kurulum iptal edildi.'; '0x8A150110' = 'Programın ihtiyaç duyduğu başka bir program kurulamadı.' }["$kod"]
        $sebep = if ($wingetSebep) { $wingetSebep } elseif ($kaynakYok) { "Windows, onarım için gereken dosyaları bulamadı ($kod)." } elseif ($winreYok) { 'Kurtarma dosyası (Winre.wim) bu bilgisayarda yok.' }
            elseif ($Durdu -and $Kayit.Durma) { "Windows'un yanıtı: $($Kayit.Durma)" } elseif ($Kayit.Hata) { "Windows'un yanıtı: $($Kayit.Hata)" } elseif ($Durdu) { 'Komut bir hata yüzünden yarıda durdu.' } elseif ($kod) { "Komut hata koduyla bitti: $kod." } else { 'Komut hatasız bitti ama sorun sürüyor.' }
        # Windows'u yeniden yuklemek, havuz icin dondurulan suruculeri degistirebilir.
        $oneri = if ($Id -eq 'ProgGuncel') { if (!$wingetSebep) { 'Programı kendi içinden veya kendi sitesinden güncelle.' } } elseif (($kaynakYok -or $winreYok) -and !(HavuzKilidiAktif)) { 'Ayarlar > Sistem > Kurtarma bölümündeki "Windows Update kullanarak sorunları düzelt" seçeneği Windows dosyalarını yeniler; programların ve dosyaların kalır.' }
            else { 'Bilgisayarı yeniden başlatıp yeniden tara. Sürerse "Sorun Bildir" ile rapor gönder.' }
    }
    $iyi = !$Suruyor; if ($Komut -match 'ProgramGuncelle') { $durum = @{ 'Düzeldi' = 'Güncellendi'; 'Düzelmedi' = 'Güncellenmedi' }[$durum]; if (!$durum) { $durum = 'Yeniden başlatma bekliyor' } }
    [pscustomobject]@{ Id = $Id; Ad = $Ad; Iyi = $iyi; Durum = $durum; Sebep = $sebep; Oneri = $oneri }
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
function Kalintilar { JsonOku $KalintiDosyasi }
function KlasorMB([string]$Yol) {
    $b = 0L; $y = New-Object Collections.Generic.Stack[object]; $y.Push([IO.DirectoryInfo]$Yol)
    while ($y.Count) { try { foreach ($x in $y.Pop().GetFileSystemInfos()) { if ($x -is [IO.FileInfo]) { $b += $x.Length } elseif (!($x.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $y.Push($x) } } } catch { } }
    [Math]::Round($b / 1MB)
}
function KalintiVar($k) { Test-Path -LiteralPath $(if ($k.Tur -eq 'Kayıt') { "Registry::$($k.Yol)" } else { $k.Yol }) }
# Onarim penceresinde calisir: programin kendi kaldiricisini acar, bitmesini bekler, geride kalanlari not eder.
# Bazi kurulumlar (7-Zip gibi) sag tik menusunu yenilemek icin Windows Gezgini'ni kapatir; o da kapali veya donmus kalabilir.
function GezginSaglam {
    if (!('OSysGezgin' -as [type])) { Add-Type 'using System; using System.Runtime.InteropServices; public static class OSysGezgin { [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string c, string t); [DllImport("user32.dll")] static extern IntPtr SendMessageTimeout(IntPtr h, uint m, IntPtr w, IntPtr l, uint f, uint t, out IntPtr r); public static bool Saglam() { IntPtr r; foreach (string c in new[] { "Progman", "Shell_TrayWnd" }) { IntPtr h = FindWindow(c, null); if (h == IntPtr.Zero || SendMessageTimeout(h, 0, IntPtr.Zero, IntPtr.Zero, 2, 2000, out r) == IntPtr.Zero) return false; } return true; } }' }
    [OSysGezgin]::Saglam()
}
# Belleği kullanan program: yalnız kapanması istenir, zorlanmaz; kaydedilmemiş iş varsa program kendisi sorar.
function BellekKapat([string]$Yol) {
    $oturum = (Get-Process -Id $PID).SessionId; $istenen = @(); $bos = 0
    foreach ($i in 1..20) {
        $l = @(Get-Process | Where-Object { $_.SessionId -eq $oturum -and $_.Path -eq $Yol })
        if (!$l) { Write-Host (Cevir 'Program kapandı.') -ForegroundColor Green; return }
        # Her pencereye bir kez sorulur; yoksa "Kaydedilsin mi?" sorusunun üstüne yeniden kapatma isteği gider.
        foreach ($p in $l | Where-Object { $_.MainWindowHandle -ne 0 -and $_.MainWindowHandle -notin $istenen }) { $istenen += $p.MainWindowHandle; [void]$p.CloseMainWindow() }
        $bos = if ($l | Where-Object { $_.MainWindowHandle -ne 0 }) { 0 } else { $bos + 1 }
        if ($bos -ge 5) { break }
        Start-Sleep 1
    }
    Write-Host (Cevir $(if ($bos) { 'Penceresi kapandı ama program arka planda çalışıyor. Sağ alttaki simgesinden kapatabilirsin.' } else { 'Program hâlâ açık. Bir şey soruyorsa önce onu yanıtla.' })) -ForegroundColor Yellow
}
function GezginKontrol {
    foreach ($i in 1..10) { if (GezginSaglam) { return }; Start-Sleep 1 }
    Write-Host (Cevir 'Masaüstü kapandı veya dondu; Windows Gezgini yeniden başlatılıyor.') -ForegroundColor Yellow
    $oturum = (Get-Process -Id $PID).SessionId; Get-Process explorer -ErrorAction Ignore | Where-Object SessionId -eq $oturum | Stop-Process -Force -ErrorAction Ignore
    # Zorla kapatilani Windows cogu zaman kendisi acar; beklemeden acmak fazladan klasor penceresi acar.
    foreach ($i in 1..8) { Start-Sleep 1; if (Get-Process explorer -ErrorAction Ignore | Where-Object SessionId -eq $oturum) { break } }
    if (!(Get-Process explorer -ErrorAction Ignore | Where-Object SessionId -eq $oturum)) { Start-Process "$env:windir\explorer.exe" }
    foreach ($i in 1..20) { if (GezginSaglam) { return }; Start-Sleep 1 }
    Write-Host (Cevir 'Masaüstü geri gelmedi. Ctrl+Shift+Esc ile Görev Yöneticisi''ni aç, Yeni görev çalıştır bölümüne explorer.exe yaz.') -ForegroundColor Red; Start-Sleep 20
}
function ProgramKaldir([string]$Anahtar) {
    $hepsi = @(KuruluProgramlar); $p = $hepsi | Where-Object Anahtar -eq $Anahtar | Select-Object -First 1
    if (!$p) { Write-Host (Cevir 'Bu program zaten kaldırılmış.'); return }
    $winget = $p.Kaldir -like 'winget *'
    if (!$winget) { Write-Host (Cevir "$($p.Ad) kendi kaldırma programı açılıyor. Adımları orada tamamla; bu pencere bekler.") }
    $bas = (Get-Date).AddSeconds(-2); $exe = ProgramYolu $p.Kaldir; $kod = Split-Path $Anahtar -Leaf
    if ($winget) {   # tasinabilir programlar; soru sormasin, yoksa pencere yanit bekler
        $arg = $p.Kaldir.Substring(7) + ' --accept-source-agreements --disable-interactivity'
        winget $arg.Split(' '); if ($LASTEXITCODE -eq 0x8A15007D) { WingetKullanici $arg }
    } elseif ($p.Msi -and $kod -like '{*}') { $s = Start-Process msiexec.exe "/x $kod" -PassThru }
    elseif ($exe) {
        $arg = $p.Kaldir.Trim(); $arg = if ($arg[0] -eq '"') { $arg.Substring($arg.IndexOf('"', 1) + 1).Trim() } else { [Environment]::ExpandEnvironmentVariables($arg).Substring($exe.Length).Trim() }
        $o = @{ FilePath = $exe; PassThru = $true }; if ($arg) { $o.ArgumentList = $arg }; $s = Start-Process @o
    } else { $s = Start-Process cmd.exe "/c $($p.Kaldir)" -PassThru }
    # Kaldiricilarin cogu kendini gecici klasore kopyalayip oradan surer; alt islemlerin hepsi beklenir.
    $aile = New-Object Collections.Generic.HashSet[int]
    if (!$winget) { [void]$aile.Add($s.Id); do {
        Start-Sleep 1; $canli = @(Get-CimInstance Win32_Process -Property ProcessId, ParentProcessId, CreationDate | Where-Object { $_.CreationDate -ge $bas })
        do { $n = $aile.Count; foreach ($x in $canli) { if ($aile.Contains([int]$x.ParentProcessId)) { [void]$aile.Add([int]$x.ProcessId) } } } while ($aile.Count -gt $n)
        $suren = @($canli | Where-Object { $aile.Contains([int]$_.ProcessId) })
    } while ($suren -and (Test-Path -LiteralPath "Registry::$Anahtar")) }
    Start-Sleep 2; GezginKontrol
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
function GizlilikYedekleri { JsonOku $GizlilikYedegi }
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

# ---- PROGRAM GUNCELLEME (winget)
# Tablonun basliklari Windows diline gore degisir; satirlar sagdan okunur: ad, kimlik, surum, yeni surum.
function WingetSatirlari([string[]]$Satirlar) {
    foreach ($s in $Satirlar) { if ($s -match '^(.+?)\s+([^\s.…]+(?:\.[^\s.…]+)+)\s+((?:[<>] )?\S+)\s+(\S*\d\S*)\s*$') { [pscustomobject]@{ Ad = $Matches[1].Trim(); Kimlik = $Matches[2]; Surum = $Matches[3]; Yeni = $Matches[4] } } }
}
# Yalniz winget deposu sorulur: Store kaynagi, sozlesmesi onaylanmamis bilgisayarda hata verir (0x8A150046).
function WingetListe([string]$Komut = 'upgrade') {
    $b = New-Object Diagnostics.ProcessStartInfo (Get-Command winget -CommandType Application | Select-Object -First 1).Source, "$Komut --source winget --disable-interactivity"
    $b.UseShellExecute = $false; $b.CreateNoWindow = $true; $b.RedirectStandardOutput = $true; $b.StandardOutputEncoding = [Text.Encoding]::UTF8
    $p = [Diagnostics.Process]::Start($b); $m = $p.StandardOutput.ReadToEndAsync()
    if (!$p.WaitForExit(90000)) { $p.Kill(); throw 'winget yanıt vermedi.' }
    # "Bulunamadi" ve "guncelleme yok" hata degildir; digerleri (internet yok gibi) "guncel" sanilmasin.
    if ($p.ExitCode -notin 0, -1978335212, -1978335189) { throw "winget hata koduyla bitti: 0x$('{0:X8}' -f $p.ExitCode)" }
    $m.Result
}
function SurumBuyuk([string]$a, [string]$b) {
    if ($a -notmatch '^\D{0,2}(\d+(\.\d+)*)') { return $false }; $x = [long[]]"$($Matches[1]).0.0.0".Split('.')
    if ($b -notmatch '^\D{0,2}(\d+(\.\d+)*)') { return $false }; $y = [long[]]"$($Matches[1]).0.0.0".Split('.')
    foreach ($i in 0..3) { if ($x[$i] -ne $y[$i]) { return $x[$i] -gt $y[$i] } }; $false
}
# Ayni adli baska bir programi gostermemek icin yayinci da tutmali: "Mozilla Firefox (en-US)  Mozilla.Firefox  162.0.2"
function DepodaBul($p) {
    $ad = AdSade $p.Ad; $yayinci = $p.Yayinci.ToLowerInvariant() -replace '[^a-z0-9]'
    if ($ad.Length -lt 3 -or !$yayinci) { return }
    foreach ($s in (WingetListe "search --name `"$($ad.Replace('"', ''))`" --count 50") -split "`r?`n") {
        if ($s -match '^(.+?)\s+([^\s.…]+(?:\.[^\s.…]+)+)\s+(\S*\d\S*)(\s|$)' -and (AdSade $Matches[1]) -eq $ad -and $yayinci.Contains(($Matches[2].Split('.')[0].ToLowerInvariant() -replace '[^a-z0-9]'))) { return [pscustomobject]@{ Kimlik = $Matches[2]; Surum = $Matches[3] } }
    }
}
# Dosyalari elle silinmis tasinabilir programlar: winget yalniz kaydina bakar, kurulu sanir.
function WingetOluKayitlar {
    foreach ($a in Get-ChildItem -LiteralPath ($KaldirmaKokleri | ForEach-Object { "Registry::$_" }) -ErrorAction SilentlyContinue | Where-Object { $_.GetValue('WinGetInstallerType') -eq 'portable' }) {
        $y = "$($a.GetValue('InstallLocation'))"
        # Surucu takili degilse program silinmis sayilmaz.
        if ($y -and (Test-Path -LiteralPath ([IO.Path]::GetPathRoot($y))) -and !(Get-ChildItem -LiteralPath $y -Recurse -Filter *.exe -ErrorAction SilentlyContinue | Select-Object -First 1)) { [pscustomobject]@{ Kimlik = "$($a.GetValue('WinGetPackageIdentifier'))"; Anahtar = $a.Name; Yer = $y } }
    }
}
# winget uninstall kullanilmaz: yoneticiyken reddeder (0x8A15007D), klasor yolu baska yazilmissa da kaydi bulamaz.
function WingetKaydiSil([string]$Kimlik) {
    Add-Type -AssemblyName Microsoft.VisualBasic
    foreach ($k in @(WingetOluKayitlar | Where-Object Kimlik -eq $Kimlik)) {
        $yedek = Join-Path $KayitKlasoru ("yedek-{0:yyyyMMdd-HHmmss}-{1}.reg" -f (Get-Date), [guid]::NewGuid().ToString('N').Substring(0, 6))
        $null = reg export $k.Anahtar $yedek /y; if ($LASTEXITCODE) { throw (Cevir 'yedek alınamadı') }
        Remove-Item -LiteralPath "Registry::$($k.Anahtar)" -Recurse -ErrorAction Stop
        if ($k.Yer -match '\\WinGet\\Packages\\[^\\]+\\?$' -and (Test-Path -LiteralPath $k.Yer)) { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($k.Yer, 'OnlyErrorDialogs', 'SendToRecycleBin', 'DoNothing') }
        Write-Host (Cevir "Temizlendi: $($k.Anahtar)") -ForegroundColor Green
    }
}
# Yalniz kullaniciya kurulu tasinabilir programlari winget yoneticiyken degistirmez; gecici gorev normal yetkiyle calistirir.
function WingetKullanici([string]$Arg) {
    Write-Host (Cevir 'Bu program yalnız senin kullanıcına kurulu; normal yetkiyle yeniden deneniyor.')
    $ad = "OSysDoc Gecici $([guid]::NewGuid().ToString('N').Substring(0, 6))"
    $null = Register-ScheduledTask -TaskName $ad -Action (New-ScheduledTaskAction -Execute 'cmd.exe' -Argument "/c winget $Arg") -Principal (New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Limited) `
        -Settings (New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 20)) -ErrorAction Stop
    Start-ScheduledTask $ad; do { Start-Sleep 1 } while ((Get-ScheduledTask $ad).State -in 'Running', 'Queued')
    $global:LASTEXITCODE = [BitConverter]::ToInt32([BitConverter]::GetBytes([uint32](Get-ScheduledTaskInfo $ad).LastTaskResult), 0)
    Unregister-ScheduledTask -TaskName $ad -Confirm:$false
}
function ProgramGuncelle([string]$Kimlik) {
    $arg = "--id $Kimlik --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity"
    # 0x8A150110: programin gerektirdigi baska program yoneticiyken kurulamadi.
    winget ("upgrade $arg".Split(' ')); $kullanici = $LASTEXITCODE -in 0x8A15007D, 0x8A150110; if ($kullanici) { WingetKullanici "upgrade $arg" }
    # winget tasinabilir programin eski dosyalarini silip yarida kalabilir; o zaman olu kayit temizlenir, yeni surum bastan kurulur.
    if ($LASTEXITCODE -eq 0x8A150052 -and (WingetOluKayitlar | Where-Object Kimlik -eq $Kimlik)) {
        WingetKaydiSil $Kimlik; if ($kullanici) { WingetKullanici "install $arg" } else { winget ("install $arg".Split(' ')) }
    }
    if ($LASTEXITCODE -eq 0x8A150109) { $global:OSysYeniden = $true }
    GezginKontrol
}

# ---- NE SORUNUN VAR? Secilen sikayetle ilgili kontroller calisir. Oneri: hicbir sey bulunamazsa denenecek adim.
$Sikayetler = @(
    @{ Id = 'Ses'; Ad = 'Ses gelmiyor'; Idler = 'Ses','ServisTemel','Aygit'; Oneri = 'Sorun sürerse hoparlörü başka bir girişe tak ve programın kendi ses ayarına bak.' }
    @{ Id = 'Internet'; Ad = 'İnternet yok veya yavaş'; Idler = 'Kablosuz','Internet','Proxy','Hosts','ServisTemel','Duvar','Aygit'; Oneri = 'Sorun sürerse modemi kapatıp bir dakika sonra aç; başka bir cihazda da yoksa sorun modemde veya hattadır.' }
    @{ Id = 'Yavas'; Ad = 'Bilgisayar yavaş'; Idler = 'Yavas','Bellek','BellekSizinti','Acilis','BosAlan','DiskSaglik','DiskAsinma','DiskOlay','Trim','ArkaPlan'; Oneri = 'Yavaşladığı anda yeniden bak; o an bilgisayarı yoran program burada görünür.' }
    @{ Id = 'Mavi'; Ad = 'Mavi ekran çıkıyor veya kendiliğinden kapanıyor'; Idler = 'MaviEkran','Degisim','Whea','Ekran','DiskSaglik','DiskOlay','Aygit','Imza'; Oneri = 'Sorun sürerse bellek testi yap, bilgisayarın içini tozdan temizle ve güç kaynağını kontrol ettir.' }
    @{ Id = 'Program'; Ad = 'Programlar açılmıyor veya çöküyor'; Idler = 'Cokme','Degisim','RegExe','RegKisit','RegPath','Appx','Dism'; Oneri = 'Yalnız bir program çöküyorsa onu kaldırıp yeniden kur.' }
    @{ Id = 'Guncelleme'; Ad = 'Windows güncellenmiyor'; Idler = 'WuHata','WuYeniden','WuAyar','WuTarih','ServisKapali','BosAlan','Dism','Saat','Internet'; Oneri = 'Bilgisayarı yeniden başlat, sonra Ayarlar > Windows Update bölümünden yeniden dene.' }
    @{ Id = 'Yazici'; Ad = 'Yazıcı çalışmıyor'; Idler = 'YaziciDurum','Yazici','ServisKapali','Aygit'; Oneri = 'Yazıcıyı kapatıp aç. Sürerse Ayarlar bölümünden kaldırıp yeniden ekle.' }
    @{ Id = 'Kamera'; Ad = 'Mikrofon veya kamera çalışmıyor'; Idler = 'Izin','ServisTemel','Aygit'; Oneri = 'Kullandığın programın ayarında doğru mikrofon ve kameranın seçili olduğuna bak.' }
    @{ Id = 'Oyun'; Ad = 'Oyunlar takılıyor veya ekran titriyor'; Idler = 'Ekran','Yavas','Bellek','Whea','DiskSaglik','Aygit'; Oneri = 'Sorun sürerse ekran kablosunu değiştir ve oyunun grafik ayarını düşür.' }
    @{ Id = 'Baslat'; Ad = 'Başlat menüsü veya Microsoft Store açılmıyor'; Idler = 'Appx','Dism','ServisTemel','ServisKapali','RegAcilis'; Oneri = 'Sorun sürerse yeni bir Windows kullanıcısı açıp orada dene.' }
    @{ Id = 'Yer'; Ad = 'Diskte yer kalmadı'; Idler = 'BosAlan','Cop','Kalinti'; Oneri = 'Neyin yer kapladığını Bakım > Disk menüsünde görebilirsin.' }
    @{ Id = 'Virus'; Ad = 'Virüs olabilir diye şüpheleniyorum'; Idler = 'Antivirus','Duvar','RegAcilis','RegKisit','RegExe','RegBaslangic','Proxy','Hosts','Imza'; Oneri = 'Bu kontroller virüs taraması yerine geçmez. Windows Güvenliği''nden tam tarama yap.' }
)
$SesKodu = @"
using System; using System.Runtime.InteropServices;
[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class OSysSesAygitlari { }
[Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IOSysSesListe { int a(); [PreserveSig] int Varsayilan(int yon, int rol, out IOSysSesAygit d); }
[Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IOSysSesAygit { [PreserveSig] int Ac(ref Guid id, int baglam, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o); }
[Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IOSysSesDuzeyi { int a(); int b(); int c(); int d(); int e(); int f(); [PreserveSig] int Duzey(out float x); int g(); int h(); int i(); int j(); int k(); [PreserveSig] int Sessiz(out bool x); }
public static class OSysSes {
    // Varsayilan hoparlorun ses duzeyi (0-100); sessizdeyse 0, aygit yoksa -1.
    public static int Duzey() {
        IOSysSesAygit d; if (((IOSysSesListe)(object)new OSysSesAygitlari()).Varsayilan(0, 0, out d) != 0) return -1;
        Guid g = typeof(IOSysSesDuzeyi).GUID; object o; if (d.Ac(ref g, 23, IntPtr.Zero, out o) != 0) return -1;
        var v = (IOSysSesDuzeyi)o; bool s; float f; v.Sessiz(out s); v.Duzey(out f); return s ? 0 : (int)Math.Round(f * 100);
    }
}
"@
# Ses uclarini kayit defterinden okur. Yon: Render (hoparlor) veya Capture (mikrofon). Durum: 1 etkin, 2 kapatilmis.
function SesUclari([string]$Yon) {
    foreach ($a in Get-ChildItem "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\MMDevices\Audio\$Yon" -ErrorAction SilentlyContinue) {
        $p = Get-Item -LiteralPath "$($a.PSPath)\Properties" -ErrorAction SilentlyContinue
        if ($p) { [pscustomobject]@{ Durum = [int]$a.GetValue('DeviceState') -band 0xF; Ad = "$($p.GetValue('{a45c254e-df1c-4efd-8020-67d146a850e0},2')) ($($p.GetValue('{b3f8fa53-0004-438e-9003-51a46e139bfc},6')))" } }
    }
}

# ---- YEDEK: uretici suruculerinin tamami
function SuruculeriYedekle {
    if ((Get-PSDrive (Split-Path $KayitKlasoru -Qualifier).TrimEnd(':')).Free -lt 10GB) { Write-Host (Cevir 'Diskte 10 GB boş yer yok; yedek alınmadı.') -ForegroundColor Red; Start-Sleep 5; return }
    $yedek = Join-Path $KayitKlasoru ("surucu-tumu-{0:yyyyMMdd-HHmmss}" -f (Get-Date)); $null = New-Item -ItemType Directory $yedek
    Write-Host (Cevir 'Sürücüler kopyalanıyor; birkaç dakika sürebilir.')
    pnputil /export-driver * $yedek | Out-Host
    $n = @(Get-ChildItem -LiteralPath $yedek -Recurse -Filter *.inf).Count
    if ($n) { Write-Host (Cevir "$n sürücü yedeklendi: $yedek") -ForegroundColor Green }
    else { Remove-Item -LiteralPath $yedek -Recurse; Write-Host (Cevir 'Yedeklenecek üretici sürücüsü bulunamadı.') -ForegroundColor Yellow; Start-Sleep 5 }
}

# ---- GUVENLIK DUVARI: secilen programi Windows'un kendi guvenlik duvariyla internete kapatir. Kurallar 'OSysDoc' grubunda durur, yol Description'dadir.
# Guvenlik duvari baglanti (junction) uzerinden verilen yolu tanimaz; dosyanin gercek yolu gerekir.
function GercekYol([string]$Yol) {
    if (!('OSysYol' -as [type])) { Add-Type 'using System; using System.Text; using System.Runtime.InteropServices; public static class OSysYol { [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] public static extern int GetFinalPathNameByHandle(Microsoft.Win32.SafeHandles.SafeFileHandle h, StringBuilder s, int n, int f); }' }
    try { $d = [IO.File]::Open($Yol, 'Open', 'Read', 'ReadWrite, Delete'); $s = New-Object Text.StringBuilder 2048; $n = [OSysYol]::GetFinalPathNameByHandle($d.SafeFileHandle, $s, 2048, 0); $d.Close(); if ($n -and $s.ToString() -match '^\\\\\?\\([A-Z]:\\.+)$') { return $Matches[1] } } catch { }
    $Yol
}
function AgKilitli([string]$Yol) { (HavuzKilidiAktif) -and ((KilitliMi $Yol) -or $Yol -match 'Python311') }
function ProgramaIzinVer([string]$Yol) { $Yol = GercekYol $Yol; Get-NetFirewallRule -Group OSysDoc -ErrorAction SilentlyContinue | Where-Object Description -eq $Yol | Remove-NetFirewallRule }
function ProgramEngelle([string]$Yol) {
    $Yol = GercekYol $Yol
    $neden = if ($Yol.StartsWith("$env:windir\", 'OrdinalIgnoreCase')) { "Windows'un kendi programı; engellenirse güncelleme ve ağ bozulabilir." } elseif (AgKilitli $Yol) { 'Havuz dönemi bitene kadar kilitli.' }
    if ($neden) { Write-Host (Cevir $neden) -ForegroundColor Red; Start-Sleep 5; return }
    ProgramaIzinVer $Yol
    foreach ($y in 'Outbound','Inbound') { $null = New-NetFirewallRule -DisplayName "OSysDoc: $([IO.Path]::GetFileName($Yol))" -Group OSysDoc -Description $Yol -Program $Yol -Direction $y -Action Block -Profile Any }
}
function ProgramSecEngelle {
    Add-Type -AssemblyName System.Windows.Forms; $p = New-Object Windows.Forms.OpenFileDialog; $p.Filter = '*.exe|*.exe'; $p.InitialDirectory = $env:ProgramFiles
    if ($p.ShowDialog((New-Object Windows.Forms.Form -Property @{ TopMost = $true })) -eq 'OK') { ProgramEngelle $p.FileName }
}

# ---- HAFTALIK KONTROL (Haftalik.ps1). Yalniz kullanici acarsa vardir; arka planda surekli calismaz.
$HaftalikGorev = 'OSysDoc haftalik kontrol'; $HaftalikDosyasi = Join-Path $KayitKlasoru 'haftalik.json'
function HaftalikAcik { [bool]@(Get-ScheduledTask -TaskName $HaftalikGorev -ErrorAction SilentlyContinue | Where-Object { "$($_.Actions.Arguments)".Contains($PSScriptRoot) }).Count }
function HaftalikAnahtar($s) { "$($s.Id)|$($s.Ad)|$($s.Derece)" }
function HaftalikAyarla([bool]$Acik) {
    if (!$Acik) { Unregister-ScheduledTask -TaskName $HaftalikGorev -Confirm:$false; return }
    # Yonetici yetkisi yalniz Program Files'ta: baska klasordeki betigi herkes degistirebilir.
    $duzey = if ($PSScriptRoot.StartsWith("$env:ProgramFiles\", 'OrdinalIgnoreCase')) { 'Highest' } else { 'Limited' }
    $null = Register-ScheduledTask -TaskName $HaftalikGorev -Force -Action (New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSScriptRoot\Haftalik.ps1`"") `
        -Trigger (New-ScheduledTaskTrigger -Weekly -DaysOfWeek Sunday -At '12:00') -Principal (New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel $duzey) `
        -Settings (New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 20))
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
    // Seyrek veya sikistirilmis dosyanin diskte tuttugu yer, gorunen boyutundan azdir.
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern uint GetCompressedFileSizeW(string y, out uint ust);
    static long Yer(string y, long b) { uint u, a = GetCompressedFileSizeW(@"\\?\" + y, out u); return a == 0xFFFFFFFF && Marshal.GetLastWin32Error() != 0 ? b : ((long)u << 32) + a; }
    public class Dosya { public string Yol; public long Boyut, Yer; public DateTime Tarih; }
    public int EnUzun;   // gorulen en uzun yol
    public class Klasor { public string Yol; public long Boyut; }
    public List<Klasor> Klasorler = new List<Klasor>(); public List<Dosya> Adaylar = new List<Dosya>(); public List<Dosya> Buyukler = new List<Dosya>();
    public long EsikKlasor = 1L << 30, EsikDosya = 1L << 20, EsikBuyuk = 500L << 20;
    public HashSet<string> YasakAd = new HashSet<string>(StringComparer.OrdinalIgnoreCase), YasakYol = new HashSet<string>(StringComparer.OrdinalIgnoreCase), Kisisel = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
    static readonly string[] Paket = { ".dll", ".sys", ".cab", ".cat", ".ocx", ".mui" };
    // Adi baska yeri gosteren baglantilar (junction, symlink) izlenmez; OneDrive klasorleri izlenir.
    static bool Baglanti(Bul v) { return (v.Oz & 0x400) != 0 && (v.Etiket & 0x20000000) != 0; }
    // Windows Sandbox'in sistem klasorune girilmez: orada listelenen her klasoru ve acilan her dosyayi wcifs.sys acik tutar,
    // bellek ancak yeniden baslatinca bosalir (28.12.2026'da olculdu: tarama basina 206.000 kayit, 2 GB).
    const string Katman = @"\ProgramData\Microsoft\Windows\Containers";
    public long Gez(string yol, bool kopya, bool kok) {
        if (yol.EndsWith(Katman, StringComparison.OrdinalIgnoreCase)) return 0;
        Bul v; IntPtr h = FindFirstFileExW(@"\\?\" + yol.TrimEnd('\\') + @"\*", 1, out v, 0, IntPtr.Zero, 2); if (h == new IntPtr(-1)) return 0;
        long t = 0; bool exe = false, dll = false, proje = false; var alt = new List<string>(); var dosya = new List<Dosya>(); string onek = yol.TrimEnd('\\') + "\\";
        do {
            if (v.Ad == "." || v.Ad == "..") continue;
            if (onek.Length + v.Ad.Length > EnUzun) EnUzun = onek.Length + v.Ad.Length;
            if ((v.Oz & 0x10) != 0) { if (!Baglanti(v)) { alt.Add(v.Ad); if (v.Ad == ".git") proje = true; } continue; }
            // Yalniz bulutta duran dosya diskte yer kaplamaz ve acilirsa iner: atlanir.
            if ((v.Oz & (0x400000 | 0x40000 | 0x1000)) != 0 || Baglanti(v)) continue;
            long b = ((long)v.BU << 32) + v.BA, yer = (v.Oz & 0xA00) != 0 ? Yer(onek + v.Ad, b) : b; t += yer; string u = Path.GetExtension(v.Ad).ToLowerInvariant();
            if (u == ".exe") exe = true; else if (u == ".dll") dll = true; else if (v.Ad == "pyvenv.cfg" || v.Ad == "package.json" || u == ".sln") proje = true;
            // Kurulum paketlerinin parcalari kopya sayilmaz; .exe ve .msi ancak adinda kopya izi varsa silinmeye aday olur (Kopya kontrolu).
            if (b >= EsikDosya && Array.IndexOf(Paket, u) < 0) dosya.Add(new Dosya { Yol = onek + v.Ad, Boyut = b, Yer = yer, Tarih = DateTime.FromFileTime(v.Y < 0 || v.Y > 2600000000000000000 ? 0 : v.Y) });
        } while (FindNextFileW(h, out v));
        FindClose(h);
        if (YasakYol.Contains(yol) || ((proje || (exe && dll)) && !kok && !Kisisel.Contains(yol))) kopya = false;
        lock (Buyukler) { foreach (var d in dosya) { if (d.Yer >= EsikBuyuk) Buyukler.Add(d); if (kopya) Adaylar.Add(d); } }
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
$YedekDeseni = 'back.?up|yedek|image'
# Uc disk kontrolu ayni taramayi paylasir. Cikarilabilir suruculere bakilmaz.
function DiskVerisi {
    if ($script:disk) { return $script:disk }
    DiskKoduYukle; $d = New-Object OSysDisk
    $script:suruculer = @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | Where-Object Size)
    foreach ($x in $OzelAtlanan + 'Windows','Program Files','Program Files (x86)','ProgramData','AppData','System Volume Information','Recovery','node_modules','site-packages','__pycache__','steamapps','SteamLibrary','XboxGames','Epic Games','WindowsApps','OSysDoc','uv-cache') { [void]$d.YasakAd.Add($x) }
    foreach ($p in KuruluProgramlar) { if ($p.Konum) { [void]$d.YasakYol.Add($p.Konum) } }
    foreach ($x in 'Desktop','MyDocuments','MyPictures','MyMusic','MyVideos','UserProfile') { [void]$d.Kisisel.Add([Environment]::GetFolderPath($x)) }; [void]$d.Kisisel.Add("$env:USERPROFILE\Downloads")
    $yedek = @($script:suruculer | Where-Object { [regex]::IsMatch("$($_.VolumeName)", $YedekDeseni, 'IgnoreCase, CultureInvariant') } | ForEach-Object DeviceID)
    $d.Tara([string[]]@($script:suruculer.DeviceID), [string[]]$yedek)
    $script:disk = $d; $d
}
function Boy([double]$b) { if ($b -ge 1GB) { "$(($b / 1GB).ToString('N1')) GB" } else { "$(($b / 1MB).ToString('N0')) MB" } }
function DiskSatiri([string]$Tur, [string]$Yol, [string]$Bulgu, [double]$Oran, [string]$Komut) {
    $s = Sonuc $Tur $Bulgu $Komut 'Aç' -Ad $Yol; $s | Add-Member Oran $Oran; $s
}
# Klasor veya dosya satiri: ne oldugunu yazar; silinmesi guvenliyse "Sil", degilse yalniz "Aç" dugmesi tasir.
function YerSatiri([string]$Tur, [string]$Yol, [string]$Bulgu, [double]$Oran) {
    $b = YerBilgisi $Yol; $hedef = $(if ($Tur -eq 'Dosya') { '/select,' }) + '"' + $Yol + '"'; $ac = "Start-Process explorer.exe $(Tirnak $hedef)"
    if (!$b.Sil) { return DiskSatiri $Tur $Yol "$Bulgu. $($b.Not)" $Oran $ac }
    $s = Arac $Tur $Yol "$Bulgu. $($b.Not)" "YerSil $(Tirnak $Yol)" 'Sil'; $s | Add-Member Oran $Oran; $s | Add-Member Ac $ac; $s
}
function Icinde([string]$Alt, [string]$Ust) { $Ust = $Ust.TrimEnd('\'); $Ust -and "$Alt\".StartsWith("$Ust\", 'OrdinalIgnoreCase') }
# Yer kaplayan seyin ne oldugu ve silinip silinemeyecegi. Emin olunmayan yerde Sil dugmesi cikmaz.
# Onbellegin veya derleme klasorunun yalniz bir parcasi silinmez: listede kok klasoru durur.
$ButunKlasor = '^(.:\\.*?(?:pip\\cache|uv\\cache|uv-cache|npm-cache|Yarn\\Cache|\.nuget\\packages|\.gradle\\caches|\.cargo\\registry|go-build|Driver Booster\\Download|\\target(?=\\(?:debug|release)(?:\\|$)))|.:\\uv-cache)(?=\\|$)'
$YerTurleri = @(
    , @('\\\.git(\\|$)', $false, 'Bir projenin geçmişi (git); silinmez.')
    , @('\\(pip\\cache|uv\\cache|uv-cache|npm-cache|Yarn\\Cache|\.nuget\\packages|\.gradle\\caches|\.cargo\\registry|go-build|Driver Booster\\Download)$', $true, 'İndirme önbelleği; silinirse program gerekince yeniden indirir.')
    , @('\\(pip\\cache|uv\\cache|uv-cache|npm-cache|Yarn\\Cache|\.nuget\\packages|\.gradle\\caches|\.cargo\\registry|go-build|Driver Booster\\Download)\\', $false, 'İndirme önbelleğinin parçası; önbellek klasörünün satırından sil.')
    , @('^.:\\\$Recycle\.Bin', $false, 'Geri Dönüşüm Kutusu; boşaltmak için masaüstündeki simgesine sağ tıkla.')
    , @('^.:\\(Windows(\.old)?|Recovery|Boot|EFI|PerfLogs|System Volume Information|\$[^\\]*)(\\|$)|^.:\\(pagefile|hiberfil|swapfile)\.sys$', $false, 'Windows''un kendi dosyası; silinmez.')
    , @('\\(steamapps|SteamLibrary|XboxGames|Epic Games|WindowsApps)(\\|$)', $false, 'Oyun veya Mağaza programı; kendi uygulamasından kaldır.')
    , @('^.:\\(Program Files( \(x86\))?|ProgramData)(\\|$)', $false, 'Program dosyası; buradan silinmez.')
    , @('\\AppData\\Local\\(Temp|NVIDIA\\DXCache)(\\|$)', $false, 'Geçici dosyalar; Temizlik menüsünden temizle.')
    , @('\\(\.ollama|\.lmstudio|huggingface)(\\|$)', $false, 'Yapay zekâ modelleri; kendi programından sil.')
    , @('\\AppData(\\|$)|^.:\\Users\\[^\\]+\\\.', $false, 'Bir programın verisi; ayar veya kayıt içerebilir, buradan silinmez.')
    , @('\\(node_modules|site-packages)(\\|$)', $true, 'Bir projenin parçası; silinirse o proje çalışmaz.')
    , @('\\(dist|build|target)$', $true, 'Derleme çıktısı olabilir; projen yeniden üretebiliyorsa silinebilir.')
    , @('\.(gguf|safetensors)$', $true, 'Yapay zekâ modeli; silersen yeniden indirmen gerekir.')
    , @('\.(vhdx?|vmdk|vdi|qcow2)$', $true, 'Sanal makine diski; içinde dosyaların olabilir.')
    , @('', $true, 'Senin dosyan olabilir; silmeden önce açıp bak.'))
function YerBilgisi([string]$Yol) {
    if (!$script:yerAna) {
        $script:yerProgram = @(KuruluProgramlar | Where-Object { $_.Konum.Length -gt 3 })
        $script:yerYedek = @(Get-CimInstance Win32_LogicalDisk | Where-Object { [regex]::IsMatch("$($_.VolumeName)", $YedekDeseni, 'IgnoreCase, CultureInvariant') } | ForEach-Object DeviceID)
        $script:yerProfil = YolDuzelt $env:USERPROFILE
        $script:yerAna = @(@('Desktop','MyDocuments','MyPictures','MyMusic','MyVideos' | ForEach-Object { [Environment]::GetFolderPath($_) }) + $env:USERPROFILE, "$env:USERPROFILE\Downloads", $env:OneDrive, $env:LOCALAPPDATA, $PSScriptRoot | Where-Object { $_ } | ForEach-Object { YolDuzelt $_ })
    }
    $hayir = { param($n) [pscustomobject]@{ Sil = $false; Not = $n } }
    if ($script:yerAna | Where-Object { Icinde $_ $Yol }) { return & $hayir 'Ana klasör; içindekilere ayrı ayrı bak.' }
    if (Icinde $Yol $PSScriptRoot) { return & $hayir 'OSysDoc''un kendi dosyası; silinmez.' }
    if ($Yol.Substring(0, 2) -in $script:yerYedek -or ($Yol.Split('\') | Where-Object { $_ -in $OzelAtlanan })) { return & $hayir 'Yedek veya korunan klasör; buradan silinmez.' }
    if ($p = $script:yerProgram | Where-Object { Icinde $Yol $_.Konum } | Select-Object -First 1) { return & $hayir "Kurulu program: $($p.Ad). Programlar menüsünden kaldır." }
    if ($p = $script:yerProgram | Where-Object { Icinde $_.Konum $Yol } | Select-Object -First 1) { return & $hayir "İçinde kurulu program var: $($p.Ad). Silinmez." }
    $t = $YerTurleri | Where-Object { [regex]::IsMatch($Yol, $_[0], 'IgnoreCase, CultureInvariant') } | Select-Object -First 1
    if ($t[1] -and [regex]::IsMatch($Yol, '^.:\\Users(\\|$)', 'IgnoreCase, CultureInvariant') -and !(Icinde $Yol $script:yerProfil)) { return & $hayir 'Başka bir kullanıcının dosyası; buradan silinmez.' }
    [pscustomobject]@{ Sil = $t[1]; Not = "$($t[2])$(if ($t[1] -and $env:OneDrive -and (Icinde $Yol (YolDuzelt $env:OneDrive))) { ' Buluttan da silinir (OneDrive).' })" }
}
# Onarim penceresinde calisir. Her sey yeniden denetlenir; kutuya sigmayan silinmez, cunku Windows onu kalici silerdi.
function YerSil([string]$Yol) {
    $o = Get-Item -LiteralPath $Yol -Force -ErrorAction SilentlyContinue
    if (!$o) { throw (Cevir 'Artık yerinde yok.') }
    if (!(YerBilgisi $Yol).Sil -or ($o.Attributes -band [IO.FileAttributes]::ReparsePoint -and $o.LinkType) -or ((HavuzKilidiAktif) -and (KilitliMi $Yol))) { throw (Cevir 'Bu öge korunuyor; silinmedi.') }
    $klasor = $o -is [IO.DirectoryInfo]; $uzun = $Yol.Length
    if ($klasor) { DiskKoduYukle; $d = New-Object OSysDisk; [void]$d.Gez($Yol, $false, $true); $uzun = [Math]::Max($uzun, $d.EnUzun); $mb = KlasorMB $Yol } else { $mb = $o.Length / 1MB }
    if ($uzun -ge 260) { throw (Cevir 'İçinde yolu çok uzun dosya var; Geri Dönüşüm Kutusu bunu alamaz. Klasörü elle sil.') }
    # Kutu dolarsa Windows en eski silinenleri kalici siler; onlara da dokunulmasin.
    $kutu = "$($Yol.Substring(0, 2))\`$Recycle.Bin\$([Security.Principal.WindowsIdentity]::GetCurrent().User.Value)"
    if (Test-Path -LiteralPath $kutu) { $mb += KlasorMB $kutu }
    if (!(KutuyaSigar $Yol $mb)) { throw (Cevir 'Geri Dönüşüm Kutusu''na sığmıyor. Önce kutuyu boşalt ya da elle sil.') }
    Add-Type -AssemblyName Microsoft.VisualBasic
    if ($klasor) { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($Yol, 'OnlyErrorDialogs', 'SendToRecycleBin', 'DoNothing') }
    else { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($Yol, 'OnlyErrorDialogs', 'SendToRecycleBin', 'DoNothing') }
    if (Test-Path -LiteralPath $Yol) { throw (Cevir 'Tamamı silinemedi; içindeki bir dosya açık olabilir.') }
    Write-Host (Cevir "Geri Dönüşüm Kutusu'na gönderildi: $Yol") -ForegroundColor Green
}
# Silinecek dosya Geri Donusum Kutusu'na sigmiyorsa Windows onu kalici siler; boyle dosya atlanir.
function KutuyaSigar([string]$Yol, [double]$MB = [IO.FileInfo]::new($Yol).Length / 1MB) {
    $k = (Get-CimInstance Win32_Volume -Filter "DriveLetter='$($Yol.Substring(0, 2))'").DeviceID -replace '^.*(\{[^}]+\}).*$', '$1'
    $a = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\BitBucket\Volume\$k"; $en = Deger $a MaxCapacity
    if ((Deger $a NukeOnDelete) -eq 1 -or !$en) { return $false }
    $MB -lt $en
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
    $sorun = 0; $okunan = 0; $d = @(Get-PhysicalDisk)
    if (!$d) { return Sonuc 'Bilinmiyor' 'Disk listesi okunamadı.' }
    foreach ($x in $d) {
        $r = $x | Get-StorageReliabilityCounter -ErrorAction SilentlyContinue
        if (!$r) { continue }
        $okunan++; $m = @(); $agir = $false
        if ($r.Wear -ge 80) { $m += "aşınma %$($r.Wear)"; $agir = $r.Wear -ge 95 }
        if ($r.Temperature -ge 70) { $m += "sıcaklık $($r.Temperature)°C" }
        if ($r.ReadErrorsUncorrected -gt 0) { $m += "$($r.ReadErrorsUncorrected) düzeltilemeyen okuma hatası"; $agir = $true }
        if ($m) { $sorun++; Sonuc $(if ($agir) {'Kötü'} else {'Orta'}) "$($m -join ', '). Yedek al; komutla onarılamaz." -Ad $x.FriendlyName }
    }
    if (!$okunan) { Sonuc 'Bilinmiyor' 'Diskler aşınma ve sıcaklık bilgisi vermiyor.' }
    elseif (!$sorun) { Sonuc 'İyi' 'Disklerin bildirdiği değerlerde sorun yok.' } } }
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
@{ Id='BelgeYedegi'; Kategori='Disk ve Depolama'; Ad='Belgelerin yedeği'; Tara={
    $belge = [Environment]::GetFolderPath('MyDocuments')
    if ($env:OneDrive -and $belge.StartsWith($env:OneDrive, 'OrdinalIgnoreCase')) { return Sonuc 'İyi' "Belgeler OneDrive'a yedekleniyor." }
    if (Test-Path "$env:LOCALAPPDATA\Microsoft\Windows\FileHistory\Configuration\Config*.xml") { return Sonuc 'İyi' 'Dosya Geçmişi açık.' }
    Sonuc 'Orta' "Belgeler klasörü OneDrive veya Dosya Geçmişi ile yedeklenmiyor; disk bozulursa kaybolur. Başka yolla yedekliyorsan yoksayabilirsin." 'Start-Process ms-settings:backup' 'Aç' } }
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
    # WuHata onarimi bu klasoru silmez, kenara ayirir; birkac GB tutabilir.
    if ($e = @(Get-ChildItem $env:windir -Directory -Filter 'SoftwareDistribution.eski-*' | ForEach-Object FullName)) { CopSonuc 'Eski güncelleme dosyaları' $e 50 'Güncelleme onarımının kenara ayırdığı dosyalar; Windows yenilerini oluşturdu. Silinen geri gelmez.' | Where-Object Derece -ne 'İyi' }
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
                $sorun++; Sonuc 'İyi' "Program silinmiş, kaydı kalmış: $exe. Zararı yoktur, silmek bilgisayarı hızlandırmaz. Önce yedeği alınır." "reg export $(Tirnak $a.Name) $(Tirnak $yedek) /y; if (`$LASTEXITCODE -eq 0) { Remove-Item -LiteralPath $(Tirnak "Registry::$($a.Name)") -Recurse }" -Ad "Artık kayıt: $ad"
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

@{ Id='ProgGuncel'; Kategori='Güncellemeler: winget deposundan. Güncelleyince programın lisans koşullarını kabul etmiş olursun'; Ad='Program sürümleri'; Arac=$true; Tara={
    if (!(Get-Command winget -CommandType Application -ErrorAction SilentlyContinue)) {
        return Sonuc 'Bilgi' "Program güncellemeleri için winget gerekir. Microsoft Store'dan App Installer'ı kur." "Start-Process 'ms-windows-store://pdp/?productid=9NBLGGH4NNS1'" 'Aç' }
    $kurulu = @(KuruluProgramlar); $olu = @(WingetOluKayitlar); $yeniler = @()
    foreach ($p in WingetSatirlari ((WingetListe) -split "`r?`n") | Sort-Object Ad) {
        # winget surumu bilmiyorsa "< yeni" yazar; gercek numara kayit defterindedir. Yenisi yan yana kuruluysa guncelleme yoktur;
        # kayittaki numara baska bicimdeyse (Python 3.13.15 -> 3.13.15150.0) karsilastirilmaz.
        $ayni = @($kurulu | Where-Object Ad -eq $p.Ad); $surum = if ($p.Surum -like '<*' -and $ayni) { $ayni[0].Surum } else { $p.Surum }
        if ($ayni.Surum -contains $surum -and ($ayni | Where-Object { !(SurumBuyuk $p.Yeni $_.Surum) })) { continue }
        $yeniler += $p.Ad
        if ($p.Kimlik -in $olu.Kimlik) {
            $yer = Get-Command "$(AdSade $p.Ad).exe" -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source
            Arac 'Eski kayıt' $p.Ad "winget $surum kurulu sanıyor ama dosyaları silinmiş; yalnız kaydı kalmış. Elle kurduğun başka bir sürüm varsa ona dokunulmaz.$(if ($yer) { "`nKullandığın dosya: $yer" })" "WingetKaydiSil $(Tirnak $p.Kimlik)" 'Kaydı Sil'; continue
        }
        if ($p.Kimlik -match '^(EpicGames\.EpicGamesLauncher|Google\.PlayGames|Ubisoft\.Connect|Valve\.Steam)$') { Arac 'Bilgi' $p.Ad "$surum kurulu, depoda $($p.Yeni) var. Bu program açılınca kendini günceller; numaraları farklı sayılabilir."; continue }
        $s = Arac 'Yeni sürüm' $p.Ad "$surum kurulu, $($p.Yeni) çıktı. Açıksa önce programı kapat." "ProgramGuncelle $(Tirnak $p.Kimlik)" 'Güncelle'
        if ((HavuzKilidiAktif) -and ($p.Kimlik -match '^Python\.(Python\.3\.11|Launcher)$|VCRedist\.2015')) { $s.Komut = ''; $s.Tur = 'Kilitli'; $s.Bulgu += ' Havuz dönemi bitene kadar kilitli.' }
        $s
    }
    # winget'in eslestirdigi programlarin adlari (ilk sutun). Eslesmeyenler depoda adi ve yayincisiyla aranir.
    $l = @((WingetListe 'list') -split "`r?`n" | ForEach-Object { $_.Split("`r")[-1] }); $c = 1; while ($c -lt $l.Count -and $l[$c] -notmatch '^-{10,}$') { $c++ }
    if ($c -ge $l.Count) { throw 'winget yanıt vermedi.' }
    $en = [regex]::Match($l[$c - 1], '^\S+\s+').Length; $eslesen = @($l | Select-Object -Skip ($c + 1) | Where-Object { $_.Length -gt $en } | ForEach-Object { $_.Substring(0, $en).Trim() }); $yok = @(); $guncel = 0
    foreach ($p in $kurulu | Where-Object { $_.Ad -notmatch $PaylasilanDesen } | Sort-Object Ad -Unique) {
        if ($p.Ad -in $eslesen) { if ($p.Ad -notin $yeniler) { $guncel++ }; continue }
        if (!($d = DepodaBul $p)) { $yok += $p.Ad } elseif (SurumBuyuk $d.Surum $p.Surum) { Arac 'Yeni sürüm' $p.Ad "$($p.Surum) kurulu, $($d.Surum) çıktı. winget bu kurulumu güncelleyemez; programın kendi içinden veya sitesinden güncelle." } else { $guncel++ }
    }
    Arac 'Bilgi' "Güncel programlar: $guncel" 'Depodaki son sürüm kurulu. Store uygulamalarını Microsoft Store günceller.'
    if ($yok) { Arac 'Bilgi' "Denetlenemeyen programlar: $($yok.Count)" "winget deposunda yoklar; yeni sürümlerine kendi içlerinden veya sitelerinden bak." | Add-Member Liste $yok -PassThru } } }
@{ Id='Sikayet'; Kategori='Ne Sorunun Var?'; Ad='Şikâyetler'; Arac=$true; Tara={
    foreach ($x in $Sikayetler) {
        $s = Sonuc 'Sor' (@($Kontroller | Where-Object { $_.Id -in $x.Idler } | ForEach-Object { Cevir $_.Ad }) -join ', ') "SikayetBak '$($x.Id)'" 'Aç' -Ad $x.Ad
        $s | Add-Member Dugme 'Bak'; $s
    } } }
@{ Id='Degisim'; Kategori='Ne Değişti?'; Ad='Son 30 günün değişiklikleri ve hataları'; Arac=$true; Tara={
    $b = (Get-Date).AddDays(-30); $sorun = New-Object Collections.Generic.List[object]; $degisen = New-Object Collections.Generic.List[object]
    function Ekle($Nereye, [datetime]$Z, [string]$Tur, [string]$Ne) { $Nereye.Add([pscustomobject]@{ Z = $Z; Gun = $Z.Date; Tur = $Tur; Ne = $Ne.Replace('&&', '&') }) }
    foreach ($o in Olaylar System 'Microsoft-Windows-WER-SystemErrorReporting' 1001 $b) { Ekle $sorun $o.TimeCreated 'Mavi ekran' $(if ("$($o.Properties[0].Value)" -match '0x0*([0-9a-f]+)') { "0x$($Matches[1].ToUpper())" }) }
    foreach ($o in Olaylar System 'Microsoft-Windows-Kernel-Power' 41 $b) { Ekle $sorun $o.TimeCreated 'Beklenmedik kapanma' '' }
    foreach ($o in Olaylar System Display 4101 $b) { Ekle $sorun $o.TimeCreated 'Ekran sürücüsü çöktü' '' }
    foreach ($x in Olaylar Application 'Application Error' 1000 $b | Group-Object { "$($_.TimeCreated.Date) $($_.Properties[0].Value)" } | Where-Object Count -ge 3) { Ekle $sorun $x.Group[-1].TimeCreated 'Çöken program' "$($x.Group[0].Properties[0].Value)" }
    # Store uygulamalari ve gunluk virus tanimlari sayilmaz.
    foreach ($o in Olaylar System 'Microsoft-Windows-WindowsUpdateClient' 19 $b) { $ad = "$($o.Properties[0].Value)"; if ($ad -notmatch '^[0-9A-Z]{12}-|KB2267602') { Ekle $degisen $o.TimeCreated 'Windows güncellemesi' $ad } }
    $msi = @(Olaylar Application MsiInstaller 1033 $b | Where-Object { "$($_.Properties[3].Value)" -eq '0' }); foreach ($o in $msi) { Ekle $degisen $o.TimeCreated 'Kurulan program' "$($o.Properties[0].Value) $($o.Properties[1].Value)" }
    foreach ($o in Olaylar Application MsiInstaller 1034 $b | Where-Object { "$($_.Properties[3].Value)" -eq '0' }) { Ekle $degisen $o.TimeCreated 'Kaldırılan program' "$($o.Properties[0].Value)" }
    foreach ($p in KuruluProgramlar | Where-Object { !$_.Msi -and $_.Tarih -match '^\d{8}$' }) { $z = [datetime]::MinValue; if ([datetime]::TryParseExact($p.Tarih, 'yyyyMMdd', [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$z) -and $z -ge $b.Date) { Ekle $degisen $z 'Kurulan program' $p.Ad } }
    $aygit = @{}; foreach ($x in Get-CimInstance Win32_PnPSignedDriver -Property DeviceName, InfName) { if ($x.InfName -and $x.DeviceName -and !$aygit[$x.InfName]) { $aygit[$x.InfName] = $x.DeviceName } }
    foreach ($o in Olaylar 'Microsoft-Windows-Kernel-PnP/Configuration' 'Microsoft-Windows-Kernel-PnP' 400 $b) {
        $v = @{}; foreach ($x in ([xml]$o.ToXml()).Event.EventData.Data) { $v[$x.Name] = $x.'#text' }
        if ("$($v.DriverName)" -like 'oem*') { Ekle $degisen $o.TimeCreated 'Yeni sürücü' "$(if ($aygit[$v.DriverName]) { $aygit[$v.DriverName] } else { $v.DriverProvider }) $($v.DriverVersion)" }
    }
    function Liste($l) { $a = @($l.Ne | Select-Object -Unique); "$(($a | Select-Object -First 8) -join ', ')$(if ($a.Count -gt 8) { " +$($a.Count - 8)" })" }
    if (!$sorun.Count) { Arac 'Bilgi' 'Çökme yok' 'Son 30 günde mavi ekran, ani kapanma veya sık çöken program yok.' }
    foreach ($gun in @(@($sorun; $degisen) | ForEach-Object Gun | Sort-Object -Descending -Unique)) {
        $s = @($sorun | Where-Object Gun -eq $gun); $n = @($degisen | Where-Object Gun -eq $gun)
        if ($s) {
            $ilk = ($s | Sort-Object Z)[0].Z; $once = @($degisen | Where-Object { $_.Z -le $ilk -and $_.Z -ge $ilk.AddDays(-3) } | Sort-Object { [array]::IndexOf(@('Yeni sürücü','Windows güncellemesi','Kurulan program','Kaldırılan program'), $_.Tur) }, @{ Expression = 'Z'; Descending = $true })
            $m = @(foreach ($x in $s | Group-Object Tur) { "$($x.Name) ($($x.Count))$(if ($y = Liste ($x.Group | Where-Object Ne)) { ": $y" })" }) + $(if ($once) { "Önceki 3 günde değişenler: $(Liste $once)"; 'Aynı günlere denk gelmesi kesin kanıt değildir, ilk bakılacak yerdir.' } else { 'Önceki 3 günde kayıtlı bir değişiklik yok; donanımı ve ısınmayı kontrol et.' })
            Sonuc 'Sorun' ($m -join "`n") 'Start-Process perfmon.exe /rel' 'Aç' -Ad $gun.ToString('dd.MM.yyyy')
        }
        if ($n) { Arac 'Değişiklik' $gun.ToString('dd.MM.yyyy') (@(foreach ($x in $n | Group-Object Tur) { "$($x.Name): $(Liste $x.Group)" }) -join "`n") }
    } } }
@{ Id='Donanim'; Kategori='Donanım'; Ad='Donanım bilgisi'; Arac=$true; Tara={
    $c = Get-CimInstance Win32_Processor | Select-Object -First 1; Arac 'Bilgi' 'İşlemci' "$($c.Name.Trim())`n$($c.NumberOfCores) çekirdek, $($c.NumberOfLogicalProcessors) iş parçacığı"
    $r = @(Get-CimInstance Win32_PhysicalMemory)
    if ($r) {
        $hiz = ($r.ConfiguredClockSpeed | Measure-Object -Minimum).Minimum; $olasi = ($r.Speed | Measure-Object -Minimum).Minimum
        Arac 'Bilgi' 'Bellek (RAM)' "$([Math]::Round(($r.Capacity | Measure-Object -Sum).Sum / 1GB)) GB, $($r.Count) parça$(if ($hiz) { ", $hiz MT/s" })`n$(($r | ForEach-Object { "$($_.Manufacturer) $($_.PartNumber)".Trim() } | Select-Object -Unique) -join ', ')$(if ($hiz -and $olasi -gt $hiz) { "`nBellek $olasi MT/s hızı destekliyor ama daha yavaş çalışıyor; BIOS'taki XMP veya EXPO ayarına bak." })"
    }
    $vram = @{}; foreach ($k in Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}' -ErrorAction SilentlyContinue | Where-Object PSChildName -match '^\d{4}$') { if ($v = $k.GetValue('HardwareInformation.qwMemorySize')) { $vram["$($k.GetValue('DriverDesc'))"] = [Math]::Round($v / 1GB) } }
    foreach ($e in Get-CimInstance Win32_VideoController | Where-Object { $_.PNPDeviceID -like 'PCI\*' }) {
        # Sicaklik yalniz okunur; havuz kosarken ekran kartina soru sorulmaz.
        $isi = if ($e.PNPDeviceID -like 'PCI\VEN_10DE*' -and !(HavuzKosuyorMu) -and (Get-Command nvidia-smi.exe -ErrorAction SilentlyContinue)) { "$(nvidia-smi.exe --query-gpu=temperature.gpu --format=csv,noheader 2>$null | Select-Object -First 1)" }
        $s = Arac 'Bilgi' 'Ekran kartı' "$($e.Name)$(if ($vram[$e.Name]) { ", $($vram[$e.Name]) GB" })`nsürüm $($e.DriverVersion)$(if ($isi -match '^\d+$') { "`nsıcaklık $isi°C" })"; $s
    }
    foreach ($x in Get-PhysicalDisk | Sort-Object DeviceId) {
        $g = $x | Get-StorageReliabilityCounter -ErrorAction SilentlyContinue
        $m = @("$($x.FriendlyName), $([Math]::Round($x.Size / 1GB)) GB, $($x.BusType) $(if ($x.MediaType -ne 'Unspecified') { $x.MediaType })".Trim(); if ($g.Temperature) { "sıcaklık $($g.Temperature)°C" }; if ($null -ne $g.Wear -and $x.MediaType -eq 'SSD') { "aşınma %$($g.Wear)" }; if ($g.PowerOnHours) { "$($g.PowerOnHours) saat çalışmış" })
        Arac 'Bilgi' "Disk $($x.DeviceId)" ($m -join "`n")
    }
    $a = Get-CimInstance Win32_BaseBoard | Select-Object -First 1; $i = Get-CimInstance Win32_BIOS; Arac 'Bilgi' 'Anakart' "$($a.Manufacturer) $($a.Product)`nBIOS $($i.SMBIOSBIOSVersion), $(if ($i.ReleaseDate) { $i.ReleaseDate.ToString('dd.MM.yyyy') })"
    $ilk = @(Get-CimInstance -Namespace root\wmi BatteryStaticData -ErrorAction SilentlyContinue)[0].DesignedCapacity; $dolu = @(Get-CimInstance -Namespace root\wmi BatteryFullChargedCapacity -ErrorAction SilentlyContinue)[0].FullChargedCapacity
    if ($ilk -and $dolu) { $y = [Math]::Min(100, [Math]::Round(100 * $dolu / $ilk)); Arac 'Bilgi' 'Pil' "Pil ilk günkü gücünün %$y kadarını tutuyor.$(if ($y -lt 60) { ' Değiştirme zamanı gelmiş olabilir.' })" }
    Arac 'Bilgi' 'İşlemci sıcaklığı' 'Windows bunu güvenilir biçimde vermez; özel sürücü kurmadan okunamaz.' } }
@{ Id='BellekProgram'; Kategori='Bellek'; Ad='Belleği kullanan programlar'; Arac=$true; Tara={
    $o = Get-CimInstance Win32_OperatingSystem
    Arac 'Bilgi' 'Bellek (RAM)' ('{0:N1} GB belleğin {1:N1} GB kadarı boş.' -f ($o.TotalVisibleMemorySize / 1MB), ($o.FreePhysicalMemory / 1MB))
    # Gorev Yoneticisi'nin gosterdigi sayi: yalniz o programa ait bellek. Buyuk dosyayi bellege esleyen program (yerel yapay zeka gibi) orada az gorunur; onda toplam sayilir.
    $bayt = @{}; foreach ($x in Get-CimInstance Win32_PerfRawData_PerfProc_Process -Property IDProcess, WorkingSetPrivate) { $bayt[[int]$x.IDProcess] = [double]$x.WorkingSetPrivate }
    $oturum = (Get-Process -Id $PID).SessionId
    $g = Get-Process | Where-Object Id -gt 0 | Group-Object { if ($_.Path) { $_.Path } else { $_.Name } } | ForEach-Object { [pscustomobject]@{ Yol = $_.Name; L = $_.Group; Bayt = ($_.Group | ForEach-Object { if ($_.WorkingSet64 - $bayt[$_.Id] -gt 1GB) { $_.WorkingSet64 } else { $bayt[$_.Id] } } | Measure-Object -Sum).Sum } }
    foreach ($x in $g | Where-Object Bayt -ge 200MB | Sort-Object Bayt -Descending | Select-Object -First 20) {
        $p = $x.L[0]; $ad = if ($p.Path -and "$($p.Description)".Trim()) { $p.Description.Trim() } else { $p.Name }
        # Python ve Java baska programlari calistirir; hangisinin kapanacagi pencere adindan anlasilir.
        if ($p.Name -match '^(python|java)w?$' -and ($pencere = @($x.L.MainWindowTitle | Where-Object { $_ }) -join ', ')) { $ad += " ($pencere)" }
        $m = "$(if ($x.Bayt -ge 1GB) { '{0:N1} GB' -f ($x.Bayt / 1GB) } else { '{0:N0} MB' -f ($x.Bayt / 1MB) }) kullanıyor, $($x.L.Count) işlem."
        if ("$($p.Path)".StartsWith("$env:windir\", 'OrdinalIgnoreCase') -or !($x.L.SessionId -ne 0)) { Arac 'Program' $ad "$m Windows'un parçası veya arka plan hizmeti; buradan kapatılmaz." }
        elseif ($x.L | Where-Object { $_.SessionId -eq $oturum -and $_.MainWindowHandle -ne 0 }) { Arac 'Program' $ad $m "BellekKapat $(Tirnak $x.Yol)" 'Programı Kapat' }
        else { Arac 'Program' $ad "$m Kendi penceresinden veya simgesinden kapat." }
    } } }
@{ Id='AgProgram'; Kategori='Güvenlik Duvarı: engellenen program internete çıkamaz ve kendini güncelleyemez; engeli buradan kaldırabilirsin'; Ad='İnternete bağlanan programlar'; Arac=$true; Tara={
    if (Get-NetFirewallProfile -PolicyStore ActiveStore | Where-Object { "$($_.Enabled)" -ne 'True' }) { Arac 'Dikkat' 'Windows güvenlik duvarı kapalı' 'Kapalı olduğu sürece buradaki engeller çalışmaz.' }
    $engelli = @(Get-NetFirewallRule -Group OSysDoc -ErrorAction SilentlyContinue | ForEach-Object Description | Sort-Object -Unique)
    foreach ($y in $engelli) { Arac 'Engelli' ([IO.Path]::GetFileName($y)) $y "ProgramaIzinVer $(Tirnak $y)" 'İzin Ver' }
    $yol = @{}; foreach ($p in Get-CimInstance Win32_Process -Property ProcessId, ExecutablePath) { $yol[[int]$p.ProcessId] = $p.ExecutablePath }
    $bagli = Get-NetTCPConnection -State Established -ErrorAction SilentlyContinue | Where-Object { $_.RemoteAddress -notmatch '^(127\.|::1$)' } | ForEach-Object { if ($y = $yol[[int]$_.OwningProcess]) { GercekYol $y } } |
        Where-Object { $_ -notin $engelli -and !$_.StartsWith("$env:windir\", 'OrdinalIgnoreCase') } | Group-Object | Sort-Object { [IO.Path]::GetFileName($_.Name) }
    foreach ($g in $bagli) {
        $s = Arac 'Bağlı' $(if ($a = "$((Get-Item -LiteralPath $g.Name -ErrorAction Ignore).VersionInfo.FileDescription)".Trim()) { $a } else { [IO.Path]::GetFileName($g.Name) }) "$($g.Count) açık bağlantı`n$($g.Name)" "ProgramEngelle $(Tirnak $g.Name)" 'Engelle'
        if (AgKilitli $g.Name) { $s.Komut = ''; $s.Tur = 'Kilitli' }
        $s
    }
    Arac 'Seç' 'Listede olmayan bir program' "Liste yalnız şu an bağlı olanları gösterir; Windows'un kendi hizmetleri gösterilmez. Başka bir programın .exe dosyasını kendin seçebilirsin." 'ProgramSecEngelle' 'Engelle' } }
@{ Id='SurucuYedek'; Kategori='Geri Al'; Ad='Sürücü yedeği'; Arac=$true; Tara={
    $n = @(Get-ChildItem -LiteralPath $KayitKlasoru -Filter 'surucu-tumu-*' -Directory -ErrorAction SilentlyContinue).Count
    Arac 'Yedek' "Bütün sürücüler: $n yedek" "Üretici sürücülerinin tamamını Kayıtlar klasörüne kopyalar; birkaç GB tutabilir. Windows'u yeniden kurmadan önce işe yarar." 'SuruculeriYedekle' 'Yedekle' } }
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
    foreach ($f in Get-ChildItem -LiteralPath $KayitKlasoru -Filter 'surucu-tumu-*' -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending) {
        $say++; Sonuc 'Yedek' "$((KlasorMB $f.FullName).ToString('N0')) MB. Klasörü USB belleğe kopyala. Yeni Windows'ta Aygıt Yöneticisi > Sürücüyü güncelleştir adımında bu klasörü göster." "Start-Process explorer.exe $(Tirnak "`"$($f.FullName)`"")" 'Aç' -Ad "Bütün sürücüler ($(& $tarih $f.Name))"
    }
    # Windows'u geri yuklemek, havuz icin dondurulan ayarlari da degistirebilir.
    if ($YoneticiMi -and !(HavuzKilidiAktif)) {
        $n = @(Get-ComputerRestorePoint -ErrorAction SilentlyContinue).Count
        if ($n) { $say++; Sonuc 'Windows' "$n geri yükleme noktası var. Bir onarım Windows'u bozduysa önceki güne dönmek için kullan; dosyaların kalır, sonradan kurulan programlar kalkar." 'Start-Process rstrui.exe' 'Aç' -Ad 'Sistem geri yükleme' }
    }
    if (!$say) { Arac 'Yedek' 'Henüz yedek yok' 'Program bir kaydı silmeden veya bir sürücüyü değiştirmeden önce yedeğini alır; yedekler burada görünür.' } } }
@{ Id='DiskKlasor'; Kategori='Disk: En çok yer kaplayan klasörler'; Ad='Klasör boyutları'; Arac=$true; Istek=$true; Tara={
    $d = DiskVerisi
    foreach ($s in $script:suruculer) { $dolu = $s.Size - $s.FreeSpace; DiskSatiri 'Sürücü' "$($s.DeviceID) $($s.VolumeName)" "$(Boy $dolu) dolu, $(Boy $s.FreeSpace) boş$(if ($k = $d.Klasorler | Where-Object Yol -eq "$($s.DeviceID)\Windows") { ". Windows klasörü: $(Boy $k.Boyut)" })" ($dolu / $s.Size) "Start-Process explorer.exe '$($s.DeviceID)\'" }
    # Buyuklugu tek bir alt klasorden gelen ust klasor yerine o alt klasor gosterilir.
    $l = @($d.Klasorler | Sort-Object Boyut -Descending); $alt = @{}
    foreach ($k in $l) { $u = [IO.Path]::GetDirectoryName($k.Yol); $alt[$u] = $k.Boyut + $alt[$u] }
    foreach ($k in $l) { $m = [regex]::Match($k.Yol, $ButunKlasor, 'IgnoreCase, CultureInvariant').Value; if ($m) { if ($m -ne $k.Yol) { $alt[$k.Yol] = $k.Boyut }; $alt[$m] = 0 } }
    # Windows klasoru listeye girmez; once Windows'un kurulu oldugu surucu, sonra otekiler gelir.
    $l = @($l | Where-Object { $alt[$_.Yol] -lt $_.Boyut * .5 -and !(Icinde $_.Yol $env:windir) })
    foreach ($k in @($l | Where-Object { Icinde $_.Yol $env:SystemDrive } | Select-Object -First 40) + @($l | Where-Object { !(Icinde $_.Yol $env:SystemDrive) } | Select-Object -First 40)) {
        $s = $script:suruculer | Where-Object DeviceID -eq $k.Yol.Substring(0, 2); $o = $k.Boyut / $s.Size
        YerSatiri 'Klasör' $k.Yol "$(Boy $k.Boyut), sürücünün %$([Math]::Max(1, [Math]::Round($o * 100))) kadarı" $o
    } } }
@{ Id='DiskDosya'; Kategori='Disk: En büyük dosyalar'; Ad='Büyük dosyalar'; Arac=$true; Istek=$true; Tara={
    $l = @((DiskVerisi).Buyukler | Sort-Object Yer -Descending); $c = @($l | Where-Object { Icinde $_.Yol $env:SystemDrive })
    foreach ($f in @($c | Select-Object -First 25) + @($l | Where-Object { !(Icinde $_.Yol $env:SystemDrive) } | Select-Object -First 25)) { YerSatiri 'Dosya' $f.Yol "$(Boy $f.Yer), son değişiklik $($f.Tarih.ToString('dd.MM.yyyy'))" ($f.Yer / $l[0].Yer) } } }
@{ Id='Kopya'; Kategori='Disk: Aynı dosyanın kopyaları'; Ad='Kopya dosyalar'; Arac=$true; Istek=$true; Tara={
    $n = 0; $onedrive = "$env:OneDrive\"
    foreach ($g in (DiskVerisi).Kopyalar() | Sort-Object { $_[0].Boyut * ($_.Count - 1) } -Descending) {
        $kalan, $diger = $g | Sort-Object { KopyaPuani $_ }, Tarih, { $_.Yol.Length }
        foreach ($f in $diger) {
            if ([IO.Path]::GetExtension($f.Yol) -in '.exe', '.msi' -and ((KopyaPuani $f) -band 4) -eq 0) { continue }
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
@{ Id='BellekSizinti'; Kategori='Kararlılık ve Performans'; Ad='Windows''un tuttuğu bellek'; Tara={
    # Surucunun geri vermedigi bellek hicbir programda gorunmez, yalniz bu toplamda birikir.
    $b = Get-CimInstance Win32_PerfRawData_PerfOS_Memory; $gb = ($b.PoolPagedBytes + $b.PoolNonpagedBytes) / 1GB
    $y = 100 * $gb / ((Get-CimInstance Win32_OperatingSystem).TotalVisibleMemorySize / 1MB)
    if (!$gb) { return Sonuc 'Bilinmiyor' 'Windows bellek bilgisini vermedi.' }
    if ($gb -lt 2 -or $y -lt 15) { return Sonuc 'İyi' ('Windows''un kendisi {0:N1} GB kullanıyor; olağan.' -f $gb) }
    Sonuc $(if ($y -ge 35) {'Kötü'} else {'Orta'}) ('Windows''un kendisi {0:N1} GB tutuyor (belleğin %{1:N0} kadarı). Bir sürücü belleği geri vermiyor olabilir; yeniden başlatınca boşalır. Açık işlerini kaydet.' -f $gb, $y) 'shutdown /r /t 60; $global:OSysYeniden = $true' } }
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
# ---------------------------------------------------------------- SORULUNCA: yalniz "Ne Sorunun Var?" menusunden calisir
@{ Id='Ses'; Kategori='Ses, Kamera ve Yazıcı'; Ad='Ses çıkışı'; Sorulunca=$true; Tara={
    $l = @(SesUclari Render); $kapali = @($l | Where-Object Durum -eq 2)
    if (!($l | Where-Object Durum -eq 1)) { return Sonuc 'Kötü' $(if ($kapali) { "Hoparlör Windows'ta kapatılmış: $($kapali.Ad -join ', '). Ses ayarından aç." } else { 'Takılı hoparlör veya kulaklık bulunamadı. Kabloyu ve Bluetooth bağlantısını kontrol et.' }) 'Start-Process ms-settings:sound' 'Aç' }
    if (!('OSysSes' -as [type])) { Add-Type -TypeDefinition $SesKodu }
    $d = [OSysSes]::Duzey()
    if ($d -lt 0) { Sonuc 'Bilinmiyor' 'Ses düzeyi okunamadı.' 'Start-Process ms-settings:sound' 'Aç' }
    elseif ($d -lt 5) { Sonuc 'Kötü' 'Ses kapalı veya çok kısık. Ses ayarından aç.' 'Start-Process ms-settings:sound' 'Aç' }
    else { Sonuc 'İyi' "Ses açık (%$d). Etkin çıkışlar: $(($l | Where-Object Durum -eq 1).Ad -join ', '). Yanlış çıkış seçiliyse Windows'un ses ayarından değiştir." } } }
@{ Id='Izin'; Kategori='Ses, Kamera ve Yazıcı'; Ad='Mikrofon ve kamera'; Sorulunca=$true; Tara={
    $sorun = 0; $kok = 'SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore'
    foreach ($x in @('microphone','Mikrofon izni'), @('webcam','Kamera izni')) {
        if ('Deny' -in (Deger "HKLM:\$kok\$($x[0])" Value), (Deger "HKCU:\$kok\$($x[0])" Value), (Deger "HKCU:\$kok\$($x[0])\NonPackaged" Value)) { $sorun++; Sonuc 'Kötü' "Windows gizlilik ayarında kapalı; programlar kullanamaz." "Start-Process ms-settings:privacy-$($x[0])" 'Aç' -Ad $x[1] }
    }
    if (!(SesUclari Capture | Where-Object Durum -eq 1)) { $sorun++; Sonuc 'Orta' 'Takılı ve açık mikrofon bulunamadı.' 'Start-Process ms-settings:sound' 'Aç' -Ad 'Mikrofon' }
    if (!(Get-CimInstance Win32_PnPEntity -Filter "PNPClass='Camera' OR PNPClass='Image'")) { $sorun++; Sonuc 'Orta' 'Takılı kamera bulunamadı.' 'Start-Process ms-settings:camera' 'Aç' -Ad 'Kamera' }
    if (!$sorun) { Sonuc 'İyi' 'İzinler açık, mikrofon ve kamera takılı.' } } }
@{ Id='YaziciDurum'; Kategori='Ses, Kamera ve Yazıcı'; Ad='Yazıcı durumu'; Sorulunca=$true; Tara={
    $y = @(Get-CimInstance Win32_Printer | Where-Object { $_.Name -notmatch 'PDF|XPS|OneNote|Fax' })
    if (!$y) { return Sonuc 'Orta' "Windows'a eklenmiş yazıcı yok." 'Start-Process ms-settings:printers' 'Aç' }
    $sorun = 0
    foreach ($x in $y) {
        if ($x.WorkOffline) { $sorun++; Sonuc 'Kötü' 'Çevrimdışı görünüyor. Yazıcının açık ve kablosunun takılı olduğunu kontrol et.' 'Start-Process ms-settings:printers' 'Aç' -Ad $x.Name }
        elseif ($x.PrinterStatus -in 6, 7 -or $x.DetectedErrorState -in 4, 6, 7, 8, 9, 10) { $sorun++; Sonuc 'Orta' 'Hata bildiriyor. Kâğıdı, toneri ve kapağı kontrol et.' 'Start-Process ms-settings:printers' 'Aç' -Ad $x.Name }
    }
    if (!$sorun) { Sonuc 'İyi' "$($y.Count) yazıcı hazır görünüyor." } } }
@{ Id='Kablosuz'; Kategori='Ağ ve İnternet'; Ad='Kablosuz bağlantı'; Sorulunca=$true; Tara={
    if ((Deger 'HKLM:\SYSTEM\CurrentControlSet\Control\RadioManagement\SystemRadioState' '') -eq 1) { return Sonuc 'Kötü' 'Uçak modu açık; Wi-Fi ve Bluetooth kapalı.' 'Start-Process ms-settings:network-airplanemode' 'Aç' }
    # Cikti Windows diline gore degisir; yuzde isareti degismez.
    $g = if ("$(netsh wlan show interfaces 2>$null)" -match '(\d+)%') { [int]$Matches[1] }
    if ($null -eq $g) { Sonuc 'İyi' 'Uçak modu kapalı. Wi-Fi bağlantısı kullanılmıyor.' }
    elseif ($g -lt 50) { Sonuc 'Orta' "Wi-Fi sinyali zayıf (%$g). Modeme yaklaş veya kabloyla bağlan." }
    else { Sonuc 'İyi' "Wi-Fi sinyali yeterli (%$g)." } } }
@{ Id='Yavas'; Kategori='Kararlılık ve Performans'; Ad='Şu an bilgisayarı yoranlar'; Sorulunca=$true; Tara={
    $sorun = 0; $n = [Environment]::ProcessorCount; $yuk = @{}; $disk = @{}
    foreach ($i in 1..3) {
        foreach ($p in Get-CimInstance Win32_PerfFormattedData_PerfProc_Process -Property Name, IDProcess, PercentProcessorTime) { if ($p.Name -notin '_Total','Idle' -and $p.IDProcess -ne $PID) { $yuk[($p.Name -replace '#\d+$')] += $p.PercentProcessorTime / $n / 3 } }
        foreach ($p in Get-CimInstance Win32_PerfFormattedData_PerfDisk_PhysicalDisk -Property Name, PercentIdleTime) { if ($p.Name -ne '_Total') { $disk[$p.Name] += [Math]::Max(0, 100 - $p.PercentIdleTime) / 3 } }
        if ($i -lt 3) { Start-Sleep 1 }
    }
    foreach ($x in $yuk.GetEnumerator() | Where-Object Value -ge 25 | Sort-Object Value -Descending) { $sorun++; Sonuc 'Orta' "Şu an işlemcinin %$([int]$x.Value) kadarını kullanıyor." 'Start-Process taskmgr.exe' 'Aç' -Ad $x.Key }
    foreach ($x in $disk.GetEnumerator() | Where-Object Value -ge 90) { $sorun++; Sonuc 'Orta' "Disk şu an %$([int]$x.Value) meşgul. Görev Yöneticisi'nde hangi programın kullandığına bak." 'Start-Process taskmgr.exe' 'Aç' -Ad "Disk $($x.Key)" }
    if ((Deger 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes' ActivePowerScheme) -eq 'a1841308-3541-4fab-bc81-f71556f20b4a') { $sorun++; Sonuc 'Orta' 'Güç tasarrufu planı seçili; bilgisayarı yavaşlatır. Onarım dengeli plana geçer.' 'powercfg /setactive 381b4222-f694-41f0-9685-ff5bb260df2e' -Ad 'Güç planı' }
    if (!$sorun) { Sonuc 'İyi' 'Şu an işlemciyi veya diski tek başına yoran program yok.' } } }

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
        elseif (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') { Sonuc 'Bilinmiyor' 'Önceki onarım veya güncelleme yeniden başlatma bekliyor; SFC o zamana kadar çalışmaz. Bilgisayarı yeniden başlat, sonra yeniden tara.' }
        else { Sonuc 'Bilinmiyor' 'SFC yanıtı yorumlanamadı. Elle çalıştır: sfc /verifyonly' }
    }
}

# Bir kontrolu calistirir; kontrol patlarsa "İyi" demez, "Bilinmiyor" der.
function Invoke-Kontrol($k) {
    if ($k.Yonetici -and !$YoneticiMi) { $r = Sonuc 'Bilinmiyor' 'Yönetici yetkisi gerekir.' }
    else { try { $r = @(& $k.Tara) } catch { $r = Sonuc 'Bilinmiyor' "Kontrol edilemedi: $($_.Exception.Message)" } }
    $kilit = HavuzKilidiAktif
    foreach ($x in $r) {
        # Zaman cizgisi ve sikayet kontrolleri yalniz ayar sayfasi acar; adi gecen program yuzunden kilitlenmez.
        if ($kilit -and $x.Komut -and !$k.Sorulunca -and $k.Id -ne 'Degisim' -and ($k.Id -eq 'Ekran' -or (KilitliMi "$($x.Ad) $($x.Bulgu) $($x.Komut)"))) {
            $x.Komut = ''; $x.Tur = 'Kilitli'; $x.Toplu = $false; $x.Bulgu += ' Havuz dönemi bitene kadar kilitli; güncelleme veya değiştirme.'
        }
        [pscustomobject]@{ Id = $k.Id; Kategori = $k.Kategori; Ad = $(if ($x.Ad) { $x.Ad } else { $k.Ad }); Derece = $x.Derece; Bulgu = $x.Bulgu; Komut = $x.Komut; Tur = $x.Tur; Toplu = $x.Toplu; Dugme = "$($x.Dugme)"; Arac = [bool]$k.Arac; Oran = [double]$x.Oran; Liste = $x.Liste; Ac = "$($x.Ac)" }
    }
}