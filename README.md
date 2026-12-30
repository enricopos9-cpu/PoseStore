# PoseStore per iOS

Prototipo SwiftUI per iPhone e iPad, da iOS 17. Progetto separato da [Pose's Ipa Loader per Windows](https://github.com/enricopos9-cpu/PoseIpaLoader).

## Funzioni della prima versione

- Importazione di IPA dall’app File, indicizzazione locale e ricerca per nome o bundle ID.
- Controlli su struttura, percorsi, eseguibile dichiarato e metadati. I file dell’app importata non vengono eseguiti né estratti nel filesystem.
- Riconoscimento delle copie identiche. Le copie nella libreria sono escluse dal backup. La rimozione non altera il file di origine.
- Dettaglio delle versioni, requisiti iOS e condivisione delle copie locali.
- Date dei profili incorporati nei pacchetti, distinte dalla scadenza della copia installata di PoseStore.
- Avviso locale facoltativo per PoseStore 24 ore prima della scadenza, se la data è leggibile. Riprogrammare l’avviso dopo una nuova firma.
- Tema di sistema, chiaro e scuro. Interfaccia italiana e controlli di navigazione nativi.

## Limiti

Questa versione non accede all’account Apple, non firma né installa IPA e non rinnova in autonomia. Il profilo viene letto a scopo informativo e la sua presenza non autentica il pacchetto. Il controllo CRC riguarda solo i metadati letti. Limiti di importazione pari a 4 GiB per file, 12 GiB dichiarati totali, 60.000 voci e 4 MiB per documento di metadati.

## Test e compilazione

Il workflow GitHub Actions è esclusivamente manuale. Un push non attiva alcun job. Prima di avviarlo controllare la disponibilità dei minuti macOS e dello spazio per gli artefatti. Il limite complessivo è 12 minuti per esecuzione.

Su macOS con Xcode 26, Swift e XcodeGen, eseguire dalla radice del progetto i comandi desiderati.

```bash
swift test
xcodegen generate
bash Scripts/simulator.sh
bash Scripts/package.sh
```

I test Swift verificano importazione, file ambigui e danneggiati, profili, deduplicazione e riapertura. Il test di interfaccia apre la libreria, passa alle scadenze e cambia tema nelle impostazioni. Lo script per il simulatore preferisce un iPhone 17 disponibile.

Il pacchetto prodotto è `output/PoseStore.ipa`, privo di firma. Il workflow conserva l’artefatto per un giorno. Non inserire nel repository credenziali Apple, file di pairing, certificati o IPA personali.

## Dipendenze

[ZIPFoundation 0.9.21](https://github.com/weichsel/ZIPFoundation/tree/0.9.21) è usata per la lettura degli archivi. La licenza è inclusa in ZIPFoundation-LICENSE.txt. L’icona riprende il logo di Pose’s Ipa Loader.

Made by EnricoPos.
