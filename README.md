# MacPairWatch 2.1.1

Monitor aplikací a přenos vybraných dat mezi dvěma Macy s macOS 13 nebo novějším. Oba Macy potřebují při prvním spuštění stejný soukromý iCloud Drive. Názvy se přebírají z LocalHostName. Aktualizace zachová písmena A a B nezávisle na jménu i typu procesoru.

## Instalace

S Xcode Command Line Tools spusťte na každém počítači

```sh
./build.sh
./install.command
```

Na prvním Macu zadejte A a na druhém B. Stejná písmena by vedla k přepisování inventur. Nejdříve spusťte A a počkejte na přenos MacBookPair-v2.bin (u starší instalace Pair-v2.key). Při aktualizaci se použije stávající písmeno. Instalátor vytvoří lokálně podepsanou aplikaci v ~/Applications a uživatelský LaunchAgent. Původní verzi zálohuje v ~/Library/MacPairWatch-backup.*.

## Použití

Klikněte na ⇄ v horní liště. Přehled se aktualizuje jednou za minutu, při otevření okna nebo tlačítkem Synchronizovat. Prohledává /Applications a ~/Applications do hloubky jedné podsložky. Symlinky započítá jen jednou, rozpoznává WrappedBundle. Ignorovat skryje aplikaci na tomto Macu, karta Ignorované ji vrátí. Ignorování neovlivní přenos dat ani inventuru. Monitor neinstaluje aktualizace jiných aplikací.

Na kartě Data aplikací zapněte požadovaný profil na obou Macích. Vybrat umožní odesílat jeden datový soubor do 25 MB na profil. Bez zdroje profil jen přijímá. Vybírejte pouze soubory určené ke sdílení. Při změně se vytvoří nová kopie. SQLite se čte přes zálohovací rozhraní včetně potvrzených transakcí ve WAL. Šifrované či vícesouborové databáze vyžadují export z původní aplikace. Odpojit odpojí zdroj. Vypnutí zastaví nové přenosy profilu, již přenesené kopie zůstanou.

Příchozí soubory jsou v ~/Library/Application Support/MacPairWatch/Příchozí. Každý profil má poslední kopii z druhého Macu a historii podle SHA-256 bez automatického mazání. Složka se otevře ikonou vedle profilu. Při obousměrném provozu jsou originály oddělené. Aplikace neslučuje jednotlivá QSO ani nezapisuje do kontejnerů jiných aplikací. Výjimkou z režimu samostatných kopií je volitelný režim pro KAPLog popsaný níže. Importujte jen ověřené kopie a zálohujte originál. Průběh v aplikaci bez podporovaného exportu nelze tímto nástrojem obnovit.

## KAPLog

Automatické převzetí je volitelné. Na každém Macu vyberte místní soubor SQLite nastavený v KAPLogu. Názvy se mohou lišit, například logbook.sqlite a logbook2.sqlite. Začněte ze stejné ověřené kopie a zaškrtněte přebírání po zavření. Monitor při každé kontrole ověřuje cestu podle logBookDbPath v ~/Library/Application Support/KAPlog/config.json. Pokud se cesta změní, vyberte soubor znovu a ověřte společnou historii. Nezapínejte současnou synchronizaci stejné databáze v jiném nástroji. Před střídáním Maců ukončete KAPLog, nechte běžet oba monitory a počkejte na zprávu „Deníky se shodují“. „Přijetí potvrzeno“ znamená uložení přeneseného souboru, nikoli jeho převzetí živou aplikací.

Automaticky se přebírá celý ověřený soubor pouze při navazující historii, stejném schématu a zavřeném deníku bez pomocných souborů SQLite. Před výměnou se zálohuje místní soubor v ~/Library/Application Support/MacPairWatch/KAPLog/Zálohy. Při souběžných úpravách se nic neslučuje. Místní kopii najdete v zálohách a druhou v Příchozí/KAPLog. Historie navazujících revizí má limit 128 změn. I změna metadat SQLite může být vyhodnocena jako rozdíl. Při konfliktu obě kopie porovnejte v KAPLogu mimo aktivní deník.

## Další aplikace

U PoLo a MorseScope lze tlačítkem Připravit export sledovat soubor ~/MacPairWatch-Export/PoLo.qson nebo ~/MacPairWatch-Export/MorseScope.wav. Export i následný import provádí uživatel v dané aplikaci. Před dalším exportem počkejte na potvrzení předchozího. iCloud drží poslední přenesenou verzi v každém směru, nikoli frontu všech operací. Pokud používáte iCloud deník RUMlogNG, nepřenášejte jeho interní databázi, jen případné samostatné exporty.

## Připojení a soukromí

Povolte na obou počítačích přístup k místní síti. Při zapnuté předvolbě se Macy hledají přes Multipeer Connectivity a Bonjour. Po přijetí platné šifrované inventury se použije přímý přenos. Při nedostupnosti spojení nebo po vypršení platnosti poslední zprávy (150 sekund) se použijí soubory na iCloud Drivu. Online připojení k internetu po spárování není podmínkou přímého spojení. Přijetí souboru druhým Macem se potvrzuje u přímé cesty. U iCloudu lze potvrdit pouze místní zápis do synchronizované složky.

Složka MacBook Sync obsahuje běžné JSON inventury Watch-A a Watch-B s názvem počítače, časem a údaji o aplikacích. Soubory Data-*.mpw jsou šifrované AES-GCM. Sdílený klíč MacBookPair-v2.bin (případně starší Pair-v2.key) se jednou zkopíruje na každý Mac a je ve stejné složce iCloudu, takže přístup k ní umožňuje dešifrování. Složku nesdílejte s dalšími osobami. Příchozí kopie na disku jsou čitelné. Během přímého spojení mohou být inventury na iCloudu starší než inventury v okně.

## Kontrola připojení

V souboru ~/Library/Application Support/MacPairWatch/connection.txt je poslední místní stav a jeho čas v UTC. Stav authenticated-direct znamená přijetí platné šifrované inventury od druhého Macu. Zkontrolujte také čas, protože připojení může zaniknout. Samotné zjištění názvu hostitele nebo existence inventury na iCloudu nepotvrzuje přímý přenos.

Pokud není lokální klíč dostupný, aplikace zkusí obě jména a vyžádá stažení. Stav discovering znamená hledání partnera. Při neúspěchu se automatické hledání obnovuje. Klíče nevkládejte do hlášení chyb ani do Git repozitáře.

Pro PoLo lze přenášet také exporty s příponou .qson. Na druhém Macu uložte kopii a importujte ji až po ověření dat. Neodesílejte interní soubory současně s jinou synchronizační službou pro tutéž databázi.

## Odinstalace

```sh
launchctl bootout "gui/$UID/local.macpairwatch.monitor"
```

Poté přesuňte do koše ~/Library/LaunchAgents/local.macpairwatch.monitor.plist a ~/Applications/MacPairWatch.app. Před případným odstraněním dat ze složek aplikace zálohujte přijaté soubory a párovací klíč.

## Izolovaný test přenosů

Spusťte `./Tests/roundtrip.sh` se zavřeným KAPLogem. Skript vytvoří dva dočasné adresáře, samostatný klíč a zkušební SQLite databázi. Volitelný argument je cesta k prázdnému deníku bez pomocných SQLite souborů. Test pracuje jen s kopií a před vložením testovacích řádků ověřuje, že je prázdná.

Test pokrývá přijetí změn v obou směrech, shodu po přenosu, zachování souběžných úprav a přenos zkušebních bajtů s příponou QSON. Místo sítě používá šifrované zprávy v dočasné složce. Neověřuje živé síťové spojení ani import do PoLo. Po ukončení dočasné soubory odstraní.
