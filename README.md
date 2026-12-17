# MacPairWatch 2.4.0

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

Příchozí soubory jsou v ~/Library/Application Support/MacPairWatch/Příchozí. Každý profil má poslední kopii z druhého Macu a historii podle SHA-256 bez automatického mazání. Složka se otevře ikonou vedle profilu. Při obousměrném provozu jsou originály oddělené. Monitor neslučuje jednotlivá QSO. Automatické převzetí podporují volitelný režim pro KAPLog a samostatný pomocník MorseSync. Importujte jen ověřené kopie a zálohujte originál.

## KAPLog

Automatické převzetí je volitelné. Na každém Macu vyberte místní soubor SQLite nastavený v KAPLogu. Názvy se mohou lišit, například logbook.sqlite a logbook2.sqlite. Začněte ze stejné ověřené kopie a zaškrtněte přebírání po zavření. Monitor při každé kontrole ověřuje cestu podle logBookDbPath v ~/Library/Application Support/KAPlog/config.json. Pokud se cesta změní, vyberte soubor znovu a ověřte společnou historii. Nezapínejte současnou synchronizaci stejné databáze v jiném nástroji. Před střídáním Maců ukončete KAPLog, nechte běžet oba monitory a počkejte na zprávu „Deníky se shodují“. „Přijetí potvrzeno“ znamená uložení přeneseného souboru, nikoli jeho převzetí živou aplikací.

Automaticky se přebírá celý ověřený soubor pouze při navazující historii, stejném schématu a zavřeném deníku bez pomocných souborů SQLite. Před výměnou se zálohuje místní soubor v ~/Library/Application Support/MacPairWatch/KAPLog/Zálohy. Při souběžných úpravách se nic neslučuje. Místní kopii najdete v zálohách a druhou v Příchozí/KAPLog. Historie navazujících revizí má limit 128 změn. I změna metadat SQLite může být vyhodnocena jako rozdíl. Při konfliktu obě kopie porovnejte v KAPLogu mimo aktivní deník.

## Instalace na druhém Macu

Na kartě Aplikace se u aplikace dostupné jen na místním Macu zobrazí **Nainstalovat na druhém počítači**. Oba Macy potřebují MacPairWatch 2.3.0. Odesílatel může přiložit jeden datový export do 25 MB. Před odesláním monitor zkontroluje podpis aplikace a její přijetí Gatekeeperem.

Na druhém Macu zvolte **Přijaté instalace** a potvrďte zobrazené jméno a verzi. Monitor ověří párovací klíč, kontrolní součet archivu, identitu a podpis aplikace. Novou aplikaci umístí do `~/Applications`. Přiložený export uloží do `~/Library/Application Support/MacPairWatch/Příchozí/Instalace` k ručnímu importu. Zapnuté synchronizační profily fungují dál samostatně.

Instalační archiv se předává přes iCloud Drive. Datová příloha a údaje o nabídce jsou navíc zašifrované párovacím klíčem. Obě zařízení musí mít dost místa pro archiv a rozbalení. Po úspěšné instalaci monitor nabídku ze sdílené složky odebere. Tato funkce je určena pro samostatné aplikace. Produkty vyžadující systémové rozšíření nebo zvláštní licenci instalujte postupem jejich vydavatele.

## Dock

V části Data aplikací můžete na obou Macích zapnout synchronizaci připnutých aplikací. Mac A poskytuje pořadí přes šifrovaný soubor Dock-A.mpw v iCloud Drive. Mac B kontroluje seznam při obnově inventury. Před změnou ukládá kopii položky persistent-apps do ~/Library/Application Support/MacPairWatch/Dock/Zalohy. Nastavení se týká levé části Docku. Úpravy pořadí provádějte na Macu A. Pokud aplikace chybí, zobrazí se její název a převzetí počká na další kontrolu.

U známých verzí MacDown 0.7.2 a EseeCloud 4.9.2 uvádí sloupec Instalace důvod omezení na obou stranách. Ignorované aplikace najdete na kartě Ignorované.

## MorseSync

Na kartě **MorseSync** vidíte běh místního pomocníka, stav tréninku a poslední revizi každé aplikace. Tlačítka **Zálohy** otevírají místní kopie pro danou aplikaci. **Zkontrolovat přenos** obnoví zobrazení a vyžádá přenos aktuálního exportu. Přepínač společně řídí přenos tréninku MorseMania a MorseScope. WAV zůstává samostatně na kartě Data aplikací.

Pokud už pomocník běží a používá soubor `~/MacPairWatch-Export/Trenink-Auto.json`, stačí aktualizovat MacPairWatch. Instalátor monitoru zachová samostatného pomocníka a jeho oprávnění.

### První instalace volitelného pomocníka

**Před instalací si zálohujte postup.** První verze MorseMania se převezme z Macu **B**, první verze MorseScope z Macu **A**. Na opačném Macu se vybrané tréninkové položky po záloze nahradí. Pokud vám tento směr nevyhovuje, instalaci nepotvrzujte. Pomocník používá interní předvolby aplikací. Jejich formát se může s aktualizací změnit.

Na obou Macích spusťte alespoň jednou obě tréninkové aplikace a ukončete je. Po instalaci a spárování monitoru spusťte na každém Macu z kořene repozitáře

```sh
./MorseSync/build.sh
./MorseSync/install.command
```

V oknech MorseSync povolte pouze nabídnuté složky Preferences. Přístup platí pro celou vybranou složku. Pomocník přenáší vybrané údaje o lekcích, chybách a cvičeních. Nákupy ani zprávy kodéru do exportu nezahrnuje.

Po zavření aplikace pomocník kontroluje postup po 15 sekundách. Před střídáním Maců počkejte na stejnou revizi na obou kartách. Shoda vyjadřuje porovnání s poslední přijatou verzí. Při souběžných změnách se zachovají obě verze v `~/Library/Application Support/MacPairWatch/Trenink/Zalohy`. Automatické sloučení konfliktů se neprovádí. Zálohy obsahují jen vybrané položky, nepřepisujte jimi celý soubor předvoleb.

Vypnutí přenosu ponechá místní zpracování již přijatých verzí aktivní. Pomocník běží samostatně i po ukončení monitoru. Pro zastavení do příštího přihlášení spusťte `launchctl bootout "gui/$UID/local.macpairwatch.morsesync"`. Pro trvalé odinstalování poté přesuňte do koše `~/Library/LaunchAgents/local.macpairwatch.morsesync.plist` a `~/Applications/MorseSync.app`.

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


### Test tréninku

Na macOS s Pythonem 3 spusťte po sestavení monitoru

```sh
swiftc -D FIXTURE -module-cache-path "$PWD/build/cache" MorseSync/main.swift -o build/training-test
python3 Tests/training.py
```

Test pracuje se dvěma dočasnými profily. Ověřuje opačné počáteční směry, kontejner s UUID, navazující změny oběma směry, zachování cizích předvoleb a konflikt.

## Aktualizace a Baterie BT

Od verze 2.3.2 kontroluje tlačítko Aktualizace nejnovější stabilní vydání na GitHubu. Pro Apple Silicon používá soubory MacPairWatch-arm64.zip a MacPairWatch-arm64.zip.sig. Před instalací se ověří podpis Ed25519, identita aplikace, verze a vestavěný test. Předchozí aplikaci najdete v ~/Library/Application Support/MacPairWatch/Updates.

Na kartě Data aplikací můžete spustit již instalovanou aplikaci Baterie BT a nastavit její spuštění po přihlášení pomocí MacPairWatch. Tlačítko Zpřístupnění otevře systémová oprávnění.

## Složky a Dock ve verzi 2.4.0

Na obou počítačích otevřete Složky. Porovnejte všech 24 znaků a potvrďte pouze shodný kód na důvěryhodných počítačích. Vyberte stejnou existující relativní cestu pod domovskou složkou na obou stranách. Tlačítko ~/.ssh může složku vytvořit. Zahrnuje i privátní klíče, konfiguraci a authorized_keys. Používejte pouze mezi počítači, kterým svěřujete stejné přístupy. Při výměně klíče se přenos pozastaví do dalšího potvrzení.

Samostatná výměna veřejných klíčů X25519, HKDF a AES-GCM. Šifrované kopie se ukládají do iCloud Drive. Lokální klíč, stav s obsahem souborů a zálohy jsou v ~/Library/Application Support/MacPairWatch/Folders, soubory s oprávněním 0600. Zastavení tyto kopie neodstraní. Změny sledují čítače revizí obou stran. Při konfliktu se zachovají místní verze a protější kopie v Zalohy. Pro vyřešení uložte shodný obsah na obou stranách. Smazaný soubor se může obnovit z druhé strany.

Limit 25 MB a 5000 běžných souborů na složku. Bez odkazů, socketů, prázdných složek a metadat. Přijaté soubory mají režim 0600. Nevhodné pro spustitelné programy, databáze a jiné synchronizované složky.

Na kartě Aplikace lze skrýt rozdíly verzí Office při zachování upozornění na chybějící aplikace. Dock přenáší připnuté aplikace z A na B. Čas posledního potvrzení ukazuje, kdy B ověřil pořadí.
