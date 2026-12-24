# Haftalik.ps1 - "Haftalık Kontrol" acikken Windows gorevi calistirir. Yalniz okur; yeni sorun varsa bildirim gosterir ve kapanir.
. (Join-Path $PSScriptRoot 'Kontroller.ps1')
if (HavuzKosuyorMu) { exit }
$onceki = @(if (Test-Path -LiteralPath $HaftalikDosyasi) { Get-Content -LiteralPath $HaftalikDosyasi -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ } })
$gizliDosyasi = Join-Path $KayitKlasoru 'gormezden-gelinen.json'
$gizli = @(if (Test-Path -LiteralPath $gizliDosyasi) { Get-Content -LiteralPath $gizliDosyasi -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { "$($_.Id)|$($_.Ad)" } })
$simdi = @(foreach ($k in $Kontroller | Where-Object { !$_.Arac -and !$_.Derin -and !$_.Istek -and !$_.Sorulunca -and $_.Id -ne 'SurucuGuncel' -and $_.Kategori -notlike 'Temizlik*' }) { Invoke-Kontrol $k | Where-Object { $_.Derece -in 'Orta','Kötü' -and "$($_.Id)|$($_.Ad)" -notin $gizli } })
$yeni = @($simdi | Where-Object { (HaftalikAnahtar $_) -notin $onceki })
ConvertTo-Json -InputObject @($simdi | ForEach-Object { HaftalikAnahtar $_ }) | Set-Content -LiteralPath $HaftalikDosyasi -Encoding UTF8
if ($yeni) {
    $null = [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]; $null = [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom, ContentType = WindowsRuntime]
    $x = New-Object Windows.Data.Xml.Dom.XmlDocument
    $x.LoadXml("<toast><visual><binding template='ToastGeneric'><text>$([Security.SecurityElement]::Escape((Cevir "OSysDoc: $($yeni.Count) yeni sorun")))</text><text>$([Security.SecurityElement]::Escape((($yeni | Sort-Object { $_.Derece -ne 'Kötü' } | Select-Object -First 3 | ForEach-Object { Cevir $_.Ad }) -join ', ')))</text></binding></visual></toast>")
    [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe').Show((New-Object Windows.UI.Notifications.ToastNotification $x))
}
