# PoseStore per iOS

Prototipo SwiftUI per iPhone e iPad, da iOS 17. Progetto separato da [Pose's Ipa Loader per Windows](https://github.com/enricopos9-cpu/PoseIpaLoader).

## Versione 0.8.0 in sviluppo

In **Impostazioni → Azioni su iPhone** puoi abilitare l’integrazione facoltativa con SideStore. Per una versione online compatibile, **Esplora → Installa con SideStore** propone di inoltrare l’indirizzo HTTPS completo dopo conferma. Puoi anche inoltrare la sorgente. Controlla il dominio prima di proseguire. SideStore gestisce il proprio account, riscarica l’IPA e gestisce firma e installazione. Il controllo della copia locale di PoseStore non si applica al nuovo download. Per un file locale usa la condivisione iOS o il Loader. [Schemi URL di SideStore](https://docs.sidestore.io/docs/advanced/url-schema).

Per un comando di rinnovo già funzionante inserisci il suo nome in **Azioni su iPhone** e richiamalo da **Scadenze**. PoseStore passa a [Comandi Rapidi](https://support.apple.com/guide/shortcuts/apd624386f42/ios) solo il nome del comando. L’apertura non garantisce il completamento.

L’azione nativa **Richiedi rinnovo di PoseStore sul PC** prepara la richiesta USB e può essere inserita in un’automazione personale. Sostituisce la precedente richiesta di PoseStore mantenendo quelle delle altre app. Richiede conferma nel Loader. PoseStore non integra un motore indipendente di firma o JIT.

## Versione 0.7.0

In Scadenze scegli **Richiedi rinnovo sul PC** per PoseStore o una delle app presenti in libreria. La richiesta contiene solo l’identificativo dell’app e la data, salvati nel file condiviso Pose-Renewals.json. Sul PC seleziona il dispositivo collegato via USB, apri **Rinnovi → Richieste PoseStore** e conferma l’app. Il Loader usa la copia che ha già gestito per quel dispositivo. Rimuovi la richiesta dall’iPhone dopo l’operazione. Le richieste non effettuano firme sul telefono.

Le importazioni fallite o interrotte restano in sospeso fino alla chiusura dell’app. Puoi ritentarle senza ripetere quelle completate. Se File non concede più l’accesso seleziona nuovamente l’originale. Gli errori di sorgente lasciano disponibile la copia locale e offrono un tentativo mirato. L’aggiornamento degli indici all’apertura di Esplora è opzionale. Timeout e interruzioni temporanee attivano un secondo tentativo solo per gli indici.

## Versione 0.6.0

In **Esplora → +** inserisci l’URL HTTPS di un indice JSON pubblico di cui ti fidi. Sono supportati più indici con name e apps, ciascuna app con name, bundleIdentifier e versions in ordine dalla più recente. Ogni versione richiede version e downloadURL HTTPS. Sono riconosciuti anche versione e URL direttamente sulla scheda. Le voci non valide vengono saltate. Se non rimane alcuna voce valida, la copia precedente viene conservata.

Usa la freccia circolare per rileggere gli indici. Le schede restano disponibili offline. Preferite raggruppa per bundle ID. Novità confronta la prima versione compatibile con i requisiti iOS dichiarati e la versione più alta in libreria, con ordinamento numerico. Non distingue build con la stessa versione, non legge lo stato di installazione e non aggiorna automaticamente le app.

Il download controlla ID, versione e SHA-256 se dichiarato. Non autentica la sorgente. Nessun servizio centrale PoseStore è necessario, ma ogni aggiornamento o download contatta il relativo fornitore. Limiti di 5 MiB e 5000 app per indice, 4 GiB per IPA. Prevedi spazio per il download e la copia locale.

Per installare scegli **Prepara per Windows**, collega via USB e usa **Importa da PoseStore** nel Loader aggiornato. Vengono elencate solo le esportazioni con impronta completa. Seleziona quella desiderata, controlla il riepilogo e premi **Installa**. Firma e rinnovi avvengono sul PC. La procedura manuale sotto rimane disponibile.

## Versione 0.5.0

Con Xcode 26, navigazione nativa e controlli flottanti Liquid Glass su iOS 26. Materiali standard sui sistemi precedenti. In Impostazioni puoi provare e disattivare separatamente i suoni e il feedback tattile. I tre effetti sono generati da Scripts/sounds.py e inclusi nell’app.

Il workflow manuale include PoseStore.ipa e PoseStore.ipa.sha256 nello stesso artefatto per il Loader Windows. La compilazione non viene avviata dal Loader.

## Versione 0.4.0

In **Catalogo** scegli un indice [Packages](https://wiki.debian.org/DebianRepository/Format) locale in UTF-8 non compresso, fino a 16 MiB e 20.000 voci. È supportato un indice alla volta. Ogni voce richiede Package, Version e Architecture. Le combinazioni duplicate vengono respinte. Il nuovo indice sostituisce quello precedente solo dopo la lettura completa.

Cerca nome, ID o categoria e filtra per architettura. Il filtro include anche le voci universali all. Nei dettagli puoi leggere Depends e scegliere un file da confrontare con SHA256 e Size, se disponibile. Limite di 4 GiB. La corrispondenza riguarda i byte del file rispetto all’indice locale. Non vengono verificati la provenienza dell’indice, la struttura interna del DEB, la compatibilità o le dipendenze installate. Nessun pacchetto viene eseguito o installato.

## Versione 0.3.0

### Passaggio a Windows via USB

1. Apri un pacchetto in PoseStore e scegli **Prepara per Windows**. Serve spazio per una seconda copia. PoseStore confronta la copia con l’impronta salvata all’importazione e non sovrascrive file differenti.
2. Collega l’iPhone al PC. In [Dispositivi Apple](https://support.apple.com/it-it/120402) seleziona il dispositivo, poi **File → PoseStore**. Seleziona il file indicato e scegli **Salva**.
3. In Pose’s Ipa Loader scegli l’IPA salvata. Il trasferimento non avvia l’installazione.
4. Puoi rimuovere la copia esportata dall’app File, nella cartella locale PoseStore. Rimuovere il pacchetto dalla libreria non cancella le copie esportate. La libreria privata rimane separata dai documenti condivisi.

### Confronto tra importazioni

I dettagli mostrano le categorie di accesso riconosciute nell’Info.plist principale e la variazione di dimensione rispetto all’importazione precedente con lo stesso bundle ID. L’ordine è cronologico. Il confronto non certifica l’identità dell’autore né i permessi effettivi. Per i pacchetti della versione 0.2 esegui **Impostazioni → Verifica libreria** una volta.

### Libreria offline

La libreria funziona senza un server PoseStore. Per lavorare offline scegli IPA già scaricate in File. Un provider cloud potrebbe richiedere Internet per scaricare gli originali.

- Seleziona più file insieme. Le copie vengono elaborate una alla volta, con percentuale quando la dimensione è disponibile. Annullando si conservano i pacchetti già completati. Un errore non interrompe la coda.
- In Impostazioni, usa **Verifica libreria** per rileggere le copie e confrontarle con le impronte SHA-256 calcolate durante l’importazione. Per ripristinare una copia alterata seleziona di nuovo lo stesso originale. Questa verifica rileva variazioni locali e non autentica il produttore.
- All’apertura gli indici mancanti o illeggibili vengono ricostruiti dalle copie integre. Le copie problematiche vengono segnalate separatamente.
- Nei dettagli trovi l’impronta e un avviso se la versione minima di iOS dichiarata supera quella del dispositivo.

## Funzioni

- Importazione di IPA dall’app File, indicizzazione locale e ricerca per nome o bundle ID.
- Controlli su struttura, percorsi, eseguibile dichiarato e metadati. I file dell’app importata non vengono eseguiti né estratti nel filesystem.
- Riconoscimento delle copie identiche. Le copie nella libreria sono escluse dal backup. La rimozione non altera il file di origine.
- Dettaglio delle versioni, requisiti iOS e condivisione delle copie locali.
- Date dei profili incorporati nei pacchetti, distinte dalla scadenza della copia installata di PoseStore.
- Avviso locale facoltativo per PoseStore 24 ore prima della scadenza, se la data è leggibile. Quando riapri PoseStore dopo una nuova firma, aggiorna il promemoria se attivo.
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
