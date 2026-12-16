# MacPairWatch 2.0

Monitor aplikací a přenos vybraných dat mezi dvěma Macy s macOS 13 nebo novějším. Oba Macy potřebují při prvním spuštění stejný soukromý iCloud Drive. Názvy se přebírají z LocalHostName. Aktualizace zachová písmena A a B nezávisle na jménu i typu procesoru.

## Instalace

S Xcode Command Line Tools spusťte na každém počítači

```sh
./build.sh
./install.command
```

Na prvním Macu zadejte A a na druhém B. Stejná písmena by vedla k přepisování inventur. Nejdříve spusťte A a počkejte na přenos Pair-v2.key. Při aktualizaci se použije stávající písmeno. Instalátor vytvoří lokálně podepsanou aplikaci v ~/Applications a uživatelský LaunchAgent. Původní verzi zálohuje v ~/Library/MacPairWatch-backup.*.

## Použití

Klikněte na ⇄ v horní liště. Přehled se aktualizuje jednou za minutu, při otevření okna nebo tlačítkem Synchronizovat. Prohledává /Applications a ~/Applications do hloubky jedné podsložky. Symlinky započítá jen jednou, rozpoznává WrappedBundle. Ignorovat skryje aplikaci na tomto Macu, karta Ignorované ji vrátí. Ignorování neovlivní přenos dat ani inventuru. Monitor neinstaluje aktualizace jiných aplikací.

Na kartě Data aplikací zapněte požadovaný profil na obou Macích. Vybrat umožní odesílat jeden datový soubor do 25 MB na profil. Bez zdroje profil jen přijímá. Vybírejte pouze soubory určené ke sdílení. Při změně se vytvoří nová kopie. SQLite se čte přes zálohovací rozhraní včetně potvrzených transakcí ve WAL. Šifrované či vícesouborové databáze vyžadují export z původní aplikace. Odpojit odpojí zdroj. Vypnutí zastaví nové přenosy profilu, již přenesené kopie zůstanou.

Příchozí soubory jsou v ~/Library/Application Support/MacPairWatch/Příchozí. Každý profil má poslední kopii z druhého Macu a historii podle SHA-256 bez automatického mazání. Složka se otevře ikonou vedle profilu. Při obousměrném provozu jsou originály oddělené. Aplikace neslučuje řádky deníků ani nezapisuje do kontejnerů jiných aplikací. Importujte jen ověřené kopie a zálohujte originál. Průběh v aplikaci bez podporovaného exportu nelze tímto nástrojem obnovit.

## Připojení a soukromí

Povolte na obou počítačích přístup k místní síti. Při zapnuté předvolbě se Macy hledají přes Multipeer Connectivity a Bonjour. Po přijetí platné šifrované inventury se použije přímý přenos. Při nedostupnosti spojení nebo po vypršení platnosti poslední zprávy (150 sekund) se použijí soubory na iCloud Drivu. Online připojení k internetu po spárování není podmínkou přímého spojení. Přijetí souboru druhým Macem se potvrzuje u přímé cesty. U iCloudu lze potvrdit pouze místní zápis do synchronizované složky.

Složka MacBook Sync obsahuje běžné JSON inventury Watch-A a Watch-B s názvem počítače, časem a údaji o aplikacích. Soubory Data-*.mpw jsou šifrované AES-GCM. Sdílený klíč Pair-v2.key se jednou zkopíruje na každý Mac a je ve stejné složce iCloudu, takže přístup k ní umožňuje dešifrování. Složku nesdílejte s dalšími osobami. Příchozí kopie na disku jsou čitelné. Během přímého spojení mohou být inventury na iCloudu starší než inventury v okně.

## Odinstalace

```sh
launchctl bootout "gui/$UID/local.macpairwatch.monitor"
```

Poté přesuňte do koše ~/Library/LaunchAgents/local.macpairwatch.monitor.plist a ~/Applications/MacPairWatch.app. Před případným odstraněním dat ze složek aplikace zálohujte přijaté soubory a párovací klíč.
