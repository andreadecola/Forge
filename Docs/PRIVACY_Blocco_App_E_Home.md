# Forge — Privacy, blocco app e Home più chiara

Incarico del 06/12/2026 («fai tutto» dopo l'analisi di usabilità e privacy).
Schema database **14** e catalogo **2** invariati: nessuna migrazione.

## Cosa è stato fatto

### Blocco dell'app (EVO-016)
- Interruttore «Blocca l'app» nel Profilo → «Privacy e sicurezza». Usa
  l'autenticazione del telefono (impronta, volto, PIN, sequenza o password di
  sblocco) tramite `local_auth`: Forge **non** gestisce password proprie e non
  ha account.
- Con il blocco attivo l'app parte bloccata (nessun dato per un solo frame) e si
  riblocca dopo più di 1 minuto in background (`kAppLockGracePeriod`). Una breve
  uscita non richiede lo sblocco.
- Attivare o disattivare il blocco richiede l'autenticazione (per non restare
  chiusi fuori e perché non lo disattivi chi ha il telefono in mano).
- Se il telefono non ha più alcun blocco schermo, Forge non può chiedere nulla:
  si apre comunque, per non lasciare l'utente fuori dai propri dati.
- Con il blocco attivo, quando l'app non è in primo piano una copertura nasconde
  la schermata: l'anteprima in «App recenti» non mostra peso o pressione.
  Nessun `FLAG_SECURE`: gli screenshot restano possibili.
- Le preferenze di privacy sono **del dispositivo**: stanno in `app_settings`
  (`appLockEnabled`, `hideSensitiveValues`), non sono incluse nel backup JSON e il
  ripristino di un backup non le modifica.
- Android: `MainActivity` estende `FlutterFragmentActivity`, permesso
  `USE_BIOMETRIC`, temi con genitore `Theme.AppCompat.DayNight`.

### Dati di salute nascosti nella Home
- Peso, variazione, BMI, BMR, TDEE e pressione sono mascherati (••••) **di default**
  e si mostrano con l'icona a forma di occhio; la scelta resta salvata ed è
  modificabile anche dal Profilo.
- Nuova card «Il tuo peso»: peso in evidenza e variazione con freccia; BMI, BMR,
  TDEE e ultima pressione sono sotto «Mostra dettagli», con una breve spiegazione.
  Toccare il peso apre Progressi.

### Backup con password (facoltativa)
- All'esportazione si propone «Proteggi il backup» (almeno 8 caratteri, doppia
  digitazione) oppure «Senza password».
- Cifratura: PBKDF2-HMAC-SHA256 (120.000 iterazioni, scritte nel file) per la
  chiave e AES-256-GCM per cifrare e autenticare. Il file resta `.json`; i dati
  personali non compaiono in chiaro. La password **non è recuperabile**.
- L'importazione riconosce il file cifrato e chiede la password (anche dalla
  schermata iniziale). Password errata e file alterato danno lo stesso messaggio.
- I backup non cifrati restano validi e identici a prima; formato backup v1.
- Implementazione: `lib/data/backup/backup_encryption.dart`.

### Android
- `allowBackup="false"`: i dati sanitari non finiscono nel backup automatico di
  Android/Google. Il backup resta quello dell'app (JSON, con password).
- Nome app «Forge», icona adattiva con la lettera F e splash a tinta unita al
  posto del logo Flutter.

### Pulizia di Home e Progressi
- Rimosse le card duplicate (seconda card dati, «Azioni rapide») e «La tua
  settimana» quando la settimana è vuota (l'invito è già in «Oggi»).
- «Attrezzatura» ora è una voce accanto al catalogo (prima era raggiungibile solo
  dalle azioni rapide). La pressione resta in Progressi.
- Il pulsante del Profilo «Esci» (che chiudeva solo l'app, non faceva alcun
  logout) si chiama ora «Chiudi app».
- Progressi mostra solo le metriche che hanno dati (pianificati, camminate, passi,
  distanza, peso); i minuti sono interi.

### Schede doppie nel piano settimanale
Le schede create dal piano Forge portano il giorno nel nome («Forge Full Body ·
LUN 07/12»); il selettore mostra anche origine e data di creazione.

## Limiti dichiarati
- **Database non cifrato** a riposo (SQLite normale): richiederebbe SQLCipher e una
  migrazione dei dati. Il blocco app e `allowBackup=false` proteggono dall'uso
  ordinario, non da chi estrae il file con strumenti da sviluppatore o telefono
  rooted. Non realizzato in questo incarico.
- La cifratura del backup usa una libreria Dart pura: 120.000 iterazioni PBKDF2 sono
  un compromesso di tempo su telefoni lenti; il numero è nel file e potrà crescere.
- Il blocco app non protegge le notifiche (già generiche, senza dati sanitari).
- Collaudo su telefono reale con impronta/PIN ancora da fare: i test automatici
  usano un autenticatore simulato. La compilazione sull'emulatore non è stata
  verificata in questa sessione (errore di rete locale di Gradle).

## File principali
| Area | File |
|---|---|
| Blocco e preferenze | `core/privacy/privacy_providers.dart`, `app_lock_gate.dart`, `privacy_settings_card.dart`, `app.dart`, `main.dart` |
| Home | `dashboard_page.dart`, `health_summary_card.dart`, `weekly_movement_summary.dart` |
| Backup | `backup_encryption.dart`, `create_external_backup.dart`, `import_external_backup.dart`, `features/backup/presentation/backup_password_dialogs.dart` |
| Android | `AndroidManifest.xml`, `MainActivity.kt`, `res/values*/styles.xml`, `res/mipmap-anydpi-v26`, `res/drawable/ic_launcher_foreground.xml` |
| Test | `privacy_app_lock_test`, `privacy_home_test`, `backup_password_dialogs_test`, `backup_encryption_test`; aggiornati peso Home, piano settimanale, editor |
