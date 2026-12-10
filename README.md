<p align="center"><img src="docs/icona.png" width="160" alt="Insomnia"></p>

# Insomnia

**Your Mac stays awake until you say so.** Even with the lid closed.

Insomnia is a small menu bar app for macOS, made for long jobs that must finish: a build, a
download, an agent, a data pipeline that runs at night.

*[Italiano più sotto](#italiano).*

- 👀 **Eyes open**: your Mac is awake. 🌙 **Moon**: your Mac sleeps as usual.
- **Stay awake**: until you turn it off.
- **Stay awake for…** 15 or 30 minutes, 1, 2, 4 or 8 hours, or **until 9 AM**. The time left shows
  next to the icon.
- **Awake while charging**: while plugged in it stays awake, even closed. Unplug it and it sleeps
  normally again. Good for jobs that run every night.
- **Even with the lid closed**: the manual modes keep it awake with the lid down too.
- **Keep the display on**, **battery limit** (stops at 20%, or 10, 30, 50%, or never), **open at login**.
- **Quit** or **Go back to sleep**: your Mac goes back exactly to how it was.

English or Italian, following your Mac's language. macOS 13 or later, Apple Silicon and Intel.

> Not to be confused with [Insomnia by Kong](https://insomnia.rest), the API client: a different app.
> If you have it, the installer never touches it and puts this one in your own Applications folder.

## Install

**One command** (recommended). Open Terminal and paste:

```sh
curl -fsSL https://raw.githubusercontent.com/Andreavisi1/insomnia/main/install.sh | sh
```

It downloads the latest version, puts it in Applications and opens it. Run it again to update.

**Disk image.** Download `Insomnia.dmg` from the [latest release](https://github.com/Andreavisi1/insomnia/releases/latest),
open it and drag **Insomnia** to **Applications**. The first time, macOS blocks it because the app
isn't signed with a paid Apple certificate: go to **System Settings → Privacy & Security**, scroll down
and click **Open Anyway**.

**From source** (needs `xcode-select --install`):

```sh
git clone https://github.com/Andreavisi1/insomnia.git && cd insomnia && ./build.sh --installa
```

## With the lid closed

With the lid open, a system assertion is enough (the same thing `caffeinate` does), no password needed.
With the lid closed macOS sleeps anyway, unless a system setting is changed with
`pmset -a disablesleep 1`, which needs administrator rights.

The first time you turn on **Awake while charging** or **Even with the lid closed**, the app asks for
your Mac password **once**. It installs a rule in `/etc/sudoers.d/insomnia` that lets it run only these
two commands, nothing else: `pmset -a disablesleep 1` and `pmset -a disablesleep 0`. `visudo` checks
the rule before installing it. Remove it any time from **More → Remove the lid permission**.

Sleep with the lid closed goes back to normal:

- when the time you chose runs out, or when you unplug the charger (if it was closed, it sleeps right away);
- when you choose **Go back to sleep** or **Quit**, log out or shut down;
- **if the app dies**: a small "guardian" process puts sleep back by itself within 10 minutes.
  If the app crashes, macOS reopens it (when "Open at login" is on) and it picks up where it was.

If someone had already turned sleep off by hand (`sudo pmset -a disablesleep 1`), Insomnia notices,
leaves it alone and offers **Restore normal sleep** in the menu.

## From Terminal and Shortcuts

```sh
open -g "insomniamac://awake"                    # stay awake, no time limit
open -g "insomniamac://awake?hours=2"            # for 2 hours (also minutes=45)
open -g "insomniamac://awake?until=7:30&lid=1"   # until 7:30, with the lid closed too
open -g "insomniamac://sleep"                    # back to normal
```

## Careful

- A closed Mac in a bag that doesn't sleep gets hot. When travelling, pick a time limit.
- While it keeps the Mac awake with the lid closed, even Apple menu → Sleep doesn't put it to sleep.

## Uninstall

From the menu: **More → Uninstall Insomnia…**. Or by hand:

```sh
pkill -x InsomniaMac
rm -rf /Applications/Insomnia.app ~/Applications/Insomnia.app   # only if it's this one, not Kong's!
rm -rf ~/Library/LaunchAgents/io.github.andreavisi1.insomnia.plist \
  "$HOME/Library/Application Support/io.github.andreavisi1.insomnia"
defaults delete io.github.andreavisi1.insomnia
sudo rm -f /etc/sudoers.d/insomnia
```

## For developers

```
Sources/Motore.swift    the logic (session, deadline, battery, charger, lid, guardian), no UI
Sources/Energia.swift   IOKit, pmset, battery, lid state, the guardian, the permission, settings
Sources/App.swift       menu bar, menu (Italian and English), login item, insomniamac:// commands
tests/                  tests: a fake system and a fake pmset
tools/icona.swift       draws the icon (Resources/Insomnia.icns)
```

```sh
./prove.sh                 # tests: they never touch your Mac's real sleep settings
./build.sh --pacchetti     # build/Insomnia.dmg and build/Insomnia.zip
```

New release: update `VERSION`, then `git tag v$(cat VERSION) && git push --tags`. GitHub Actions
builds, tests and publishes the dmg and zip in Releases.

---

## Italiano

**Il Mac resta sveglio finché non lo dici tu.** Anche a coperchio chiuso.

Insomnia è una piccola app per la barra dei menu di macOS, fatta per i lavori lunghi che devono
arrivare in fondo: una build, uno scarico, un agente, una raccolta dati di notte.

- 👀 **Occhi aperti**: il Mac è sveglio. 🌙 **Luna**: il Mac dorme come sempre.
- **Resta sveglio**: finché non lo spegni.
- **Resta sveglio per…** 15 o 30 minuti, 1, 2, 4 o 8 ore, oppure **fino alle 9 di mattina**. Accanto
  all'icona compare il tempo che manca.
- **Sveglio in carica**: col caricatore attaccato resta sveglio, anche chiuso. Stacchi la spina e torna
  a dormire normalmente. Fatto per i lavori che girano ogni notte.
- **Anche a coperchio chiuso**: i modi a mano lo tengono sveglio anche col coperchio abbassato.
- **Tieni acceso lo schermo**, **limite di batteria** (si ferma al 20%, o al 10, 30, 50%, o mai),
  **apri al login**.
- **Esci** o **Torna a dormire**: il Mac torna esattamente com'era.

Il menu è in italiano se il Mac è in italiano, se no in inglese. macOS 13 o successivi, Apple Silicon e Intel.

> Da non confondere con [l'Insomnia di Kong](https://insomnia.rest), il client per le API: è un'altra app.
> Se ce l'hai, l'installer non la tocca e mette questa nella tua cartella Applicazioni personale.

### Installazione

**Con un comando** (consigliato). Apri il Terminale e incolla:

```sh
curl -fsSL https://raw.githubusercontent.com/Andreavisi1/insomnia/main/install.sh | sh
```

Scarica l'ultima versione, la mette in Applicazioni e la apre. Lo stesso comando la aggiorna.

**Con l'immagine disco.** Scarica `Insomnia.dmg` dall'[ultimo rilascio](https://github.com/Andreavisi1/insomnia/releases/latest),
aprila e trascina **Insomnia** in **Applicazioni**. La prima volta macOS la blocca, perché l'app non è
firmata con un certificato Apple a pagamento: vai in **Impostazioni di Sistema → Privacy e sicurezza**,
scorri in fondo e premi **Apri comunque**.

**Dal codice** (serve `xcode-select --install`):

```sh
git clone https://github.com/Andreavisi1/insomnia.git && cd insomnia && ./build.sh --installa
```

### A coperchio chiuso

A coperchio aperto basta un'asserzione di sistema (quello che fa anche `caffeinate`), senza password.
A coperchio chiuso macOS mette comunque il Mac a dormire, a meno di cambiare un'impostazione di
sistema con `pmset -a disablesleep 1`, che richiede i permessi di amministratore.

La prima volta che accendi **Sveglio in carica** o **Anche a coperchio chiuso**, l'app chiede la
password del Mac **una volta sola**. Installa in `/etc/sudoers.d/insomnia` una regola che le permette di
lanciare soltanto due comandi, nient'altro: `pmset -a disablesleep 1` e `pmset -a disablesleep 0`.
`visudo` controlla la regola prima di installarla. Si toglie quando vuoi da **Altro → Togli il permesso
del coperchio**.

Il sonno a coperchio chiuso torna normale:

- quando il tempo scelto finisce, o quando stacchi il caricatore (se era chiuso, si addormenta subito);
- quando scegli **Torna a dormire** o **Esci**, quando fai logout o spegni il Mac;
- **se l'app muore**: un piccolo processo «guardiano» rimette il sonno da solo entro 10 minuti. Se l'app
  va in crash, macOS la riapre (con «Apri al login» acceso) e lei riprende da dove era.

Se qualcuno aveva già spento il sonno a mano (`sudo pmset -a disablesleep 1`), Insomnia se ne accorge,
non lo tocca e nel menu propone **Rimetti il sonno normale**.

### Dal Terminale e da Comandi rapidi

```sh
open -g "insomniamac://sveglio"                          # resta sveglio, senza limite
open -g "insomniamac://sveglio?ore=2"                    # per 2 ore (anche minuti=45)
open -g "insomniamac://sveglio?fino=7:30&coperchio=1"    # fino alle 7:30, anche a coperchio chiuso
open -g "insomniamac://dormi"                            # torna normale
```

### Attenzione

- Un Mac chiuso nello zaino che non dorme si scalda. In viaggio usa un tempo, non «senza limite».
- Mentre lo tiene sveglio a coperchio chiuso, nemmeno «Stop» dal menu Apple lo mette a dormire.

### Disinstallare

Dal menu: **Altro → Disinstalla Insomnia…**. Oppure a mano, con i comandi della sezione
[Uninstall](#uninstall) qui sopra.

## License

MIT
