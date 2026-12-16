# MacPairWatch 1.1.1

Český monitor aplikací pro dvojici Maců se společným iCloud Drivem. Funguje i na dvou počítačích se stejným čipem. V horní liště a v přehledu používá místní název hostitele (LocalHostName). Při shodě názvů v přehledu přidá (A) a (B).

## Změny ve verzi 1.1.1

Monitor rozpoznává název, verzi a identifikátor aplikací pro iPhone a iPad prostřednictvím WrappedBundle. Symbolické odkazy na stejnou aplikaci započítá jen jednou. Dvě samostatné kopie se stejným identifikátorem dál zobrazí jako duplicitu.

## Instalace a aktualizace

Na každém Macu s macOS 13 nebo novějším a Xcode Command Line Tools spusťte v adresáři projektu

```sh
./build.sh
./install.command
```

Na prvním Macu zadejte A a na druhém B. Použijte vždy odlišná písmena, jinak budou oba Macy přepisovat stejnou inventuru. Přejmenování počítače nemění písmeno. Při aktualizaci z 1.0 instalátor převezme původní pozici (M5 jako A, M3 jako B), zálohuje aplikaci i LaunchAgent v ~/Library a restartuje monitor. Aktualizujte oba Macy. Verze 1.1 umí číst starší soubory Watch-M5.json, Watch-M3.json a TSV, ale zapisuje už jen do nového formátu.

Sestavení obsahuje testy porovnání, migrace a názvů. Sestavení používá architekturu místního Macu. Aplikace má lokální ad hoc podpis. Instalátor vytvoří ~/Applications/MacPairWatch.app a uživatelský LaunchAgent pro spuštění při přihlášení.

## Použití a soukromí

Klikněte na ⇄ v horní liště. Tečka označuje rozdíl nebo problém s kontrolou. Zavření okna ponechá monitor běžet. Každých 15 minut za běhu porovná aplikace v /Applications a ~/Applications včetně jedné úrovně podsložek. Ve složce MacBook Sync na iCloud Drivu ukládá Watch-A.json a Watch-B.json obsahující místní název hostitele, názvy aplikací, identifikátory, verze a čas. Místní kopie je v ~/Library/Caches/MacPairWatch. Offline je porovnání možné jen s dostupnou místní inventurou. Čas udává kontrolu na zařízení a nepotvrzuje dokončené nahrání do iCloudu.

Monitor nemění aplikace ani dokumenty. Rozdílné verze ukazuje v pořadí A → B bez určení vhodné aktualizace. Balíčky se stejným ID seskupuje. OrcaSlicer a Raspberry Pi Imager páruje podle jména. Nečitelné složky mohou omezit výsledky.

## Odinstalace

```sh
launchctl bootout "gui/$UID/local.macpairwatch.monitor"
```

Poté přesuňte do koše ~/Library/LaunchAgents/local.macpairwatch.monitor.plist a ~/Applications/MacPairWatch.app. Případně odstraňte lokální kopii a oba soubory Watch na iCloudu.
