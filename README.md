<p align="center"><img src="docs/icona.png" width="160" alt="Niente Nanna"></p>

# Niente Nanna

**Il Mac non va a nanna finché non lo dici tu.** Anche a coperchio chiuso e a batteria.

Niente Nanna è una piccola app per la barra dei menu di macOS. Serve quando un lavoro lungo deve
arrivare in fondo: una build, uno scarico, un agente, una raccolta dati di notte.

- 👀 **Occhi aperti**: il Mac è sveglio. 🌙 **Luna**: il Mac può dormire come sempre.
- **Niente nanna**: sveglio finché non lo spegni.
- **Niente nanna per…** 15 min, 30 min, 1, 2, 4 o 8 ore, oppure **fino alle 8 di mattina**. Accanto
  all'icona compare il tempo che manca.
- **Anche a coperchio chiuso**: resta sveglio anche col coperchio abbassato.
- **Tieni acceso lo schermo**: oltre al Mac, non si spegne nemmeno lo schermo.
- **Batteria**: a batteria si ferma da solo al 20% (oppure al 10, 30 o 50%, o mai).
- **Apri al login**: parte quando accendi il Mac.
- **Esci** o **A nanna**: il Mac torna esattamente com'era.

Il menu è in italiano. Funziona su macOS 13 o successivi, sia Apple Silicon sia Intel.

## Installazione

### Con un comando (consigliato)

Apri il Terminale e incolla:

```sh
curl -fsSL https://raw.githubusercontent.com/Andreavisi1/niente-nanna/main/install.sh | sh
```

Scarica l'ultima versione, la mette in Applicazioni e la apre. Lo stesso comando serve anche per
aggiornarla.

### Con l'immagine disco

1. Scarica `NienteNanna.dmg` dall'[ultimo rilascio](https://github.com/Andreavisi1/niente-nanna/releases/latest).
2. Aprila e trascina **Niente Nanna** in **Applicazioni**.
3. La prima volta macOS la blocca, perché l'app non è firmata con un certificato Apple a pagamento.
   Vai in **Impostazioni di Sistema → Privacy e sicurezza**, scorri in fondo e premi **Apri comunque**.
   In alternativa, dal Terminale:
   `xattr -dr com.apple.quarantine "/Applications/Niente Nanna.app"`.

### Dal codice

Servono i Command Line Tools di Xcode (`xcode-select --install`).

```sh
git clone https://github.com/Andreavisi1/niente-nanna.git
cd niente-nanna
./build.sh --installa
```

## A coperchio chiuso

A coperchio aperto basta un'asserzione di sistema: è quello che fa anche `caffeinate`, e non serve
nessuna password. A coperchio chiuso macOS mette comunque il Mac a dormire, a meno di cambiare
un'impostazione di sistema con `pmset -a disablesleep 1`, che richiede i permessi di amministratore.

La prima volta che accendi **Anche a coperchio chiuso**, l'app chiede la password del Mac **una volta
sola**. Con quella installa in `/etc/sudoers.d/niente-nanna` una regola che le permette di lanciare
soltanto questi due comandi, e nient'altro:

```
pmset -a disablesleep 1
pmset -a disablesleep 0
```

`visudo` controlla la regola prima di installarla. Puoi toglierla quando vuoi da **Altro → Togli il
permesso del coperchio**.

Il sonno a coperchio chiuso torna normale:

- quando il tempo scelto finisce;
- quando scegli **A nanna** o **Esci**, quando fai logout o spegni il Mac;
- se l'app viene chiusa a forza mentre c'è un tempo in corso. In quel caso ci pensa un piccolo
  processo «guardiano» alla scadenza, e al riavvio l'app rimette comunque tutto a posto;
- se l'app va in crash: se è attiva l'apertura al login, macOS la riapre e lei riprende o chiude la
  sessione.

Se qualcun altro aveva già spento il sonno a mano (`sudo pmset -a disablesleep 1`), Niente Nanna se ne
accorge, non lo tocca e lo segnala nel menu con **Rimetti il sonno normale**.

## Dal Terminale e da Comandi rapidi

```sh
open -g "nientenanna://sveglio"                          # niente nanna, senza limite
open -g "nientenanna://sveglio?ore=2"                    # per 2 ore
open -g "nientenanna://sveglio?minuti=45"                # per 45 minuti
open -g "nientenanna://sveglio?fino=7:30&coperchio=1"    # fino alle 7:30, anche a coperchio chiuso
open -g "nientenanna://nanna"                            # torna normale
```

Comodo prima di un lavoro lungo, ad esempio `open -g "nientenanna://sveglio?ore=3" && ./scarica-tutto.sh`.

## Attenzione

- Un Mac chiuso nello zaino che non dorme si scalda. In viaggio usa un tempo, non «senza limite».
- Mentre è attiva la modalità coperchio, anche «Stop» dal menu Apple non mette il Mac a dormire.
- Se lo togli a mano mentre la modalità coperchio è accesa, rimetti il sonno con
  `sudo pmset -a disablesleep 0`.

## Disinstallare

Dal menu: **Altro → Disinstalla Niente Nanna…**. Oppure a mano:

```sh
pkill -x NienteNanna
rm -rf "/Applications/Niente Nanna.app" ~/Library/LaunchAgents/io.github.andreavisi1.nientenanna.plist \
  "$HOME/Library/Application Support/Niente Nanna"
defaults delete io.github.andreavisi1.nientenanna
sudo rm -f /etc/sudoers.d/niente-nanna
```

## Per chi sviluppa

```
Sources/Motore.swift    la logica (sessione, scadenza, batteria, coperchio), senza interfaccia
Sources/Energia.swift   IOKit, pmset, batteria, il guardiano, il permesso, le preferenze
Sources/App.swift       la barra dei menu, il menu, l'apertura al login, i comandi nientenanna://
tests/                  le prove: un sistema finto e un pmset finto
tools/icona.swift       disegna l'icona (Resources/NienteNanna.icns)
```

```sh
./prove.sh                 # prove: non toccano il sonno vero del Mac
./build.sh --pacchetti     # build/NienteNanna.dmg e build/NienteNanna.zip
```

Un rilascio nuovo: aggiorna `VERSION`, poi `git tag v$(cat VERSION) && git push --tags`. GitHub
Actions compila, prova e pubblica dmg e zip nei Rilasci.

## Grazie

L'idea viene da [Insonnia](https://github.com/nunziogianfelice/insonnia) di Nunzio Gianfelice.

## Licenza

MIT
