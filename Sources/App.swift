// App.swift: l'icona nella barra dei menu, il menu, l'apertura al login, i comandi insomniamac://

import AppKit
import IOKit.ps

@main
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static func main() {
        let app = NSApplication.shared
        let delegato = App()
        app.delegate = delegato
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegato) { app.run() }
    }

    private var sistema: Sistema!
    private var motore: Motore!
    private var voce: NSStatusItem?
    private var orologio: Timer?
    private var segnali: [DispatchSourceSignal] = []
    private var giri = 0
    /// Finché il Mac deve restare sveglio, macOS non mette l'app in pausa (App Nap):
    /// i controlli e il guardiano restano puntuali.
    private var attività: NSObjectProtocol?

    // MARK: Avvio e uscita

    func applicationWillFinishLaunching(_ notification: Notification) {
        #if PROVA_MENU
        sistema = SistemaMenu()
        motore = Motore(sistema: sistema, archivio: ArchivioMenu())
        #else
        let altre = NSRunningApplication.runningApplications(withBundleIdentifier: Costanti.identificativo)
        if altre.contains(where: { $0.processIdentifier != getpid() }) { exit(0) }
        sistema = SistemaMac()
        motore = Motore(sistema: sistema, archivio: ArchivioDefaults())
        #endif
        motore.riprendi()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let voce = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        voce.menu = menu
        voce.button?.imagePosition = .imageLeft
        voce.button?.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        self.voce = voce
        aggiorna()
        #if PROVA_MENU
        provaMenu()
        #endif

        let orologio = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.tic() }
        orologio.tolerance = 1
        RunLoop.main.add(orologio, forMode: .common)
        self.orologio = orologio

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.tic() }
        ascoltaCorrente()
        ascoltaSegnali()
        AvvioAlLogin.primoAvvio()
    }

    /// Esci dal menu, logout, spegnimento, `pkill`: il Mac torna a dormire come prima.
    func applicationWillTerminate(_ notification: Notification) {
        motore?.esci()
    }

    private func ascoltaSegnali() {
        for numero in [SIGTERM, SIGINT, SIGHUP] {
            signal(numero, SIG_IGN)
            let s = DispatchSource.makeSignalSource(signal: numero, queue: .main)
            s.setEventHandler { NSApp.terminate(nil) }
            s.resume()
            segnali.append(s)
        }
    }

    /// Caricatore attaccato o staccato: si decide subito, senza aspettare il prossimo giro.
    private func ascoltaCorrente() {
        let contesto = Unmanaged.passUnretained(self).toOpaque()
        guard let sorgente = IOPSNotificationCreateRunLoopSource({ contesto in
            guard let contesto else { return }
            Unmanaged<App>.fromOpaque(contesto).takeUnretainedValue().tic()
        }, contesto)?.takeRetainedValue() else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), sorgente, .commonModes)
    }

    private func tic() {
        giri += 1
        if giri % 12 == 0 { motore.controllaSistema() }  // pmset -g una volta al minuto
        motore.controlla()
        aggiorna()
    }

    // MARK: Comandi da Terminale e da Comandi rapidi
    //   open -g "insomniamac://sveglio?ore=2"      open -g "insomniamac://awake?until=9:00&lid=1"
    //   open -g "insomniamac://sveglio"            open -g "insomniamac://dormi"

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where url.scheme == "insomniamac" { esegui(url) }
        aggiorna()
    }

    private func esegui(_ url: URL) {
        let elementi = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let q = Dictionary(elementi.map { ($0.name.lowercased(), $0.value ?? "") }, uniquingKeysWith: { $1 })
        func valore(_ chiavi: String...) -> String? { chiavi.lazy.compactMap { q[$0] }.first }
        switch url.host?.lowercased() {
        case "sveglio", "sveglia", "awake", "on":
            if let c = valore("coperchio", "lid") {
                let si = ["1", "si", "sì", "yes", "true"].contains(c.lowercased())
                if !si || sistema.permessoCoperchio { motore.impostaCoperchio(si) }
            }
            var scadenza: Date?
            if let m = Double(valore("minuti", "minutes") ?? "") { scadenza = Date().addingTimeInterval(m * 60) }
            else if let h = Double(valore("ore", "hours") ?? "") { scadenza = Date().addingTimeInterval(h * 3600) }
            else if let f = valore("fino", "until") { scadenza = Testi.prossima(f, dopo: Date()) }
            motore.avvia(scadenza: scadenza)
        case "dormi", "sleep", "off":
            motore.ferma(motivo: nil)
        default:
            break
        }
    }

    // MARK: Icona

    private func aggiorna() {
        if motore.sveglio, attività == nil {
            attività = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep, reason: "Insomnia tiene sveglio il Mac")
        } else if !motore.sveglio, let a = attività {
            ProcessInfo.processInfo.endActivity(a)
            attività = nil
        }

        guard let bottone = voce?.button else { return }
        let simbolo: String
        var titolo = ""
        if motore.sveglio {
            simbolo = "eyes"
            if let scadenza = motore.sessione?.scadenza, !motore.sveglioPerCarica {
                titolo = " " + Testi.breve(scadenza.timeIntervalSinceNow)
            }
        } else if motore.sonnoDisattivatoDaAltri {
            simbolo = "eye"
        } else {
            simbolo = "moon.zzz"
        }
        let immagine = NSImage(systemSymbolName: simbolo, accessibilityDescription: "Insomnia")
        immagine?.isTemplate = true
        bottone.image = immagine
        bottone.title = titolo
        bottone.toolTip = intestazione()
    }

    private func intestazione() -> String {
        if let s = motore.sessione {
            guard let scadenza = s.scadenza else { return t("Sveglio, senza limite", "Awake, no time limit") }
            let fino = Testi.fino(scadenza, adesso: Date())
            let resto = Testi.durata(scadenza.timeIntervalSinceNow)
            return t("Sveglio \(fino) (ancora \(resto))", "Awake \(fino) (\(resto) left)")
        }
        if motore.sveglioPerCarica {
            return motore.haCoperchio ? t("Sveglio: è attaccato alla corrente", "Awake: plugged in")
                                      : t("Sempre sveglio", "Always awake")
        }
        return motore.sonnoDisattivatoDaAltri ? t("Il Mac non dorme mai: sonno spento nel sistema",
                                                  "Your Mac never sleeps: sleep is off in the system")
                                              : t("Il Mac dorme quando vuole", "Your Mac sleeps as usual")
    }

    // MARK: Menu (si ricostruisce ogni volta che si apre)

    func menuNeedsUpdate(_ menu: NSMenu) {
        motore.controllaSistema()
        motore.controlla()
        aggiorna()
        menu.removeAllItems()
        let attivo = motore.attivo
        let p = motore.preferenze
        let batteria = sistema.batteria()

        menu.addItem(nota(intestazione(), grassetto: true))
        if motore.coperchioNostro { menu.addItem(nota(t("Anche a coperchio chiuso", "Even with the lid closed"))) }
        if motore.sonnoDisattivatoDaAltri {
            menu.addItem(nota(t("pmset ha il sonno spento (SleepDisabled 1):", "pmset has sleep off (SleepDisabled 1):")))
            menu.addItem(nota(t("non l'ha messo Insomnia", "not set by Insomnia")))
            menu.addItem(azione(t("Rimetti il sonno normale", "Restore normal sleep"), #selector(riattivaSonno)))
        }
        if let avviso = motore.avviso { menu.addItem(nota(avviso)) }
        menu.addItem(.separator())

        let senzaLimite = azione(t("Resta sveglio", "Stay awake"), #selector(restaSveglio))
        senzaLimite.state = attivo && motore.sessione?.scadenza == nil ? .on : .off
        menu.addItem(senzaLimite)

        let per = NSMenuItem(title: t("Resta sveglio per…", "Stay awake for…"), action: nil, keyEquivalent: "")
        let sotto = NSMenu()
        for (it, en, minuti) in [("15 minuti", "15 minutes", 15), ("30 minuti", "30 minutes", 30),
                                 ("1 ora", "1 hour", 60), ("2 ore", "2 hours", 120),
                                 ("4 ore", "4 hours", 240), ("8 ore", "8 hours", 480)] {
            let v = azione(t(it, en), #selector(perMinuti(_:)))
            v.tag = minuti
            sotto.addItem(v)
        }
        sotto.addItem(.separator())
        sotto.addItem(azione(t("Fino alle 9 di mattina", "Until 9 AM"), #selector(finoAlleNove)))
        per.submenu = sotto
        menu.addItem(per)

        let dormi = azione(t("Torna a dormire", "Go back to sleep"), #selector(tornaADormire))
        dormi.isEnabled = attivo
        menu.addItem(dormi)
        menu.addItem(.separator())

        let serveIlPermesso = batteria != nil && !sistema.permessoCoperchio
        let carica = azione(batteria == nil ? t("Sempre sveglio", "Always awake")
                                            : t("Sveglio in carica", "Awake while charging") + (serveIlPermesso ? "…" : ""),
                            #selector(cambiaInCarica))
        carica.state = p.inCarica ? .on : .off
        menu.addItem(carica)

        if batteria != nil {
            let coperchio = azione(t("Anche a coperchio chiuso", "Even with the lid closed") + (serveIlPermesso ? "…" : ""),
                                   #selector(cambiaCoperchio))
            coperchio.state = p.coperchio ? .on : .off
            menu.addItem(coperchio)
        }
        let schermo = azione(t("Tieni acceso lo schermo", "Keep the display on"), #selector(cambiaSchermo))
        schermo.state = p.schermo ? .on : .off
        menu.addItem(schermo)

        if let b = batteria {
            let titolo = p.sogliaBatteria > 0 ? t("A batteria si ferma al \(p.sogliaBatteria)%", "On battery, stops at \(p.sogliaBatteria)%")
                                              : t("A batteria non si ferma mai", "On battery, never stops")
            let soglia = NSMenuItem(title: titolo, action: nil, keyEquivalent: "")
            let scelte = NSMenu()
            for valore in [10, 20, 30, 50, 0] {
                let v = azione(valore > 0 ? t("Al \(valore)%", "At \(valore)%") : t("Mai", "Never"), #selector(cambiaSoglia(_:)))
                v.tag = valore
                v.state = p.sogliaBatteria == valore ? .on : .off
                scelte.addItem(v)
            }
            soglia.submenu = scelte
            menu.addItem(soglia)
            menu.addItem(nota(t("Batteria \(b.percento)%, ", "Battery \(b.percento)%, ")
                              + (b.aBatteria ? t("a batteria", "on battery") : t("attaccato alla corrente", "plugged in"))))
        }
        menu.addItem(.separator())

        let login = azione(t("Apri al login", "Open at login"), #selector(cambiaLogin))
        login.state = AvvioAlLogin.attivo ? .on : .off
        if AvvioAlLogin.posizioneProvvisoria {
            login.isEnabled = false
            login.title = t("Apri al login (prima spostala in Applicazioni)", "Open at login (move it to Applications first)")
        }
        menu.addItem(login)

        let altro = NSMenuItem(title: t("Altro", "More"), action: nil, keyEquivalent: "")
        let voci = NSMenu()
        if sistema.permessoCoperchio {
            voci.addItem(azione(t("Togli il permesso del coperchio…", "Remove the lid permission…"), #selector(togliPermesso)))
        }
        voci.addItem(azione(t("Pagina del progetto", "Project page"), #selector(apriProgetto)))
        voci.addItem(azione(t("Disinstalla Insomnia…", "Uninstall Insomnia…"), #selector(disinstalla)))
        voci.addItem(.separator())
        let versione = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        voci.addItem(nota(t("Versione \(versione)", "Version \(versione)")))
        altro.submenu = voci
        menu.addItem(altro)

        menu.addItem(.separator())
        let esci = NSMenuItem(title: t("Esci (e torna normale)", "Quit (back to normal sleep)"),
                              action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        esci.target = NSApp
        menu.addItem(esci)
    }

    #if PROVA_MENU
    /// ./prove.sh: costruisce il menu nei vari stati, in tutte e due le lingue, lo stampa ed esce.
    /// Gira su un sistema finto (SistemaMenu): pmset e il sonno veri non si toccano.
    private func provaMenu() {
        func stampa(_ menu: NSMenu, _ rientro: String = "  ") {
            for v in menu.items {
                if v.isSeparatorItem { print(rientro + "──"); continue }
                print(rientro + (v.state == .on ? "✓ " : "") + v.title + (v.isEnabled ? "" : "  (grigio)"))
                if let s = v.submenu { stampa(s, rientro + "    ") }
            }
        }
        let menu = NSMenu()
        menu.autoenablesItems = false
        for lingua in [Lingua.it, .en] {
            Lingua.attuale = lingua
            print("── \(lingua) ──")
            print("A riposo:"); menuNeedsUpdate(menu); stampa(menu)
            motore.avvia(scadenza: Date().addingTimeInterval(75 * 60))
            print("Con 1 h 15 min:"); menuNeedsUpdate(menu); stampa(menu)
            print("Accanto all'icona: «\(voce?.button?.title ?? "")», simbolo \(voce?.button?.image?.accessibilityDescription ?? "")")
            motore.ferma(motivo: nil)
            motore.impostaInCarica(true)
            print("Sveglio in carica, attaccato:"); menuNeedsUpdate(menu); stampa(menu)
            motore.impostaInCarica(false)
        }
        motore.esci()
        exit(0)
    }
    #endif

    private func azione(_ titolo: String, _ selettore: Selector) -> NSMenuItem {
        let v = NSMenuItem(title: titolo, action: selettore, keyEquivalent: "")
        v.target = self
        return v
    }

    private func nota(_ testo: String, grassetto: Bool = false) -> NSMenuItem {
        let v = NSMenuItem(title: testo, action: nil, keyEquivalent: "")
        v.isEnabled = false
        v.attributedTitle = NSAttributedString(string: testo, attributes: [
            .font: grassetto ? NSFont.boldSystemFont(ofSize: NSFont.systemFontSize) : NSFont.menuFont(ofSize: 0),
            .foregroundColor: grassetto ? NSColor.labelColor : NSColor.secondaryLabelColor,
        ])
        return v
    }

    // MARK: Azioni

    @objc private func restaSveglio() {
        if motore.attivo && motore.sessione?.scadenza == nil { motore.ferma(motivo: nil) }
        else { motore.avvia(scadenza: nil) }
        aggiorna()
    }

    @objc private func perMinuti(_ voce: NSMenuItem) {
        motore.avvia(scadenza: Date().addingTimeInterval(TimeInterval(voce.tag * 60)))
        aggiorna()
    }

    @objc private func finoAlleNove() {
        motore.avvia(scadenza: Testi.prossima("9:00", dopo: Date()))
        aggiorna()
    }

    @objc private func tornaADormire() {
        motore.ferma(motivo: nil)
        aggiorna()
    }

    @objc private func cambiaInCarica() {
        let accendere = !motore.preferenze.inCarica
        if accendere, sistema.batteria() != nil, !sistema.permessoCoperchio {
            guard chiediPermesso(
                titolo: t("Sveglio in carica", "Awake while charging"),
                perché: t("Col caricatore attaccato il Mac resta sveglio anche chiuso; quando stacchi la spina torna a dormire normalmente.",
                          "While plugged in, your Mac stays awake even with the lid closed; unplug it and it sleeps normally again."))
            else { return }
        }
        motore.impostaInCarica(accendere)
        aggiorna()
    }

    @objc private func cambiaCoperchio() {
        let accendere = !motore.preferenze.coperchio
        if accendere, !sistema.permessoCoperchio {
            guard chiediPermesso(
                titolo: t("Sveglio anche a coperchio chiuso", "Stay awake with the lid closed"),
                perché: t("Un Mac chiuso nello zaino si scalda: per i viaggi usa un tempo, non «senza limite».",
                          "A closed Mac in a bag gets hot: when travelling, pick a time limit."))
            else { return }
        }
        motore.impostaCoperchio(accendere)
        aggiorna()
    }

    /// Il permesso per pmset si dà una volta sola, con la password del Mac. true = c'è.
    private func chiediPermesso(titolo: String, perché: String) -> Bool {
        let a = NSAlert()
        a.messageText = titolo
        a.informativeText = perché + "\n\n" + t(
            "Serve un permesso che si dà una volta sola, con la password del Mac. Insomnia potrà lanciare soltanto «pmset -a disablesleep 1» e «pmset -a disablesleep 0», nient'altro. Sta in \(Costanti.filePermesso) e si toglie dal menu Altro.",
            "It needs a permission you give once, with your Mac password. Insomnia will only be able to run “pmset -a disablesleep 1” and “pmset -a disablesleep 0”, nothing else. It lives in \(Costanti.filePermesso) and can be removed from the More menu.")
        a.addButton(withTitle: t("Continua", "Continue"))
        a.addButton(withTitle: t("Annulla", "Cancel"))
        NSApp.activate(ignoringOtherApps: true)
        guard a.runModal() == .alertFirstButtonReturn else { return false }
        let esito = Permesso.installa()
        if !esito.ok, esito.errore != "Annullato" {
            avvisa(t("Il permesso non è stato installato", "The permission was not installed"), esito.errore)
        }
        return esito.ok
    }

    @objc private func cambiaSchermo() {
        motore.impostaSchermo(!motore.preferenze.schermo)
    }

    @objc private func cambiaSoglia(_ voce: NSMenuItem) {
        motore.impostaSoglia(voce.tag)
        aggiorna()
    }

    @objc private func cambiaLogin() {
        AvvioAlLogin.imposta(!AvvioAlLogin.attivo)
    }

    @objc private func riattivaSonno() {
        if !sistema.permessoCoperchio {
            avvisa(t("Serve il permesso del coperchio", "The lid permission is needed"),
                   t("Attiva una volta «Anche a coperchio chiuso» (chiede la password), poi riprova. Oppure da Terminale: sudo pmset -a disablesleep 0",
                     "Turn on “Even with the lid closed” once (it asks for your password), then try again. Or in Terminal: sudo pmset -a disablesleep 0"))
            return
        }
        _ = motore.riattivaSonnoDiSistema()
        aggiorna()
    }

    @objc private func togliPermesso() {
        motore.impostaCoperchio(false)
        motore.impostaInCarica(false)
        let esito = Permesso.togli()
        if !esito.ok && esito.errore != "Annullato" {
            avvisa(t("Il permesso è rimasto", "The permission is still there"), esito.errore)
        }
    }

    @objc private func apriProgetto() {
        if let url = URL(string: Costanti.pagina) { NSWorkspace.shared.open(url) }
    }

    @objc private func disinstalla() {
        let a = NSAlert()
        a.messageText = t("Disinstallare Insomnia?", "Uninstall Insomnia?")
        a.informativeText = t(
            "Toglie l'app, l'apertura al login e le preferenze. Se c'è il permesso del coperchio, chiede la password per toglierlo. Il Mac torna a dormire come prima.",
            "Removes the app, the login item and the settings. If the lid permission is there, it asks for your password to remove it. Your Mac sleeps as before.")
        a.addButton(withTitle: t("Disinstalla", "Uninstall"))
        a.addButton(withTitle: t("Annulla", "Cancel"))
        NSApp.activate(ignoringOtherApps: true)
        guard a.runModal() == .alertFirstButtonReturn else { return }
        motore.esci()
        AvvioAlLogin.imposta(false)
        if sistema.permessoCoperchio { _ = Permesso.togli() }
        UserDefaults.standard.removePersistentDomain(forName: Costanti.identificativo)
        try? FileManager.default.removeItem(at: Costanti.cartella)
        NSWorkspace.shared.recycle([Bundle.main.bundleURL]) { _, _ in
            DispatchQueue.main.async { exit(0) }
        }
    }

    private func avvisa(_ titolo: String, _ testo: String) {
        let a = NSAlert()
        a.messageText = titolo
        a.informativeText = testo
        NSApp.activate(ignoringOtherApps: true)
        a.runModal()
    }
}

#if PROVA_MENU
/// Il sistema finto della prova del menu: portatile all'80%, attaccato, permesso già dato.
final class SistemaMenu: Sistema {
    var adesso: Date { Date() }
    private var sonno = false
    func sonnoDisattivato() -> Bool? { sonno }
    func disattivaSonno(_ si: Bool) -> Bool { sonno = si; return true }
    var permessoCoperchio: Bool { true }
    func batteria() -> Batteria? { Batteria(percento: 80, aBatteria: false) }
    func asserzioni(sistema: Bool, schermo: Bool) {}
    func armaGuardiano(scadenza: Date?) {}
    func chiusoSenzaSchermi() -> Bool { false }
    func dormiOra() {}
}

final class ArchivioMenu: Archivio {
    var sessione: Sessione?
    var preferenze = Preferenze()
    var coperchioNostro = false
}
#endif

/// Apertura al login con un LaunchAgent: se l'app crasha, launchd la riapre e lei rimette
/// a posto pmset (al Quit esce con 0 e non viene riaperta).
enum AvvioAlLogin {
    static var file: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(Costanti.identificativo).plist")
    }

    static var attivo: Bool { FileManager.default.fileExists(atPath: file.path) }

    /// Aperta dall'immagine disco o «in quarantena» (App Translocation): il percorso non dura.
    static var posizioneProvvisoria: Bool {
        let percorso = Bundle.main.bundlePath
        return percorso.hasPrefix("/Volumes/") || percorso.contains("/AppTranslocation/")
    }

    static func imposta(_ si: Bool) {
        #if PROVA_MENU
        return
        #else
        guard si else { try? FileManager.default.removeItem(at: file); return }
        guard !posizioneProvvisoria, let eseguibile = Bundle.main.executablePath else { return }
        let piano: [String: Any] = [
            "Label": Costanti.identificativo,
            "ProgramArguments": [eseguibile],
            "RunAtLoad": true,
            "KeepAlive": ["SuccessfulExit": false],
            "AbandonProcessGroup": true,
            "LimitLoadToSessionType": "Aqua",
            "ProcessType": "Interactive",
        ]
        guard let dati = try? PropertyListSerialization.data(fromPropertyList: piano, format: .xml, options: 0) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? dati.write(to: file, options: .atomic)
        #endif
    }

    /// Al primo avvio da Applicazioni si accende da sola; poi si riscrive a ogni avvio,
    /// così segue l'app se è stata spostata.
    static func primoAvvio() {
        #if !PROVA_MENU
        guard !posizioneProvvisoria else { return }
        let d = UserDefaults.standard
        if !d.bool(forKey: "giaAvviata") {
            d.set(true, forKey: "giaAvviata")
            imposta(true)
        } else if attivo {
            imposta(true)
        }
        #endif
    }
}
