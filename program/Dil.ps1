# Dil.ps1 - ekran metinlerinin cevirisi. Program icinde her sey Turkce kalir; metin ekrana yazilirken cevrilir.
# Yeni dil: Diller klasorune bir dosya eklemek yeter (bicimi Diller\en.txt icinde yazar).
$DilDosyasi = Join-Path $KayitKlasoru 'dil.txt'
# Secim yoksa Windows'un dili veya bolgesi Turkce ise Turkce; degilse Windows'un dili, o da yoksa Ingilizce.
$Dil = if ((Test-Path -LiteralPath $DilDosyasi) -and "$(Get-Content -LiteralPath $DilDosyasi -TotalCount 1)" -match '^\s*([a-z]{2})\s*$') { $Matches[1] } elseif ((Get-UICulture).Name -like 'tr*' -or (Get-Culture).Name -like 'tr*') { 'tr' } elseif (Test-Path (Join-Path $PSScriptRoot "Diller\$((Get-UICulture).TwoLetterISOLanguageName).txt")) { (Get-UICulture).TwoLetterISOLanguageName } else { 'en' }
$CeviriDosyasi = Join-Path $PSScriptRoot "Diller\$Dil.txt"
if (!(Test-Path -LiteralPath $CeviriDosyasi)) { $Dil = 'tr' }
$script:ceviri = $null
function CeviriYukle {
    $script:ceviri = New-Object 'Collections.Generic.Dictionary[string,string]' ([StringComparer]::Ordinal)
    # Once Ingilizce okunur, secilen dil ustune yazar: cevrilmemis metin Ingilizce gorunur. Ozel: Ozel.ps1'in metinleri.
    $hepsi = New-Object 'Collections.Generic.Dictionary[string,string]' ([StringComparer]::Ordinal)
    foreach ($f in 'en.txt', 'Ozel-en.txt', "$Dil.txt", "Ozel-$Dil.txt" | ForEach-Object { Join-Path $PSScriptRoot "Diller\$_" } | Where-Object { Test-Path -LiteralPath $_ }) {
        foreach ($s in [IO.File]::ReadAllLines($f)) { $i = $s.IndexOf(' => '); if ($i -ge 1 -and $s[0] -ne '#') { $hepsi[$s.Substring(0, $i)] = $s.Substring($i + 4) } }
    }
    $kalip = @(foreach ($tr in $hepsi.Keys) {
        if ($tr -match '\{\d\}') { @{ Uzunluk = ($tr -replace '\{\d\}').Length; Hedef = $hepsi[$tr]; Desen = '^' + ([regex]::Escape($tr) -replace '\\\{(\d)}', '(?<a$1>.+?)') + '$' } } else { $script:ceviri[$tr] = $hepsi[$tr] }
    })
    # En cok sabit yazi iceren kalip once denenir.
    $script:kaliplar = @($kalip | Sort-Object { -$_.Uzunluk }, { $_.Desen } | ForEach-Object { @{ Hedef = $_.Hedef; Desen = New-Object regex $_.Desen, 'CultureInvariant' } })
    $script:herhangi = New-Object regex ((@($kalip | ForEach-Object { $_.Desen -replace '\?<a\d>', '?:' }) -join '|'), 'CultureInvariant')
}
function Cevir([string]$m) {
    if ($Dil -eq 'tr' -or !$m) { return $m }
    if (!$script:ceviri) { CeviriYukle }
    $s = $null; if ($script:ceviri.TryGetValue($m, [ref]$s)) { return $s }
    if ($m.Contains("`n")) { return @($m.Split("`n") | ForEach-Object { Cevir $_ }) -join "`n" }
    $s = $m
    if ($script:herhangi.IsMatch($m)) {
        foreach ($k in $script:kaliplar) {
            $e = $k.Desen.Match($m); if (!$e.Success) { continue }
            # Degisen parcalarin icinde de cevrilecek metin olabilir.
            $s = $k.Hedef; foreach ($i in 0..3) { if ($e.Groups["a$i"].Success) { $s = $s.Replace("{$i}", (Cevir $e.Groups["a$i"].Value)) } }
            break
        }
    }
    $script:ceviri[$m] = $s; $s
}
