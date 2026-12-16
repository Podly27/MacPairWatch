# MacPairWatch

Český monitor aplikací pro dvojici Maců s čipy M5 a M3 na stejném iCloud Drivu. Vyžaduje macOS 13 nebo novější. Na každém počítači používá čip jako označení zařízení. Nepoužívejte se dvěma Macy stejné řady.

## Instalace na každém Macu

S nainstalovanými Xcode Command Line Tools spusťte v adresáři projektu

```sh
./build.sh
./install.command
```

Sestavení obsahuje jednoduchý test porovnání. Aplikace má lokální ad hoc podpis. Instalátor vytvoří ~/Applications/MacPairWatch.app a uživatelský LaunchAgent pro spuštění při přihlášení. Kliknutím na ⇄ v horní liště zobrazíte rozdíly. Tečka označuje rozdíl nebo problém s kontrolou. Zavření okna ponechá monitor běžet.

Každých 15 minut za běhu porovná aplikace v /Applications a ~/Applications včetně jedné úrovně podsložek. Ve složce MacBook Sync na iCloud Drivu ukládá Watch-M3.json a Watch-M5.json obsahující názvy, identifikátory, verze a čas. Místní kopie je v ~/Library/Caches/MacPairWatch. Pokud druhý JSON chybí, zkusí starší M3.tsv nebo M5.tsv se záhlavím a prvními třemi sloupci ID, název, verze. Offline je porovnání možné jen s dostupnou místní inventurou. Čas udává kontrolu na zařízení a nepotvrzuje dokončené nahrání do iCloudu.

Monitor nemění aplikace ani dokumenty. Rozdílné verze ukazuje v pořadí M5 → M3 bez určení vhodné aktualizace. Balíčky se stejným ID seskupuje. OrcaSlicer a Raspberry Pi Imager páruje podle jména. Nečitelné složky mohou omezit výsledky.

## Odinstalace

```sh
launchctl bootout "gui/$UID/local.macpairwatch.monitor"
```

Poté přesuňte do koše ~/Library/LaunchAgents/local.macpairwatch.monitor.plist a ~/Applications/MacPairWatch.app. Případně odstraňte lokální kopii a oba soubory Watch na iCloudu.
