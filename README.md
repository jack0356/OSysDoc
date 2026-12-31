<p align="center"><img src="resimler/logo.png" width="420" alt="OSysDoc: Operating System Maintenance Doctor"></p>

**OSysDoc** checks Windows, rates what it finds and repairs problems with the button next to them. The interface is available in English, German, French, Spanish, Italian, Portuguese, Russian and Turkish.

> **What has been tested.** OSysDoc has been tested on one computer and in Windows Sandbox, where most repairs were run on faults made on purpose (see `deneme`). Driver, physical disk, recovery environment and system file (DISM/SFC) repairs have not been proven on a real fault yet. Make a backup before large repairs and report problems under [Issues](../../issues).

*Türkçe açıklama aşağıda.*

![OSysDoc health screen with example results](resimler/health.png)

## What it does

- **Health:** about 50 checks of drivers, disks, system files, the registry, services, Windows Update, the network and security. Each result is rated Healthy, Attention or Urgent, with problems at the top of the list.
- **Diagnosis:** choose what is wrong ("No sound", "The computer is slow", "The printer does not work") and OSysDoc runs only the related checks. *What Changed?* puts crashes of the last 30 days next to the updates, drivers and programs installed just before them.
- **Repair:** every repair shows the exact command before it runs. Repair one item, or tick several and let them run one after another.
- **Maintenance:** newer drivers from Microsoft's catalog (the old driver is backed up first), newer versions of your programs through winget, temporary files, large folders and duplicate files. Registry entries of removed programs are listed too, as harmless: deleting them does not make Windows faster. *Disk* says what each large folder is, and can send your own files and download caches to the Recycle Bin after you approve, or ignore them. *Memory* lists the programs using the most memory and can ask them to close (never by force).
- **System:** installed programs, startup items, privacy settings and hardware details. Privacy changes can be undone.
- **Firewall:** see which programs are online and block one with a click, using Windows' own firewall. Everything else stays allowed; it does not block by default.
- **Restore:** backups made before a registry entry was deleted, with a button to put back what is missing, and a backup of all vendor drivers.
- **Weekly check:** off by default. If you turn it on, a Windows task scans once a week and shows a notification only when there is a new problem. It repairs nothing.
- **Dark and light theme:** the button next to the language menu switches between them.

![Choosing what is wrong](resimler/diagnosis.png)

![App Updates menu with an example list, in the light theme](resimler/updates.png)

After a repair, OSysDoc scans the item again and says whether it is fixed, still broken (and why), or waiting for a restart.

Scanning changes nothing. A restore point is requested before the first repair, registry entries are backed up before they are deleted, and duplicates go to the Recycle Bin.

## Install

Download `OSysDoc-Setup-1.0.0.exe` from [Releases](../../releases) and run it. It needs Windows 11 (x64) and administrator permission.

The setup file is not digitally signed, so Windows SmartScreen may warn you. Choose *More info*, then *Run anyway*, only if you downloaded it from this page.

To uninstall, open Windows *Settings > Apps > Installed apps* and remove OSysDoc. Backups and reports in the `Kayitlar` folder are kept; delete that folder by hand if you do not need them.

## Privacy

OSysDoc sends no data about you or your computer to its developer. It goes online only to test the connection, compare the clock with `time.windows.com`, ask Microsoft for newer drivers, read the latest version number from `api.github.com` and, in the *Updates* menu, let Windows' own `winget` look for newer versions of your programs. Drivers and programs are downloaded only when you press the button; OSysDoc never updates itself. The weekly check, if you turn it on, makes the same connection, clock and version requests. Like any web request, these show your IP address to the service that answers. Reports and backups stay in the `Kayitlar` folder next to the program.

*Report a Problem* prepares a text with paths, account and computer names, e-mail and network addresses removed, and shows it to you first. Nothing is sent: you paste it into a GitHub issue yourself, and issues are public.

## Build it yourself

Install [Inno Setup 6](https://jrsoftware.org/isdl.php), then run:

```powershell
powershell -ExecutionPolicy Bypass -File kurulum\derle.ps1
```

The setup file is written to the `cikti` folder.

## Code signing policy

Releases are **not signed yet**, so Windows may show an "unknown publisher" warning. Until this section says otherwise, OSysDoc files carry no signature. Each release lists the SHA-256 of its setup file.

From version 0.15.0 on, GitHub also records which source each setup file was built from. This is not a Windows signature and does not remove the warning, but anyone can check it with the [GitHub CLI](https://cli.github.com):

```powershell
gh attestation verify OSysDoc-Setup-1.0.0.exe --repo jack0356/OSysDoc
```

- Author, reviewer and approver: [jack0356](https://github.com/jack0356)
- Every setup file is built from the source in this repository by [GitHub Actions](../../actions).
- What the program sends over the network is listed under [Privacy](#privacy).

## Add a language

Copy `program/Diller/en.txt` to a two-letter name such as `de.txt`, put the language name in the first line and translate the text after each `=>`. The language menu in the program picks it up. The translations other than Turkish and English were made with AI help and have not been checked by native speakers; corrections are welcome.

---

## Türkçe

**OSysDoc** Windows 11'i (x64) tarar, bulduklarını Sağlam, Dikkat ve Acil diye derecelendirir, sorunları yanındaki düğmeyle onarır.

- **Sağlık:** sürücüler, diskler, sistem dosyaları, kayıt defteri, servisler, güncellemeler, ağ ve güvenlik için yaklaşık 50 kontrol. Sorunlular listenin en üstünde durur.
- **Teşhis:** "Ses gelmiyor", "Bilgisayar yavaş" gibi derdini seçersin, yalnız ilgili kontroller çalışır. *Ne Değişti?* son 30 günün çökmelerini, hemen öncesinde kurulan güncelleme, sürücü ve programlarla yan yana gösterir.
- **Bakım:** sürücü güncelleme, winget ile program güncelleme, geçici dosyalar, büyük klasörler ve kopya dosyalar. Silinmiş programlardan kalan kayıtlar da görünür ama zararsız sayılır: silmek bilgisayarı hızlandırmaz. *Disk*, büyük klasörlerin ne olduğunu yazar; kendi dosyalarını ve indirme önbelleklerini onayınla Geri Dönüşüm Kutusu'na gönderir ya da yoksayar. *Bellek*, en çok bellek kullanan programları listeler ve istersen kapanmalarını ister (zorlamaz).
- **Sistem:** kurulu programlar, başlangıç öğeleri, gizlilik ayarları ve donanım bilgisi.
- **Güvenlik Duvarı:** internete bağlanan programları gösterir, istediğini tek düğmeyle Windows'un kendi güvenlik duvarında engeller. Engellemediklerin açık kalır.
- **Geri Al:** silinmeden önce yedeklenen kayıtlar, eksik olanları geri koyan düğmeyle; bütün üretici sürücülerinin yedeği.
- **Haftalık Kontrol:** kapalı gelir. Açarsan haftada bir tarar, yalnız yeni bir sorun varsa bildirim gösterir, hiçbir şeyi onarmaz.
- **Koyu ve açık tema:** dil düğmesinin yanındaki düğmeyle değişir.

Onarımdan sonra program o maddeyi yeniden tarar; düzeldiğini, düzelmediğini (ve sebebini) ya da yeniden başlatma beklediğini söyler.

**Neler denendi:** Program tek bilgisayarda ve Windows Sandbox'ta denendi. Onarımların çoğu Sandbox'ta bilerek yapılan arızalarda çalıştırıldı; sürücü, fiziksel disk, kurtarma ortamı ve sistem dosyası (DISM/SFC) onarımları henüz gerçek arızada kanıtlanmadı. Büyük onarımlardan önce yedek al, sorunları [Issues](../../issues) sayfasına yaz.

Tarama hiçbir şeyi değiştirmez. Her onarım, çalıştıracağı komutu önce gösterir.

Program geliştiricisine hiçbir veri göndermez. İnternete bağlantıyı denemek, saati karşılaştırmak, Microsoft'tan sürücü sormak, GitHub'dan son sürüm numarasını okumak ve Güncellemeler menüsünde Windows'un winget aracıyla programlarının yeni sürümlerine bakmak için çıkar. Sürücü ve programlar ancak sen düğmeye basınca iner; OSysDoc kendini güncellemez. Haftalık kontrolü açarsan o da bağlantı, saat ve sürüm için aynı yerlere çıkar. "Sorun Bildir" kişisel bilgileri silinmiş bir metin hazırlar ve önce sana gösterir; GitHub'a sen yapıştırırsın, yazılanları herkes görür.

**Kurulum:** [Releases](../../releases) sayfasından `OSysDoc-Setup-1.0.0.exe` dosyasını indirip çalıştır. Dosya dijital imzalı olmadığı için Windows uyarı gösterebilir.

**Yapım:** Fikir ve yönlendirme [jack0356](https://github.com/jack0356). Claude Opus 5.6 (Anthropic) ile yazılmıştır.

## Credits

Designed and directed by [jack0356](https://github.com/jack0356). Written with Claude Opus 5.6 (Anthropic).

## License

[MIT](LICENSE). Third-party notices are in [Lisanslar.txt](program/Lisanslar.txt).
