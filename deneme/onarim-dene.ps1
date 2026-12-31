# Onarimlari Windows Sandbox icinde gercekten dener: bilerek bozar, tarar, onarir, yeniden tarar. Baslatmak icin: baslat.ps1
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
if ($env:USERNAME -ne 'WDAGUtilityAccount') { throw 'Bu betik sistemi bilerek bozar; yalniz Windows Sandbox icinde calisir.' }
$cikis = 'C:\deneme-sonuc'; $yer = "$env:ProgramFiles\OSysDoc"
function Yaz([string]$m) { Write-Host $m; [IO.File]::AppendAllText("$cikis\sonuc.txt", "$m`r`n", [Text.Encoding]::UTF8) }
trap { Yaz "BETIK DURDU: $_ (satir $($_.InvocationInfo.ScriptLineNumber))"; Set-Content "$cikis\bitti.txt" 'hata'; break }

$o = Get-CimInstance Win32_OperatingSystem
Yaz "$(Get-Date -Format 'dd.MM.yyyy HH:mm') | $($o.Caption) $($o.Version) | $((Get-UICulture).Name) / $((Get-Culture).Name)"

# ---- KURULUM: yayinlanan kurulum dosyasi, ustune kaynaktaki guncel program
$kur = Get-ChildItem 'C:\deneme-kurulum\OSysDoc-Setup-*.exe' | Sort-Object LastWriteTime | Select-Object -Last 1
$p = Start-Process $kur.FullName '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART' -PassThru; $null = $p.Handle
if (!$p.WaitForExit(180000) -or $p.ExitCode) { throw "Kurulamadi: $($p.ExitCode)" }
Copy-Item 'C:\deneme-program\*' $yer -Recurse -Force -Exclude 'Kayitlar', 'Ozel*'
$null = New-Item -ItemType Directory -Force "$yer\Kayitlar"
. "$yer\Kontroller.ps1"
Yaz "Kuruldu: $($kur.Name). Yonetici: $YoneticiMi"

# ---- YARDIMCILAR
function Tara([string]$Id) { $script:disk = $null; @(Invoke-Kontrol ($Kontroller | Where-Object Id -eq $Id)) }
function Ozet($satirlar) { (@($satirlar) | ForEach-Object { "[$($_.Derece)] $($_.Ad): $($_.Bulgu)" }) -join ' / ' }
# OSysDoc.ps1'deki OnarimBaslat ile ayni yol: Kayitlar'a betik yazilir, gizli acilan ayri powershell penceresinde calisir.
# Ilk satirlar (renk ve bekleme) programin kendi kaynagindan alinir.
$Renkler = [regex]::Match([IO.File]::ReadAllText("$yer\OSysDoc.ps1"), '(?m)^Write-Host -NoNewline "`\$\(\[char\]27\).*$').Value.Trim().Replace('`$', '$') + "`r`nStart-Sleep -Milliseconds 600"
if ($Renkler -notmatch 'rgb:') { throw 'OnarimBaslat renk satiri bulunamadi' }
$script:no = 0
function Calistir([string]$Id, [string]$Komut, [int]$Dk = 4) {
    $script:no++; $dokum = "$cikis\{0:000}-$Id.txt" -f $script:no; $betik = "$yer\Kayitlar\onarim-$($script:no)-$Id.ps1"
    [IO.File]::WriteAllText($betik, "$Renkler`r`n`$null = Start-Transcript $(Tirnak $dokum)`r`nWrite-Host $(Tirnak $Komut)`r`n$(OnarimMetni $Komut "$betik.txt")`r`n`$null = Stop-Transcript`r`nexit 0", (New-Object Text.UTF8Encoding $true))
    $arg = "-NoProfile -ExecutionPolicy Bypass -File `"$betik`""
    try { $s = Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList $arg }
    catch { $s = Start-Process cmd.exe -NoNewWindow -PassThru -ArgumentList "/c start `"OSysDoc`" /wait powershell.exe $arg" }
    $null = $s.Handle
    if (!$s.WaitForExit($Dk * 60000)) { & taskkill.exe /pid $s.Id /t /f | Out-Null; return "ZAMAN ASIMI ($Dk dk)" }
    $script:kayit = OnarimKaydi "$betik.txt"; if (!$script:kayit) { 'sonuc kaydi yok' }
    if ($s.ExitCode) { return "cikis kodu $($s.ExitCode)" }
    $z = @{}; if (Test-Path $OnarimDosyasi) { (Get-Content $OnarimDosyasi -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $z[$_.Name] = $_.Value } }
    $z[$Id] = (Get-Date).ToString('s'); $z | ConvertTo-Json | Set-Content $OnarimDosyasi -Encoding UTF8
    $h = @(Select-String -LiteralPath $dokum -Pattern 'FullyQualifiedErrorId|^\s*\+ CategoryInfo' -ErrorAction SilentlyContinue).Count
    if ($h) { "dokumde hata var: $(Split-Path $dokum -Leaf)" }
}
# Boz -> tara (bulmali) -> onar -> tara (temiz olmali) -> Dogrula ($true donmeli). Geri: her durumda calisan temizlik.
function Dene([string]$Ad, [string]$Id, [string]$Satir, [scriptblock]$Boz, [scriptblock]$Dogrula, [scriptblock]$Geri, [int]$Dk = 4) {
    $sonuc = 'GECTI'; $not = @()
    try {
        & $Boz | Out-Null
        $once = Tara $Id; $hedef = @($once | Where-Object { $_.Komut -and $_.Tur -eq 'Onar' -and $_.Ad -match $Satir })
        if (!$hedef) { $sonuc = 'BULUNMADI'; $not += Ozet $once }
        else {
            foreach ($h in $hedef) { $not += Calistir $Id $h.Komut $Dk }
            Start-Sleep 1
            $kalan = @(Tara $Id | Where-Object { ($_.Derece -ne 'İyi' -or $_.Komut) -and $_.Ad -match $Satir })
            $o = OnarimSonucu $Id $kalan[0].Ad $hedef[0].Komut $script:kayit ([bool]$kalan) $false
            if ($kalan) { $sonuc = 'KALDI'; $not += "hala: $(Ozet $kalan)", "program: $($o.Durum). $($o.Sebep) $($o.Oneri)" }
            elseif ($o.Durum -ne 'Düzeldi') { $sonuc = 'KALDI'; $not += "program yanlis bildirdi: $($o.Durum)" }
            if ($Dogrula -and !(& $Dogrula)) { $sonuc = 'KALDI'; $not += 'dogrulama tutmadi' }
        }
    } catch { $sonuc = 'DENENEMEDI'; $not += "$($_.Exception.Message)" }
    finally { if ($Geri) { try { & $Geri | Out-Null } catch { $not += "geri alma: $($_.Exception.Message)" } } }
    Yaz ("{0,-11} {1}{2}" -f $sonuc, $Ad, $(if ($not = @($not | Where-Object { $_ })) { " | $($not -join ' | ')" }))
}
# Arizasi yapilamayan onarimlar: komut saglam sistemde calisir, sistem saglam kalmali.
function YalnizKomut([string]$Ad, [string]$Id, [string]$Komut, [int]$Dk = 4) {
    try { $n = Calistir $Id $Komut $Dk; Yaz ("{0,-11} {1} | {2} | {3}" -f 'KOMUT', $Ad, $(if ($n) { $n } else { 'hatasiz' }), (Ozet (Tara $Id))); $o = OnarimSonucu $Id $Ad $Komut $script:kayit $true $false; Yaz "            sorun surseydi: $($o.Durum). $($o.Sebep) $($o.Oneri)" }
    catch { Yaz ("{0,-11} {1} | {2}" -f 'DENENEMEDI', $Ad, $_.Exception.Message) }
}
function RegYaz([string]$Yol, [string]$Ad, $Deger, [string]$Tur = 'DWord') { if (!(Test-Path -LiteralPath $Yol)) { $null = New-Item $Yol -Force }; Set-ItemProperty -LiteralPath $Yol -Name $Ad -Value $Deger -Type $Tur }

# ---- BASLANGIC DURUMU ve PENCERE
Yaz "`r`n== Bozulmadan onceki tarama"
foreach ($k in $Kontroller | Where-Object { !$_.Derin -and !$_.Arac }) { foreach ($r in Invoke-Kontrol $k) { if ($r.Derece -ne 'İyi') { Yaz "  [$($r.Derece)] $($r.Id) / $($r.Ad): $($r.Bulgu)" } } }
try {
    Start-Process "$yer\OSysDoc.exe"; Start-Sleep 45
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $e = [Windows.Forms.Screen]::PrimaryScreen.Bounds; $b = New-Object Drawing.Bitmap $e.Width, $e.Height
    [Drawing.Graphics]::FromImage($b).CopyFromScreen(0, 0, 0, 0, $b.Size); $b.Save("$cikis\pencere.png")
    $acik = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object CommandLine -like '*OSysDoc.ps1*')
    Yaz "Pencere: $(if ($acik) { 'acildi, pencere.png' } else { 'ACILMADI' })"; $acik | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
} catch { Yaz "Pencere denenemedi: $_" }

Yaz "`r`n== Onarimlar"
# Servis denemelerinden once: DISM, TrustedInstaller servisine muhtac.
# Gercek bozulma: System32'deki dosya bozulur; SFC saglamini depodan bulup yeniden baslatmada degistirmek uzere siraya koymali (Sandbox acilista sirayi islemez, son adim gorulemez). Depo bozulmasi burada denenemez: Sandbox'in deposu zaten eksiktir, DISM kaynak bulamaz (0x800F081F).
function SahipOl([string]$f) { & takeown.exe /f $f | Out-Null; & icacls.exe $f /grant '*S-1-5-32-544:F' | Out-Null }
$sfcDosya = "$env:windir\System32\cipher.exe"; $sfcOzet = (Get-FileHash $sfcDosya).Hash
SahipOl $sfcDosya; Remove-Item -LiteralPath $sfcDosya -Force; Set-Content -LiteralPath $sfcDosya 'bozuk'
YalnizKomut 'DISM + SFC' Dism $DismKomutu 30
Yaz ("{0,-11} Bozuk sistem dosyasi (SFC)" -f $(if ((Get-FileHash $sfcDosya).Hash -eq $sfcOzet -or (Select-String -LiteralPath "$env:windir\WinSxS\pending.xml" -Pattern 'System32\cipher.exe' -SimpleMatch -Quiet)) { 'GECTI' } else { 'KALDI' }))
# Onarim yeniden baslatma bekler; SFC o sirada calismaz ve program bunu soylemeli.
$r = @(Tara DerinSfc); Yaz ("{0,-11} SFC yeniden baslatma beklerken | {1}" -f $(if ($r[0].Bulgu -match 'SFC o zamana kadar') { 'GECTI' } else { 'KALDI' }), (Ozet $r))
# ---- KAYIT DEFTERI
$wl = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
Dene 'Winlogon Shell' RegAcilis 'Shell' { RegYaz $wl Shell 'C:\kotu.exe' String } { (Deger $wl Shell) -eq 'explorer.exe' }
Dene 'Winlogon Userinit' RegAcilis 'Userinit' { RegYaz $wl Userinit 'C:\Windows\system32\userinit.exe,C:\kotu.exe,' String }
$exeKomut = 'HKLM:\SOFTWARE\Classes\exefile\shell\open\command'; $exeGeri = { Set-Item 'HKLM:\SOFTWARE\Classes\.exe' 'exefile'; Set-Item $exeKomut '"%1" %*' }
Dene '.exe iliskisi: komut bozuk' RegExe '.' { Set-Item $exeKomut 'C:\kotu.exe "%1"' } { (Deger $exeKomut '') -eq '"%1" %*' } $exeGeri
Dene '.exe iliskisi: tur bozuk' RegExe '.' { Set-Item 'HKLM:\SOFTWARE\Classes\.exe' 'bozuk' } $null $exeGeri
$ilke = 'Software\Microsoft\Windows\CurrentVersion\Policies'
Dene 'Gorev Yoneticisi engeli (HKCU)' RegKisit 'DisableTaskMgr' { RegYaz "HKCU:\$ilke\System" DisableTaskMgr 1 } $null { Remove-ItemProperty "HKCU:\$ilke\System" DisableTaskMgr -ErrorAction SilentlyContinue }
Dene 'Denetim Masasi engeli (HKLM)' RegKisit 'NoControlPanel' { RegYaz "HKLM:\$ilke\Explorer" NoControlPanel 1 } $null { Remove-ItemProperty "HKLM:\$ilke\Explorer" NoControlPanel -ErrorAction SilentlyContinue }
Dene 'regedit engeli (HKCU)' RegKisit 'DisableRegistryTools' { RegYaz "HKCU:\$ilke\System" DisableRegistryTools 1 } $null { Remove-ItemProperty "HKCU:\$ilke\System" DisableRegistryTools -ErrorAction SilentlyContinue }
$ifeo = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options'
Dene 'sethc yonlendirmesi' RegKisit 'sethc' { RegYaz "$ifeo\sethc.exe" Debugger 'C:\Windows\System32\cmd.exe' String } $null { Remove-ItemProperty "$ifeo\sethc.exe" Debugger -ErrorAction SilentlyContinue }
Dene 'cmd yonlendirmesi' RegKisit 'cmd\.exe' { RegYaz "$ifeo\cmd.exe" Debugger 'C:\kotu.exe' String } $null { Remove-ItemProperty "$ifeo\cmd.exe" Debugger -ErrorAction SilentlyContinue }
Dene 'Kirik baslangic kaydi' RegBaslangic "Deneme O'Brien" { foreach ($k in 'HKCU:\Software', 'HKLM:\SOFTWARE') { RegYaz "$k\Microsoft\Windows\CurrentVersion\Run" "Deneme O'Brien" '"C:\Program Files\Yok\yok.exe" /s' String } } { @(Get-ChildItem "$KayitKlasoru\yedek-*.reg").Count -ge 2 }
# Kivrik kesme isareti komutu bolmemeli; adin devami calisirsa C:\sizdi.txt olusur.
$kivrik = "Deneme$([char]0x2019); Set-Content C:\sizdi.txt 1 #"
Dene 'Adinda kivrik tirnak olan baslangic kaydi' RegBaslangic '^Başlangıç: Deneme.; Set' { RegYaz 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' $kivrik '"C:\Program Files\Yok\yok.exe"' String } { !(Test-Path C:\sizdi.txt) }
try {
    $n = Calistir Sebep "Get-Item C:\boyle-dosya-yok -ErrorAction Stop"; $o = OnarimSonucu Sebep 'x' 'x' $script:kayit $true $true
    Yaz ("{0,-11} Yarida duran komutun sebebi | {1} | {2}" -f $(if ($o.Sebep -like '*boyle-dosya-yok*') { 'GECTI' } else { 'KALDI' }), $n, $o.Sebep)
} catch { Yaz "KALDI       Yarida duran komutun sebebi | $_" }
$ortam = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment'; $yolAnahtari = Get-Item $ortam; $eskiYol = $yolAnahtari.GetValue('Path', '', 'DoNotExpandEnvironmentNames'); $eskiOrtam = $env:Path
Dene 'PATH icinde System32 yok' RegPath '.' { RegYaz $ortam Path 'C:\Araclar;%SystemRoot%\System32\Wbem' ExpandString; $env:Path = 'C:\Araclar;C:\Windows\System32\Wbem' } { (Get-Item $ortam).GetValueKind('Path') -eq 'ExpandString' -and (Deger $ortam Path) -like '*C:\Araclar*' } { RegYaz $ortam Path $eskiYol ExpandString; $env:Path = $eskiOrtam }

# ---- TEMIZLIK
Dene 'Gecici dosyalar' Cop 'Geçici' {
    $script:cop = "$env:TEMP\deneme-cop"; $null = New-Item -ItemType Directory "$cop\ic" -Force
    foreach ($f in "$cop\ic\a.bin", "$env:windir\Temp\deneme-kilitli.bin", "$env:TEMP\deneme-yeni.bin") { $d = [IO.File]::Create($f); $d.SetLength(80MB); $d.Close() }
    $t = (Get-Date).AddDays(-400)
    foreach ($x in "$cop\ic\a.bin", "$env:windir\Temp\deneme-kilitli.bin", "$cop\ic", $cop) { $g = Get-Item -LiteralPath $x; $g.CreationTime = $t; $g.LastWriteTime = $t }
    $script:kilit = [IO.File]::Open("$env:windir\Temp\deneme-kilitli.bin", 'Open', 'Read', 'None')
} { !(Test-Path $cop) -and (Test-Path "$env:TEMP\deneme-yeni.bin") -and (Test-Path "$env:windir\Temp\deneme-kilitli.bin") } { $script:kilit.Close(); Remove-Item "$env:TEMP\deneme-yeni.bin", "$env:windir\Temp\deneme-kilitli.bin" }
Dene 'Artik program kaydi' RegArtik 'Deneme' {
    RegYaz 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\DenemeArtik' DisplayName 'Deneme Artik' String
    RegYaz 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\DenemeArtik' UninstallString '"C:\Program Files\Yok\kaldir.exe"' String
    $null = New-Item 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\DenemeArtik.exe' -Value 'C:\Program Files\Yok\DenemeArtik.exe' -Force }
Dene 'Geri Al: silinen kayit geri gelir' GeriAl '^DenemeArtik \(' { } { (Deger 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\DenemeArtik' DisplayName) -eq 'Deneme Artik' } { Remove-Item 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\DenemeArtik' }
Dene 'Driver Booster gorevi' ArkaPlan 'otomatik' { Register-ScheduledTask 'Deneme Booster' -Action (New-ScheduledTaskAction -Execute 'C:\Program Files\IObit\Driver Booster\DriverBooster.exe') -Trigger (New-ScheduledTaskTrigger -AtLogOn) } $null { Unregister-ScheduledTask 'Deneme Booster' -Confirm:$false }

# ---- PROGRAM KALDIRMA ve KALINTI
Dene 'Program kaldirma + kalintilar' Kalinti 'Osys Deneme' {
    $a = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\OsysDeneme'; $k = "$env:ProgramFiles\Osys Deneme Araci"
    $null = New-Item -ItemType Directory -Force $k, "$env:APPDATA\Osys Deneme Araci"; Set-Content "$k\veri.txt" 'x'; Set-Content "$env:APPDATA\Osys Deneme Araci\ayar.txt" 'x'
    RegYaz 'HKCU:\Software\Osys Deneme Araci' Ayar 1
    Set-Content C:\osys-kaldir.cmd "ping -n 4 127.0.0.1 >nul`r`nreg delete HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\OsysDeneme /f" -Encoding ASCII
    RegYaz $a DisplayName 'Osys Deneme Araci' String; RegYaz $a UninstallString 'C:\osys-kaldir.cmd' String; RegYaz $a InstallLocation $k String
    $s = Tara Programlar | Where-Object Ad -eq 'Osys Deneme Araci'; if (!$s) { throw 'program listede yok' }
    $n = Calistir Programlar $s.Komut; if ($n) { throw $n }; if (Test-Path $a) { throw 'program kaldirilmadi' }
    if (@(Kalintilar).Count -ne 3) { throw "3 kalinti beklenirdi: $((Kalintilar | ForEach-Object Yol) -join ', ')" }
} { !(Test-Path "$env:ProgramFiles\Osys Deneme Araci") -and !(Test-Path "$env:APPDATA\Osys Deneme Araci") -and !(Test-Path 'HKCU:\Software\Osys Deneme Araci') }

# ---- ARACLAR: baslangic, gizlilik, kopya
try {
    RegYaz 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' 'DenemeAcilis' 'C:\Windows\notepad.exe' String; $h = @()
    foreach ($adim in 'Açık', 'Kapalı') { $s = Tara Baslangic | Where-Object Ad -eq 'DenemeAcilis'; if ($s.Derece -ne $adim) { throw "beklenen $adim, gorulen $($s.Derece)" }; $h += Calistir Baslangic $s.Komut }
    $s = Tara Baslangic | Where-Object Ad -eq 'DenemeAcilis'
    Yaz ("{0,-11} Baslangic: kapat ve geri ac {1}" -f $(if ($s.Derece -eq 'Açık') { 'GECTI' } else { 'KALDI' }), ($h -join ' '))
} catch { Yaz "KALDI       Baslangic | $_" }
try {
    function Durum { foreach ($a in GizlilikAyarlari) { foreach ($d in $a.Degerler) { "$($a.Id)|$($d.Yol)|$($d.Ad)=$(Deger "Registry::$($d.Yol)" $d.Ad)" } } }
    $once = @(Durum); $l = @(Tara Gizlilik | Where-Object Dugme -eq 'Kapat')
    $h = @(Calistir Gizlilik ($l.Komut -join "`r`n") 10); $acik = @(Tara Gizlilik | Where-Object Derece -eq 'Açık')
    $g = @(Tara Gizlilik | Where-Object Dugme -eq 'Geri al'); $h += Calistir Gizlilik ($g.Komut -join "`r`n") 10
    $fark = @(Compare-Object $once @(Durum))
    Yaz ("{0,-11} Gizlilik: {1} ayar kapatildi, {2} geri alindi | {3}" -f $(if ($acik -or $fark -or $l.Count -ne $g.Count) { 'KALDI' } else { 'GECTI' }), $l.Count, $g.Count, ((@($h) + @($acik.Ad | ForEach-Object { "hala acik: $_" }) + @($fark | ForEach-Object { "$($_.SideIndicator) $($_.InputObject)" }) | Where-Object { $_ }) -join ' | '))
} catch { Yaz "KALDI       Gizlilik | $_" }
try {
    $bel = [Environment]::GetFolderPath('MyDocuments'); $ind = "$env:USERPROFILE\Downloads"; $null = New-Item -ItemType Directory -Force $bel, $ind
    $v = New-Object byte[] 3MB; (New-Object Random 5).NextBytes($v); [IO.File]::WriteAllBytes("$bel\resim.dat", $v); [IO.File]::WriteAllBytes("$ind\resim (1).dat", $v)
    $sure = Measure-Command { $s = @(Tara Kopya | Where-Object Ad -like '*resim*') }; Yaz "BILGI       Kopya aramasi: $([int]$sure.TotalSeconds) saniye"; if ($s.Count -ne 1) { throw "1 kopya beklenirdi: $(Ozet $s)" }
    $n = Calistir Kopya $s[0].Komut; $tamam = !(Test-Path -LiteralPath "$ind\resim (1).dat") -and (Test-Path "$bel\resim.dat")
    Yaz ("{0,-11} Kopya dosya silme {1}" -f $(if ($tamam) { 'GECTI' } else { 'KALDI' }), $n)
} catch { Yaz "KALDI       Kopya | $_" }
try {
    $yer1 = "$bel\buyuk-klasor"; $null = New-Item -ItemType Directory -Force $yer1; foreach ($n in 1, 2) { $null = fsutil file createnew "$yer1\parca$n.dat" 629145600 }; $null = fsutil file createnew "$ind\buyuk.dat" 629145600
    $k = @(Tara DiskKlasor | Where-Object Ad -eq $yer1); $d = @(Tara DiskDosya | Where-Object Ad -eq "$ind\buyuk.dat")
    if ($k.Dugme -ne 'Sil' -or $d.Dugme -ne 'Sil') { throw "Sil dugmesi yok: $(Ozet ($k + $d))" }
    $n = @(Calistir DiskKlasor $k.Komut; Calistir DiskDosya $d.Komut); $kutu = @((New-Object -ComObject Shell.Application).Namespace(10).Items() | ForEach-Object Name) -join ','
    Yaz ("{0,-11} Buyuk klasor ve dosya silme | kutuda: {1} {2}" -f $(if (!(Test-Path $yer1) -and !(Test-Path "$ind\buyuk.dat") -and $kutu -match 'buyuk-klasor' -and $kutu -match 'buyuk(\.dat)?(,|$)') { 'GECTI' } else { 'KALDI' }), $kutu, ($n -join ' '))
} catch { Yaz "KALDI       Buyuk klasor ve dosya | $_" }

# ---- SERVISLER
foreach ($x in 'Audiosrv', 'LanmanWorkstation', 'CryptSvc') { Dene "Temel servis: $x" ServisTemel "^$x$" { Set-Service $x -StartupType Disabled; Stop-Service $x -Force }.GetNewClosure() { (Get-Service $x).Status -eq 'Running' }.GetNewClosure() }
foreach ($x in 'wuauserv', 'BITS', 'UsoSvc', 'TrustedInstaller', 'W32Time', 'VSS', 'swprv', 'Spooler') {
    Dene "Devre disi servis: $x" ServisKapali "^$x$" { & sc.exe config $x start= disabled }.GetNewClosure()
}
# Korumali servisler: kayit defterine yazilan "devre disi" yeniden baslatmadan taramada gorunmez; komutun ayari geri yazdigina bakilir.
foreach ($x in 'msiserver', 'wscsvc', 'RpcSs', 'DcomLaunch', 'Dnscache', 'mpssvc', 'BFE', 'Schedule') {
    $y = "HKLM:\SYSTEM\CurrentControlSet\Services\$x"; $eski = Deger $y Start
    try { RegYaz $y Start 4 } catch { Yaz "BILGI       Korumali servis: $x | kayit defteri de kapali, bu yolla bozulamaz"; continue }
    $n = Calistir ServisKorumali (ServisKomutu $x $(if ($eski -eq 2) { 'Automatic' } else { 'Manual' })); $simdi = Deger $y Start; RegYaz $y Start $eski
    Yaz ("{0,-11} Korumali servis: {1} | {2} -> 4 -> {3} {4}" -f $(if ($simdi -eq $eski) { 'GECTI' } else { 'KALDI' }), $x, $eski, $simdi, $n)
}
# Korumali servislerde Set-Service "erisim engellendi" der; hangilerinde onarim ise yaramaz?
$engelli = foreach ($x in 'RpcSs','DcomLaunch','EventLog','Winmgmt','CryptSvc','Dhcp','Dnscache','nsi','LanmanWorkstation','mpssvc','BFE','Schedule','ProfSvc','Power','PlugPlay','Audiosrv','AudioEndpointBuilder','UserManager') { try { Set-Service $x -StartupType "$((Get-Service $x).StartType)" } catch { $x } }
Yaz "BILGI       Baslangic turu degistirilemeyen temel servisler: $($engelli -join ', ')"
Dene 'Hatayla duran servis (Spooler)' ServisHata 'Spooler' { Set-Service Spooler -StartupType Automatic; Start-Service Spooler; & sc.exe failure Spooler reset= 0 actions= '""'; Stop-Process -Name spoolsv -Force; Start-Sleep 3 } { (Get-Service Spooler).Status -eq 'Running' }
Dene 'Dosyasi silinmis servis' ServisKirik 'DenemeServis' { $y = 'HKLM:\SYSTEM\CurrentControlSet\Services\DenemeServis'; RegYaz $y ImagePath '"C:\Program Files\Yok\servis.exe"' ExpandString; RegYaz $y Start 2; RegYaz $y Type 16 } { (Deger 'HKLM:\SYSTEM\CurrentControlSet\Services\DenemeServis' Start) -eq 4 }

# ---- 0.10: GUVENLIK DUVARI, SURUCU YEDEGI, HAFTALIK KONTROL, PROGRAM GUNCELLEME
$yukle = ". $(Tirnak "$yer\Kontroller.ps1"); "   # Arac satirlari komuta bunu kendisi ekler
function Bak([string]$Ad, [scriptblock]$Is) { try { $r = & $Is; Yaz ("{0,-11} {1} | {2}" -f $(if ($r[0]) { 'GECTI' } else { 'KALDI' }), $Ad, $r[1]) } catch { Yaz ("{0,-11} {1} | {2} (satir {3})" -f 'DENENEMEDI', $Ad, $_.Exception.Message, $_.InvocationInfo.ScriptLineNumber) } }
$null = New-Item -ItemType Directory -Force "C:\Deneme Program"; $curl = "C:\Deneme Program\curl.exe"; Copy-Item "$env:windir\System32\curl.exe" $curl
function Baglanir { "$(& $curl -s -o NUL -m 15 -w '%{http_code}' https://github.com)" -eq '200' }
Bak 'Program engelleme' {
    if (!(Baglanir)) { throw 'curl engelsizken de baglanamadi' }
    $n = Calistir AgProgram "${yukle}ProgramEngelle $(Tirnak $curl)"; $kesik = !(Baglanir)
    $s = Tara AgProgram | Where-Object { $_.Derece -eq 'Engelli' }; $n2 = Calistir AgProgram $s.Komut; $acik = Baglanir
    ($kesik -and $s -and $acik), "engelliyken kesik: $kesik, satir: $($s.Ad), izin verince acik: $acik $n $n2" }
Bak 'Kisayol klasorden engelleme' {   # yol bir baglanti (junction) uzerinden verilirse de engel tutmali
    & cmd.exe /c 'mklink /j "C:\Deneme Kisayol" "C:\Deneme Program"' | Out-Null; $null = Calistir AgProgram "${yukle}ProgramEngelle 'C:\Deneme Kisayol\curl.exe'"
    $k1 = !(Baglanir); $k2 = "$(& 'C:\Deneme Kisayol\curl.exe' -s -o NUL -m 15 -w '%{http_code}' https://github.com)" -ne '200'
    $null = Calistir AgProgram "${yukle}ProgramaIzinVer 'C:\Deneme Kisayol\curl.exe'"; ($k1 -and $k2), "asil yol kesik: $k1, kisayol kesik: $k2" }
Bak 'Windows programi engellenmez' { $null = Calistir AgProgram "${yukle}ProgramEngelle $(Tirnak "$env:windir\System32\curl.exe")"; $k = @(Get-NetFirewallRule -Group OSysDoc -ErrorAction SilentlyContinue).Count; ($k -eq 0), "kural sayisi $k" }
Yaz "BILGI       Guvenlik Duvari menusu: $(Ozet (Tara AgProgram))"
Bak 'Surucu yedegi' {
    if ($i = Get-ChildItem C:\deneme-kurulum\surucu -Recurse -Filter *.inf -ErrorAction SilentlyContinue | Select-Object -First 1) { Yaz "BILGI       pnputil: $((& pnputil.exe /add-driver $i.FullName) -join ' ')" }
    $n = Calistir SurucuYedek (Tara SurucuYedek).Komut 8; $k = Get-ChildItem "$yer\Kayitlar" -Filter 'surucu-tumu-*' -Directory; $inf = @($k | Get-ChildItem -Recurse -Filter *.inf).Count
    $g = Tara GeriAl | Where-Object Ad -like 'Bütün sürücüler*'; ($inf -gt 0 -and $g), "$inf surucu, Geri Al satiri: $($g.Ad) $n" }
Bak 'Haftalik kontrol' {
    ConvertTo-Json -InputObject @() | Set-Content $HaftalikDosyasi -Encoding UTF8
    HaftalikAyarla $true; $acik = HaftalikAcik; $g = Get-ScheduledTask $HaftalikGorev; Start-ScheduledTask $HaftalikGorev; Start-Sleep 5
    $s = [Diagnostics.Stopwatch]::StartNew(); while ((Get-ScheduledTask $HaftalikGorev).State -eq 'Running' -and $s.Elapsed.TotalMinutes -lt 6) { Start-Sleep -Milliseconds 500 }
    Start-Sleep 1; $e = [Windows.Forms.Screen]::PrimaryScreen.Bounds; $b = New-Object Drawing.Bitmap $e.Width, $e.Height; [Drawing.Graphics]::FromImage($b).CopyFromScreen(0, 0, 0, 0, $b.Size); $b.Save("$cikis\bildirim.png")
    $kod = (Get-ScheduledTaskInfo $HaftalikGorev).LastTaskResult; $say = @(Get-Content $HaftalikDosyasi -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ }).Count
    HaftalikAyarla $false; $kapali = !(HaftalikAcik)
    ($acik -and $kapali -and $kod -eq 0 -and $say -gt 0), "$([int]$s.Elapsed.TotalSeconds) sn, sonuc $kod, bulunan $say, yetki $($g.Principal.RunLevel), kapaninca silindi: $kapali. Bildirim: bildirim.png" }
if (!(Get-Command winget -CommandType Application -ErrorAction SilentlyContinue)) {
    Yaz "BILGI       winget yokken: $(Ozet (Tara ProgGuncel))"
    try { $null = Install-PackageProvider NuGet -Force; Install-Module Microsoft.WinGet.Client -Force -Repository PSGallery; Repair-WinGetPackageManager -Force -Latest | Out-Null } catch { Yaz "BILGI       winget kurulumu: $_" }
    $env:Path += ";$env:LOCALAPPDATA\Microsoft\WindowsApps"
}
Bak 'Program guncelleme' {
    & winget install --id 7zip.7zip --version 24.09 --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity | Out-File "$cikis\winget-kur.txt" -Encoding utf8
    $dosya = "$env:ProgramFiles\7-Zip\7z.exe"; $once = (Get-Item $dosya).VersionInfo.ProductVersion
    $s = Tara ProgGuncel | Where-Object Ad -like '7-Zip*'; if (!$s) { throw "satir yok: $(Ozet (Tara ProgGuncel))" }
    $n = Calistir ProgGuncel $s.Komut 6; $sonra = (Get-Item $dosya).VersionInfo.ProductVersion; $kalan = [bool](Tara ProgGuncel | Where-Object Ad -like '7-Zip*'); $o = OnarimSonucu ProgGuncel $s.Ad $s.Komut $script:kayit $kalan $false
    ($o.Iyi -and !$kalan -and [version]$sonra -gt [version]$once -and (GezginSaglam)), "$once -> $sonra, program: $($o.Durum), masaustu saglam: $(GezginSaglam) $n" }
# Windows Gezgini: guncelleme sonrasi kapali veya donmus kalirsa geri gelmeli; saglamken dokunulmamali.
Add-Type 'using System; using System.Diagnostics; using System.Runtime.InteropServices; public static class DeneGezgin { [DllImport("ntdll.dll")] public static extern int NtSuspendProcess(IntPtr h); [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string c, string t); [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l); [DllImport("advapi32.dll")] static extern bool OpenProcessToken(IntPtr h, uint a, out IntPtr t); [DllImport("advapi32.dll")] static extern bool GetTokenInformation(IntPtr t, int c, out int v, int n, out int r); public static void Kapat() { PostMessage(FindWindow("Shell_TrayWnd", null), 0x5B4, IntPtr.Zero, IntPtr.Zero); } public static int Yukseltilmis(int id) { IntPtr t; int v, r; if (!OpenProcessToken(Process.GetProcessById(id).Handle, 8, out t) || !GetTokenInformation(t, 20, out v, 4, out r)) return -1; return v; } }'
function GezginNo { @(Get-Process explorer -ErrorAction Ignore | Sort-Object StartTime | ForEach-Object Id) }
function GezginDurum { $n = GezginNo; "saglam: $(GezginSaglam), islem: $($n -join ','), yonetici: $(($n | ForEach-Object { [DeneGezgin]::Yukseltilmis($_) }) -join ',')" }
Bak 'Gezgin saglamken dokunulmaz' { $a = "$(GezginNo)"; $n = Calistir ProgGuncel "${yukle}GezginKontrol"; ((GezginSaglam) -and "$(GezginNo)" -eq $a), "once islem: $a, sonra $(GezginDurum) $n" }
Bak 'Donmus Gezgin geri gelir' { $a = GezginNo; foreach ($i in $a) { $null = [DeneGezgin]::NtSuspendProcess((Get-Process -Id $i).Handle) }; Start-Sleep 6; $bozuk = !(GezginSaglam); $n = Calistir ProgGuncel "${yukle}GezginKontrol"; $s = GezginNo
    ($bozuk -and (GezginSaglam) -and $s.Count -eq 1 -and $s[0] -notin $a), "dondu: $bozuk, once islem: $a, sonra $(GezginDurum) $n" }
Bak 'Kapanmis Gezgin geri gelir' { $a = GezginNo; [DeneGezgin]::Kapat(); Start-Sleep 8; $bozuk = !(GezginNo); $n = Calistir ProgGuncel "${yukle}GezginKontrol"; $s = GezginNo
    ($bozuk -and (GezginSaglam) -and $s.Count -eq 1), "kapandi: $bozuk, once islem: $a, sonra $(GezginDurum) $n" }
Bak 'Olmayan programin guncellenmesi hata verir' { $null = Calistir ProgGuncel "${yukle}ProgramGuncelle 'Yok.BoyleProgram'"; $o = OnarimSonucu ProgGuncel 'Yok' "ProgramGuncelle 'Yok.BoyleProgram'" $script:kayit $true $false; (!$o.Iyi), "$($o.Durum): $($o.Sebep) $($o.Oneri)" }
Bak 'Normal yetkiyle winget' {
    & winget install --id BurntSushi.ripgrep.MSVC --version 14.1.0 --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity | Out-Null
    $v = { "$((Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages", "$env:ProgramFiles\WinGet\Packages" -Recurse -Filter rg.exe -ErrorAction SilentlyContinue | Select-Object -First 1).Directory.Name)" }; $once = & $v
    $n = Calistir ProgGuncel "${yukle}WingetKullanici 'upgrade --id BurntSushi.ripgrep.MSVC --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity'"; $k1 = $script:kayit.Kod; $sonra = & $v
    $n += Calistir ProgGuncel "${yukle}WingetKullanici 'upgrade --id Yok.BoyleProgram --exact --source winget --disable-interactivity'"; $k2 = $script:kayit.Kod
    $p = KuruluProgramlar | Where-Object Ad -like 'RipGrep*' | Select-Object -First 1; $n += Calistir Programlar "${yukle}ProgramKaldir $(Tirnak $p.Anahtar)"
    ($once -and $sonra -and $once -ne $sonra -and !$k1 -and $k2 -eq 0x8A150014 -and !(& $v) -and !(Get-ScheduledTask 'OSysDoc Gecici*' -ErrorAction SilentlyContinue)), "$once -> $sonra, kod $k1, olmayan program kodu $k2, kaldirilinca: '$(& $v)', masaustu saglam: $(GezginSaglam), kalan gorev: $(@(Get-ScheduledTask 'OSysDoc Gecici*' -ErrorAction SilentlyContinue).Count) $n" }
Bak 'Dosyalari silinmis winget kaydi' {
    & winget install --id BurntSushi.ripgrep.MSVC --version 14.1.0 --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity | Out-File "$cikis\winget-kur.txt" -Append -Encoding utf8
    $a = Get-ChildItem 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall' | Where-Object { $_.GetValue('WinGetPackageIdentifier') -eq 'BurntSushi.ripgrep.MSVC' }; $y = $a.GetValue('InstallLocation')
    $null = New-Item -ItemType Directory -Force C:\elle; Get-ChildItem $y -Recurse -Filter rg.exe | Copy-Item -Destination C:\elle; $saglam = (Tara ProgGuncel | Where-Object Ad -like 'RipGrep*').Derece
    Get-ChildItem $y -Directory | Remove-Item -Recurse -Force; $s = Tara ProgGuncel | Where-Object Ad -like 'RipGrep*'; $n = Calistir ProgGuncel $s.Komut
    $o = OnarimSonucu ProgGuncel $s.Ad $s.Komut $script:kayit ([bool](Tara ProgGuncel | Where-Object Ad -like 'RipGrep*')) $false
    ($saglam -eq 'Yeni sürüm' -and $s.Derece -eq 'Eski kayıt' -and $o.Durum -eq 'Düzeldi' -and !(Test-Path $a.PSPath) -and !(Test-Path $y) -and (Select-String -Path "$yer\Kayitlar\yedek-*.reg" -Pattern 'ripgrep' -Quiet) -and (Test-Path C:\elle\rg.exe)), "once: $saglam, silinince: $($s.Derece), sonuc: $($o.Durum) $($o.Sebep), kayit gitti: $(!(Test-Path $a.PSPath)), elle konan duruyor: $(Test-Path C:\elle\rg.exe) $n" }
# winget eski dosyalari silip 0x8A150052 ile yarida kaliyor (klasor yolu farkli harflerle yazilinca). Bu hata burada olusmaz: "upgrade" taklit edilir, "install" gercektir.
Bak 'Yarida kalan tasinabilir guncelleme' {
    & winget install --id BurntSushi.ripgrep.MSVC --version 14.1.0 --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity | Out-File "$cikis\winget-kur.txt" -Append -Encoding utf8
    $kayit = { @(Get-ChildItem 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall' | Where-Object { $_.GetValue('WinGetPackageIdentifier') -eq 'BurntSushi.ripgrep.MSVC' }) }
    $y = (& $kayit)[0].GetValue('InstallLocation'); $s = Tara ProgGuncel | Where-Object Ad -like 'RipGrep*'
    foreach ($kur in $false, $true) {
        $sahte = "function winget { if (`$args[0] -eq 'upgrade') { Get-ChildItem $(Tirnak $y) -Directory | Remove-Item -Recurse -Force; `$global:LASTEXITCODE = 0x8A150052 } else { $(if ($kur) { '& winget.exe @args' } else { '$global:LASTEXITCODE = 0x8A150107' }) } }; "
        $n += Calistir ProgGuncel ($s.Komut -replace '(?=ProgramGuncelle)', $sahte.Replace('$', '$$')) 6
        $o = OnarimSonucu ProgGuncel $s.Ad $s.Komut $script:kayit ([bool](Tara ProgGuncel | Where-Object Ad -like 'RipGrep*')) $false; $d += "$($o.Durum) / "
        if (!$kur) { & winget install --id BurntSushi.ripgrep.MSVC --version 14.1.0 --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity | Out-Null }
    }
    $k = & $kayit; $e = Get-ChildItem $k[0].GetValue('InstallLocation') -Recurse -Filter rg.exe
    ($d -eq 'Güncellenmedi / Güncellendi / ' -and $k.Count -eq 1 -and $e -and [version]$k[0].GetValue('DisplayVersion') -gt [version]'14.1.0'), "sonuclar: $d kayit: $($k.Count), surum: $($k[0].GetValue('DisplayVersion')), rg.exe: $([bool]$e) $n" }
Dene 'Guc tasarrufu plani' Yavas 'Güç planı' { & powercfg.exe /setactive a1841308-3541-4fab-bc81-f71556f20b4a; if ($LASTEXITCODE) { throw 'plan yok' } }
foreach ($x in 'microphone', 'webcam') { RegYaz "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\$x" Value Deny String }
Bak 'Kapali mikrofon ve kamera izni' { $r = @(Tara Izin | Where-Object Ad -like '*izni'); ($r.Count -eq 2), (Ozet $r) }
foreach ($x in 'microphone', 'webcam') { RegYaz "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\$x" Value Allow String }
foreach ($x in 'Degisim', 'Donanim') { Yaz "BILGI       $x`: $(Ozet (Tara $x))" }

# ---- DISK, SISTEM, DONANIM
Dene 'TRIM kapali' Trim '.' { & fsutil.exe behavior set DisableDeleteNotify 1 }
Dene 'Hatali isaretli surucu (sanal disk)' DosyaSistemi 'V:' {
    Set-Content C:\vhd.txt "create vdisk file=C:\deneme.vhdx maximum=256`r`nattach vdisk`r`ncreate partition primary`r`nformat fs=ntfs quick label=DENEME`r`nassign letter=V" -Encoding ASCII
    $c = & diskpart.exe /s C:\vhd.txt; if (!(Test-Path V:\)) { throw "sanal disk acilamadi: $($c -join ' ')" }
    & fsutil.exe dirty set V: }
# Get-PnpDevice kullanilmaz: modulu, hata kodunu sayi yerine ad olarak gosterir ve OSysDoc'un gordugunu degistirir.
Dene 'Devre disi aygit' Aygit '^(?!Aygıt sürücüleri$)' {
    foreach ($a in Get-CimInstance Win32_PnPEntity -Filter 'ConfigManagerErrorCode=0' | Where-Object { $_.PNPClass -in 'MEDIA', 'Mouse', 'Ports', 'HIDClass', 'System' -and $_.DeviceID -notlike 'ACPI*' }) {
        & pnputil.exe /disable-device $a.DeviceID | Out-Null
        if ((Get-CimInstance Win32_PnPEntity -Filter "DeviceID='$($a.DeviceID.Replace('\', '\\'))'").ConfigManagerErrorCode -eq 22) { Yaz "BILGI       Kapatilan aygit: $($a.Name)"; return }
    }
    throw 'kapatilabilen aygit yok' }
Dene 'Sistem korumasi kapali' GeriYukleme '.' { Disable-ComputerRestore -Drive "$env:SystemDrive\"; RegYaz 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' RPSessionInterval 0 }
try { Checkpoint-Computer -Description 'OSysDoc' -RestorePointType MODIFY_SETTINGS -ErrorAction Stop; Yaz "BILGI       Geri yukleme noktasi olusturuldu: $(@(Get-ComputerRestorePoint).Count)" } catch { Yaz "BILGI       Geri yukleme noktasi olusturulamadi: $_" }
Dene 'WinRE kapali' WinRE '.' { & reagentc.exe /disable }
YalnizKomut 'WMI deposu onarimi' Wmi 'winmgmt /salvagerepository'
$u = Get-AppxPackage | Where-Object { !$_.IsFramework -and !$_.IsResourcePackage } | Select-Object -First 1
if ($u) { YalnizKomut "Uygulama yeniden kaydi: $($u.Name)" Appx "Get-AppxPackage $(Tirnak $u.Name) | ForEach-Object { Add-AppxPackage -DisableDevelopmentMode -Register (Join-Path `$_.InstallLocation 'AppxManifest.xml') }" } else { Yaz 'DENENEMEDI  Appx | Sandbox icinde uygulama paketi yok' }

# ---- GUNCELLEME, AG, GUVENLIK, SAAT, YAZICI
Dene 'Basarisiz guncelleme' WuHata '.' {
    New-WinEvent -ProviderName Microsoft-Windows-WindowsUpdateClient -Id 20 -Version 1 -Payload @([int]-2145124329, 'Deneme guncellemesi', [guid]::NewGuid(), [uint32]1, [guid]::NewGuid()) -WarningAction SilentlyContinue
    $null = New-Item -ItemType Directory -Force "$env:windir\SoftwareDistribution"; Start-Sleep 2 } { @(Get-ChildItem $env:windir -Directory -Filter 'SoftwareDistribution.eski-*').Count -ge 1 }
Dene 'Guncelleme onariminin biraktigi klasor' Cop 'Eski güncelleme' {
    $k = "$env:windir\SoftwareDistribution.eski-20260101000000"; $null = New-Item -ItemType Directory -Force "$k\Download"; $d = [IO.File]::Create("$k\Download\a.bin"); $d.SetLength(80MB); $d.Close()
    foreach ($x in "$k\Download\a.bin", "$k\Download") { $g = Get-Item -LiteralPath $x; $g.CreationTime = $g.LastWriteTime = (Get-Date).AddDays(-400) } } { !(Test-Path "$env:windir\SoftwareDistribution.eski-20260101000000\Download") -and (Test-Path "$env:windir\SoftwareDistribution") }
$vekil = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
Dene 'Olu proxy' Proxy '.' { RegYaz $vekil ProxyServer '127.0.0.1:9' String; RegYaz $vekil ProxyEnable 1 } $null { RegYaz $vekil ProxyEnable 0 }
Dene 'Guvenlik duvari kapali' Duvar '.' { Set-NetFirewallProfile -All -Enabled False }
Dene 'Saat 10 dakika ileri' Saat '.' { $script:kronometre = [Diagnostics.Stopwatch]::StartNew(); $script:dogru = Get-Date; Stop-Service W32Time -ErrorAction SilentlyContinue; Set-Date (Get-Date).AddMinutes(10) } $null { if ([Math]::Abs(((Get-Date) - $script:dogru.Add($script:kronometre.Elapsed)).TotalMinutes) -gt 1) { Set-Date $script:dogru.Add($script:kronometre.Elapsed) } }
Dene 'Takili yazdirma isi' Yazici '.' {
    Start-Service Spooler; Add-PrinterDriver 'Generic / Text Only'; Add-PrinterPort 'C:\deneme-yazici.prn'; Add-Printer 'Deneme' -DriverName 'Generic / Text Only' -PortName 'C:\deneme-yazici.prn'
    $null = Get-CimInstance Win32_Printer -Filter "Name='Deneme'" | Invoke-CimMethod -MethodName Pause; 'deneme' | Out-Printer 'Deneme'; Start-Sleep 3
    $script:kronometre = [Diagnostics.Stopwatch]::StartNew(); $script:dogru = Get-Date; Set-Date (Get-Date).AddHours(2) } $null { Set-Date $script:dogru.Add($script:kronometre.Elapsed) }
$ag = Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1
if ($ag) { Dene 'Yanlis DNS sunucusu' Internet '.' { Set-DnsClientServerAddress -InterfaceIndex $ag.ifIndex -ServerAddresses 192.0.2.1; Clear-DnsClientCache } $null { Set-DnsClientServerAddress -InterfaceIndex $ag.ifIndex -ResetServerAddresses; Clear-DnsClientCache } }

YalnizKomut 'Winsock / IP sifirlama' Internet 'netsh winsock reset; netsh int ip reset'

HaftalikAyarla $true; ProgramEngelle $curl   # kaldirma bunlari da silmeli
$p = Start-Process "$yer\unins000.exe" '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART' -PassThru; $null = $p.WaitForExit(120000); Start-Sleep 3
Yaz "`r`nKaldirma: $(if (Test-Path "$yer\OSysDoc.exe") { 'KALDI' } else { 'GECTI' }); Kayitlar duruyor: $(Test-Path "$yer\Kayitlar"); haftalik gorev silindi: $(!(Get-ScheduledTask $HaftalikGorev -ErrorAction SilentlyContinue)); engeller silindi: $(!(Get-NetFirewallRule -Group OSysDoc -ErrorAction SilentlyContinue))"
Yaz "Bitti: $(Get-Date -Format 'HH:mm')"; Set-Content "$cikis\bitti.txt" 'tamam'
