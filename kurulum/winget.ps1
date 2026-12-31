# winget bildirim dosyalarini cikti\winget icine yazar ve denetler. Hicbir yere gondermez.
# Dosya: GitHub'da yayinlanan kurulum dosyasi; yerelde uretilenin imza degeri (SHA-256) tutmaz.
param([Parameter(Mandatory)][string]$Dosya)
$ErrorActionPreference = 'Stop'
if ((Split-Path $Dosya -Leaf) -notmatch '^OSysDoc-Setup-(\d+\.\d+\.\d+)(-beta)?\.exe$') { throw 'Dosya adi OSysDoc-Setup-X.Y.Z[-beta].exe olmali.' }
$surum = $Matches[1]; $ek = $Matches[2]; $sema = '1.28.0'; $ad = 'jack0356.OSysDoc'
$hedef = Join-Path (Split-Path $PSScriptRoot) "cikti\winget\$surum"; $null = New-Item -ItemType Directory -Force $hedef
function Bildirim([string]$Son, [string]$Tur, [string]$Icerik) {
    $m = "# yaml-language-server: `$schema=https://aka.ms/winget-manifest.$Tur.$sema.schema.json`n`nPackageIdentifier: $ad`nPackageVersion: $surum`n$Icerik`nManifestType: $Tur`nManifestVersion: $sema`n"
    [IO.File]::WriteAllText("$hedef\$ad$Son.yaml", $m.Replace("`r", ''))
}
Bildirim '' 'version' 'DefaultLocale: en-US'
Bildirim '.installer' 'installer' @"
MinimumOSVersion: 10.0.22000.0
InstallerType: inno
Scope: machine
ElevationRequirement: elevatesSelf
ProductCode: '{6B0C7C0E-52C8-4E0B-9B57-0C2E6B7A51D4}_is1'
AppsAndFeaturesEntries:
- DisplayVersion: $surum$($ek -replace '-', ' ')
Installers:
- Architecture: x64
  InstallerUrl: https://github.com/jack0356/OSysDoc/releases/download/v$surum$ek/$(Split-Path $Dosya -Leaf)
  InstallerSha256: $([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $Dosya)))).Replace('-', ''))
"@
Bildirim '.locale.en-US' 'defaultLocale' @"
PackageLocale: en-US
Publisher: OSysDoc
PublisherUrl: https://github.com/jack0356
PublisherSupportUrl: https://github.com/jack0356/OSysDoc/issues
PackageName: OSysDoc
PackageUrl: https://github.com/jack0356/OSysDoc
License: MIT
LicenseUrl: https://github.com/jack0356/OSysDoc/blob/main/LICENSE
ShortDescription: Checks Windows 11, rates what it finds and repairs problems with one click.
Tags:
- diagnostics
- maintenance
- repair
"@
winget validate $hedef
if ($LASTEXITCODE) { throw 'Bildirim gecerli degil.' }
"Hazir: $hedef"
