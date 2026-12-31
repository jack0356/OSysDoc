# Programin kendi penceresini Windows Sandbox icinde dener: ariza yapar, "Tumunu Onar"a basar, onarimlar gomulu pencerede calisir. Baslatmak icin: baslat.ps1 -Pencere
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
if ($env:USERNAME -ne 'WDAGUtilityAccount') { throw 'Bu betik sistemi bilerek bozar; yalniz Windows Sandbox icinde calisir.' }
$cikis = 'C:\deneme-sonuc'; $yer = "$env:ProgramFiles\OSysDoc"
function Yaz([string]$m) { Write-Host $m; [IO.File]::AppendAllText("$cikis\sonuc.txt", "$m`r`n", [Text.Encoding]::UTF8) }
trap { Yaz "BETIK DURDU: $_ (satir $($_.InvocationInfo.ScriptLineNumber))"; Set-Content "$cikis\bitti.txt" 'hata'; break }
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms, System.Drawing
$A = [Windows.Automation.AutomationElement]; $kok = $A::RootElement
$script:resimNo = 0
function Resim([string]$ad) { $e = [Windows.Forms.Screen]::PrimaryScreen.Bounds; $b = New-Object Drawing.Bitmap $e.Width, $e.Height; $g = [Drawing.Graphics]::FromImage($b); $g.CopyFromScreen(0, 0, 0, 0, $b.Size); $script:resimNo++; $b.Save(("$cikis\{0:00}-$ad.png" -f $script:resimNo)); $g.Dispose(); $b.Dispose() }
# Dugme, x:Name ya da ustundeki yaziyla bulunur; yalniz OSysDoc pencerelerinde.
function Bul([string]$Ad) {
    foreach ($p in $kok.FindAll('Children', (New-Object Windows.Automation.PropertyCondition $A::ProcessIdProperty, $script:no))) {
        foreach ($o in $A::AutomationIdProperty, $A::NameProperty) { if ($d = $p.FindFirst('Descendants', (New-Object Windows.Automation.PropertyCondition $o, $Ad))) { return $d } } } }
function Bas([string]$Ad, [int]$Saniye = 20) {
    $s = [Diagnostics.Stopwatch]::StartNew()
    while ($s.Elapsed.TotalSeconds -lt $Saniye) { $d = Bul $Ad; if ($d -and $d.Current.IsEnabled) { $d.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke(); return }; Start-Sleep -Milliseconds 400 }
    throw "dugme bulunamadi ya da kapali: $Ad" }

# OSysDoc'u acar; penceresini one alir (Sandbox acilinca Baslat menusu acik kalir ve klavyeyi tutar).
function ProgramiAc {
    Start-Process "$yer\OSysDoc.exe"; $s = [Diagnostics.Stopwatch]::StartNew(); $script:pencere = $null
    while (!$script:pencere -and $s.Elapsed.TotalSeconds -lt 60) {
        Start-Sleep 1; $o = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object CommandLine -like '*OSysDoc.ps1*')[0]
        if ($o) { $script:no = [int]$o.ProcessId; $script:pencere = $kok.FindFirst('Children', (New-Object Windows.Automation.AndCondition (New-Object Windows.Automation.PropertyCondition $A::ProcessIdProperty, $script:no), (New-Object Windows.Automation.PropertyCondition $A::NameProperty, "OSysDoc $Surum"))) }
    }
    if (!$script:pencere) { throw 'OSysDoc penceresi acilmadi' }
    $script:pencere.SetFocus() }
function Sigar([string]$ad) {
    $r = $script:pencere.Current.BoundingRectangle; $c = [Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    # Windows, pencerenin gorunmeyen golge payini (8 nokta) da olcer.
    $iyi = $r.Top -ge $c.Top -1 -and $r.Bottom -le $c.Bottom + 9 -and $r.Left -ge $c.Left - 9 -and $r.Right -le $c.Right + 9
    Yaz ("{0,-11} Ekrana sigar: {1} | pencere {2:N0},{3:N0} {4:N0}x{5:N0}, calisma alani {6}x{7}" -f $(if ($iyi) { 'GECTI' } else { 'KALDI' }), $ad, $r.Left, $r.Top, $r.Width, $r.Height, $c.Width, $c.Height) }
[Windows.Forms.SendKeys]::SendWait('{ESC}')

$kur = Get-ChildItem 'C:\deneme-kurulum\OSysDoc-Setup-*.exe' | Sort-Object LastWriteTime | Select-Object -Last 1
$p = Start-Process $kur.FullName '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART' -PassThru; $null = $p.Handle
if (!$p.WaitForExit(180000) -or $p.ExitCode) { throw "Kurulamadi: $($p.ExitCode)" }
Copy-Item 'C:\deneme-program\*' $yer -Recurse -Force -Exclude 'Kayitlar', 'Ozel*'
$null = New-Item -ItemType Directory -Force "$yer\Kayitlar"; Set-Content "$yer\Kayitlar\dil.txt" 'tr'
$Surum = [regex]::Match([IO.File]::ReadAllText("$yer\Kontroller.ps1"), "(?m)^.Surum = '([\d.]+)'").Groups[1].Value
Yaz "$(Get-Date -Format 'dd.MM.yyyy HH:mm') | Kuruldu: $($kur.Name)"

$vekil = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'; $acilis = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
& fsutil.exe behavior set DisableDeleteNotify 1 | Out-Null
Set-NetFirewallProfile -All -Enabled False
if (!(Test-Path $acilis)) { $null = New-Item $acilis -Force }; Set-ItemProperty $acilis 'Deneme Acilis' '"C:\Program Files\Yok\yok.exe"'
Set-Service Audiosrv -StartupType Disabled; Stop-Service Audiosrv -Force
Set-ItemProperty $vekil ProxyServer '127.0.0.1:9'; Set-ItemProperty $vekil ProxyEnable 1
$Denetim = [ordered]@{
    'TRIM' = { "$(& fsutil.exe behavior query DisableDeleteNotify)" -match 'NTFS DisableDeleteNotify = 0' }
    'Guvenlik duvari' = { !(Get-NetFirewallProfile | Where-Object { "$($_.Enabled)" -ne 'True' }) }
    'Kirik baslangic kaydi' = { !(Get-ItemProperty $acilis).'Deneme Acilis' }
    'Temel servis (Audiosrv)' = { (Get-Service Audiosrv).Status -eq 'Running' }
    'Sistem korumasi ve geri yukleme noktasi' = { @(Get-ComputerRestorePoint -ErrorAction SilentlyContinue).Count -ge 1 }
    'Olu proxy' = { (Get-ItemProperty $vekil).ProxyEnable -eq 0 }
}
foreach ($k in $Denetim.Keys) { if (& $Denetim[$k]) { throw "ariza yapilamadi: $k" } }

$s = [Diagnostics.Stopwatch]::StartNew(); ProgramiAc; Sigar 'bu ekran'
Bas 'Tümünü Onar' 240; Yaz "Tarama bitti: $([int]$s.Elapsed.TotalSeconds) sn"; Start-Sleep 1; Resim 'onay'; Bas 'Evet'; $pencere.SetFocus()
# Sistem korumasi kapali gelir: once o acilmali, otekiler geri yukleme noktasi olustuktan sonra soru sormadan calismali.
$sonucD = "$yer\Kayitlar\onarim-sonuclari.txt"; $s.Restart(); $eski = -1; $tema = $false
while ($s.Elapsed.TotalMinutes -lt 25) {
    $say = @(Get-Content $sonucD -ErrorAction SilentlyContinue).Count
    if ($say -ne $eski) { Resim "sonuc$say"; $eski = $say }
    if ($say -and !$tema) { $tema = $true; try { Bas 'Tema'; Start-Sleep 3; Resim 'acik-tema'; Bas 'Tema' } catch { Yaz "BILGI       tema dugmesi: $_" } }
    if (Bul 'Tamam') { break }
    if (!(Get-Process -Id $script:no -ErrorAction SilentlyContinue)) { throw 'OSysDoc kapandi' }
    Start-Sleep 5
}
Resim 'ozet'; Yaz "Onarimlar bitti: $([int]$s.Elapsed.TotalSeconds) sn"
$satir = @(Get-Content $sonucD -Encoding UTF8); $satir | ForEach-Object { Yaz "  $_" }
foreach ($k in $Denetim.Keys) { Yaz ("{0,-11} Pencerede: {1}" -f $(if (& $Denetim[$k]) { 'GECTI' } else { 'KALDI' }), $k) }
Bas 'Tamam'; Start-Sleep 2; Resim 'son'
$ag = (Select-String "$yer\Kayitlar\son-rapor.txt" -Pattern 'Bağlantı ve DNS' -Encoding UTF8).Line   # proxy duzelince bu satir da yenilenmeli
Yaz ("{0,-11} Proxy onarimindan sonra baglanti satiri | {1}" -f $(if ($ag -match 'DNS ve internet çalışıyor') { 'GECTI' } else { 'KALDI' }), $ag)
Yaz ("{0,-11} Pencere onarimlardan sonra cevap veriyor" -f $(if ((Get-Process -Id $script:no).Responding) { 'GECTI' } else { 'KALDI' }))
# Kucuk ekranlar: calisma alani daraltilir, program yeniden acilir.
Add-Type 'using System.Runtime.InteropServices; public struct Alan { public int L, T, R, B; } public static class Ekran { [DllImport("user32.dll")] public static extern bool SystemParametersInfo(uint a, uint b, ref Alan c, uint d); }'
foreach ($b in @(1366, 720), @(1280, 672), @(1093, 528)) {
    Stop-Process -Id $script:no -Force; Start-Sleep 2
    $y = New-Object Alan; $y.R = $b[0]; $y.B = $b[1]; if (![Ekran]::SystemParametersInfo(0x2F, 0, [ref]$y, 0)) { throw 'calisma alani degismedi' }
    ProgramiAc; Start-Sleep 25; Sigar "$($b -join 'x')"; Resim "ekran-$($b -join 'x')"
}
Set-Content "$cikis\bitti.txt" 'tamam'
