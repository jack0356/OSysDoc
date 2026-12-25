; OSysDoc kurulumu. Derlemek icin: derle.ps1
; Kayitlar klasoru program klasorunde durur: yalniz yoneticiler yazabilir, kaldirinca yedekler silinmez.
#define Surum "0.11.0"
; Program dosyalari: imzali derlemede cikti\program (imzalanmis kopya)
#ifndef Program
  #define Program "..\program"
#endif
#ifndef Izin
  #define Izin "admin"
#endif
[Setup]
AppId={{6B0C7C0E-52C8-4E0B-9B57-0C2E6B7A51D4}
AppName=OSysDoc
AppVersion={#Surum} beta
AppPublisher=OSysDoc
AppComments=Operating System Maintenance Doctor
VersionInfoVersion={#Surum}
VersionInfoCompany=OSysDoc
VersionInfoDescription=OSysDoc Setup
VersionInfoProductName=OSysDoc
DefaultDirName={autopf}\OSysDoc
DefaultGroupName=OSysDoc
DisableProgramGroupPage=yes
PrivilegesRequired={#Izin}
ArchitecturesAllowed=x64os
ArchitecturesInstallIn64BitMode=x64os
; Windows 11
MinVersion=10.0.22000
LicenseFile=..\LICENSE
SetupIconFile=..\program\OSysDoc.ico
UninstallDisplayIcon={app}\OSysDoc.exe
WizardStyle=modern
Compression=lzma2
SolidCompression=yes
OutputDir=..\cikti
#ifdef Kisisel
OutputBaseFilename=OSysDoc-Kurulum-Kisisel
UsedUserAreasWarning=no
#else
OutputBaseFilename=OSysDoc-Setup-{#Surum}-beta
#endif
#ifdef Imzali
SignTool=imza
SignedUninstaller=yes
#endif

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "tr"; MessagesFile: "compiler:Languages\Turkish.isl"
Name: "de"; MessagesFile: "compiler:Languages\German.isl"
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"
Name: "it"; MessagesFile: "compiler:Languages\Italian.isl"
Name: "pt"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"
Name: "ru"; MessagesFile: "compiler:Languages\Russian.isl"

[Tasks]
Name: "masaustu"; Description: "{cm:CreateDesktopIcon}"

[Files]
Source: "{#Program}\*"; DestDir: "{app}"; Excludes: "Kayitlar,Ozel*"; Flags: ignoreversion recursesubdirs
Source: "..\cikti\OSysDoc.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LICENSE"; DestDir: "{app}"; Flags: ignoreversion
#ifdef Kisisel
; Yalniz kendi bilgisayarim icin: ozel kilitler ve masaustundeki eski surumun kayitlari
Source: "{#Kisisel}\Ozel.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Kisisel}\Ozel-en.txt"; DestDir: "{app}\Diller"; Flags: ignoreversion
Source: "{userdesktop}\OSysDoc\Kayitlar\*"; DestDir: "{app}\Kayitlar"; Flags: external skipifsourcedoesntexist onlyifdoesntexist recursesubdirs createallsubdirs uninsneveruninstall

[InstallDelete]
Type: files; Name: "{userdesktop}\OSysDoc.lnk"
#endif

[Icons]
Name: "{group}\OSysDoc"; Filename: "{app}\OSysDoc.exe"
Name: "{autodesktop}\OSysDoc"; Filename: "{app}\OSysDoc.exe"; Tasks: masaustu

[UninstallRun]
; Haftalik kontrol acik kaldiysa gorevi de kaldirilir.
Filename: "{sys}\schtasks.exe"; Parameters: "/Delete /TN ""OSysDoc haftalik kontrol"" /F"; Flags: runhidden; RunOnceId: "HaftalikKontrol"
; Program gidince engeller de kalkar; yoksa kaldiracak ekran kalmaz.
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -Command ""Remove-NetFirewallRule -Group OSysDoc -ErrorAction SilentlyContinue"""; Flags: runhidden; RunOnceId: "Engeller"

[Run]
Filename: "{app}\OSysDoc.exe"; Description: "{cm:LaunchProgram,OSysDoc}"; Flags: nowait postinstall skipifsilent runascurrentuser
