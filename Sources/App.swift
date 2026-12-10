// App.swift: l'icona nella barra dei menu, il menu, l'apertura al login, i comandi nientenanna://

import AppKit

@main
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static func main() {
        let app = NSApplication.shared
        let delegato = App()
        app.delegate = delegato
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegato) { app.run() }
    }

    private var sistema: SistemaMac!
    private var motore: Motore!
    private var voce: NSStatusItem?
    private var orologio: Timer?
    private var segnali: [DispatchSourceSignal] = []
    private var giri = 0

    // MARK: Avvio e uscita

    func applicationWillFinishLaunching(_ notification: Notification) {
        #if !PROVA_MENU
        let altre = NSRunningApplication.runningApplications(withBundleIdentifier: Costanti.identificativo)
        if altre.contains(where: { $0.processIdentifier != getpid() }) { exit(0) }
        #endif
        sistema = SistemaMac()
        motore = Motore(sistema: sistema, archivio: ArchivioDefaults())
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
        aggiornaIcona()
        #if PROVA_MENU
        provaMenu()
        #endif

        let orologio = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.tic() }
        orologio.tolerance = 1
        RunLoop.main.add(orologio, forMode: .common)
        self.orologio = orologio

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.tic() }
        ascoltaSegnali()
        AvvioAlLogin.primoAvvio()
    }

    /// Esci dal menu, logout, spegnimento, `pkill`: il Mac torna a dormire come prima.
    func applicationWillTerminate(_ notification: Notification) {
        motore?.ferma(motivo: nil)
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

    private func tic() {
        giri += 1
        motore.controlla()
        if giri % 12 == 0 { motore.controllaSistema() }  // pmset -g una volta al minuto
        aggiornaIcona()
    }

    // MARK: Comandi da Terminale e da Comandi rapidi
    //   open -g "nientenanna://sveglio?ore=2"      open -g "nientenanna://sveglio?fino=8:00&coperchio=1"
    //   open -g "nientenanna://sveglio"            open -g "nientenanna://nanna"

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where url.scheme == "nientenanna" { esegui(url) }
        aggiornaIcona()
    }

    private func esegui(_ url: URL) {
        let elementi = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let q = Dictionary(elementi.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { $1 })
        switch url.host?.lowercased() {
        case "sveglio", "sveglia", "on":
            if let c = q["coperchio"] {
                let si = ["1", "si", "sì", "true"].contains(c.lowercased())
                if !si || sistema.permessoCoperchio { motore.impostaCoperchio(si) }
            }
            var scadenza: Date?
            if let m = Double(q["minuti"] ?? "") { scadenza = Date().addingTimeInterval(m * 60) }
            else if let h = Double(q["ore"] ?? "") { scadenza = Date().addingTimeInterval(h * 3600) }
            else if let f = q["fino"] { scadenza = Testi.prossima(f, dopo: Date()) }
            motore.avvia(scadenza: scadenza)
        case "nanna", "off":
            motore.ferma(motivo: nil)
        default:
            break
        }
    }

    // MARK: Icona

    private func aggiornaIcona() {
        guard let bottone = voce?.button else { return }
        let simbolo: String
        var titolo = ""
        if let s = motore.sessione {
            simbolo = "eyes"
            if let scadenza = s.scadenza { titolo = " " + Testi.breve(scadenza.timeIntervalSinceNow) }
        } else if motore.sonnoDisattivatoDaAltri {
            simbolo = "eye"
        } else {
            simbolo = "moon.zzz"
        }
        let immagine = NSImage(systemSymbolName: simbolo, accessibilityDescription: "Niente Nanna")
        immagine?.isTemplate = true
        bottone.image = immagine
        bottone.title = titolo
        bottone.toolTip = intestazione()
    }

    private func intestazione() -> String {
        guard let s = motore.sessione else {
            return motore.sonnoDisattivatoDaAltri ? "Il Mac non dorme mai: sonno spento nel sistema"
                                                  : "Il Mac dorme quando vuole"
        }
        guard let scadenza = s.scadenza else { return "Niente nanna, senza limite" }
        return "Niente nanna fino \(Testi.quando(scadenza, adesso: Date())) (ancora \(Testi.durata(scadenza.timeIntervalSinceNow)))"
    }

    // MARK: Menu (si ricostruisce ogni volta che si apre)

    func menuNeedsUpdate(_ menu: NSMenu) {
        motore.controlla()
        motore.controllaSistema()
        aggiornaIcona()
        menu.removeAllItems()
        let attivo = motore.attivo
        let p = motore.preferenze

        menu.addItem(nota(intestazione(), grassetto: true))
        if motore.sessione?.coperchioNostro == true { menu.addItem(nota("Anche a coperchio chiuso")) }
        if motore.sonnoDisattivatoDaAltri {
            menu.addItem(nota("pmset ha il sonno spento (SleepDisabled 1):"))
            menu.addItem(nota("non l'ha messo Niente Nanna"))
            menu.addItem(azione("Rimetti il sonno normale", #selector(riattivaSonno)))
        }
        if let avviso = motore.avviso { menu.addItem(nota(avviso)) }
        menu.addItem(.separator())

        let senzaLimite = azione("Niente nanna", #selector(niente))
        senzaLimite.state = attivo && motore.sessione?.scadenza == nil ? .on : .off
        menu.addItem(senzaLimite)

        let per = NSMenuItem(title: "Niente nanna per…", action: nil, keyEquivalent: "")
        let sotto = NSMenu()
        for (titolo, minuti) in [("15 minuti", 15), ("30 minuti", 30), ("1 ora", 60), ("2 ore", 120),
                                 ("4 ore", 240), ("8 ore", 480)] {
            let v = azione(titolo, #selector(perMinuti(_:)))
            v.tag = minuti
            sotto.addItem(v)
        }
        sotto.addItem(.separator())
        sotto.addItem(azione("Fino alle 8 di mattina", #selector(finoAlleOtto)))
        per.submenu = sotto
        menu.addItem(per)

        let nanna = azione("A nanna (torna normale)", #selector(aNanna))
        nanna.isEnabled = attivo
        menu.addItem(nanna)
        menu.addItem(.separator())

        let coperchio = azione(sistema.permessoCoperchio ? "Anche a coperchio chiuso" : "Anche a coperchio chiuso…",
                               #selector(cambiaCoperchio))
        coperchio.state = p.coperchio ? .on : .off
        menu.addItem(coperchio)
        let schermo = azione("Tieni acceso lo schermo", #selector(cambiaSchermo))
        schermo.state = p.schermo ? .on : .off
        menu.addItem(schermo)

        if let b = sistema.batteria() {
            let titolo = p.sogliaBatteria > 0 ? "A batteria si ferma al \(p.sogliaBatteria)%" : "A batteria non si ferma mai"
            let soglia = NSMenuItem(title: titolo, action: nil, keyEquivalent: "")
            let scelte = NSMenu()
            for valore in [10, 20, 30, 50, 0] {
                let v = azione(valore > 0 ? "Al \(valore)%" : "Mai", #selector(cambiaSoglia(_:)))
                v.tag = valore
                v.state = p.sogliaBatteria == valore ? .on : .off
                scelte.addItem(v)
            }
            soglia.submenu = scelte
            menu.addItem(soglia)
            menu.addItem(nota("Batteria \(b.percento)%, " + (b.aBatteria ? "a batteria" : "in carica")))
        }
        menu.addItem(.separator())

        let login = azione("Apri al login", #selector(cambiaLogin))
        login.state = AvvioAlLogin.attivo ? .on : .off
        if AvvioAlLogin.posizioneProvvisoria {
            login.isEnabled = false
            login.title = "Apri al login (prima spostala in Applicazioni)"
        }
        menu.addItem(login)

        let altro = NSMenuItem(title: "Altro", action: nil, keyEquivalent: "")
        let voci = NSMenu()
        if sistema.permessoCoperchio { voci.addItem(azione("Togli il permesso del coperchio…", #selector(togliPermesso))) }
        voci.addItem(azione("Pagina del progetto", #selector(apriProgetto)))
        voci.addItem(azione("Disinstalla Niente Nanna…", #selector(disinstalla)))
        voci.addItem(.separator())
        let versione = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        voci.addItem(nota("Versione \(versione)"))
        altro.submenu = voci
        menu.addItem(altro)

        menu.addItem(.separator())
        let esci = NSMenuItem(title: "Esci (e torna normale)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        esci.target = NSApp
        menu.addItem(esci)
    }

    #if PROVA_MENU
    /// ./prove.sh: costruisce il menu nei vari stati, lo stampa ed esce. Non tocca pmset.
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
        print("Menu a riposo:"); menuNeedsUpdate(menu); stampa(menu)
        motore.avvia(scadenza: Date().addingTimeInterval(75 * 60))
        print("Menu con 1 h 15 min:"); menuNeedsUpdate(menu); stampa(menu)
        print("Accanto all'icona: «\(voce?.button?.title ?? "")», simbolo \(voce?.button?.image?.accessibilityDescription ?? "")")
        motore.ferma(motivo: nil)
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

    @objc private func niente() {
        if motore.attivo && motore.sessione?.scadenza == nil { motore.ferma(motivo: nil) }
        else { motore.avvia(scadenza: nil) }
        aggiornaIcona()
    }

    @objc private func perMinuti(_ voce: NSMenuItem) {
        motore.avvia(scadenza: Date().addingTimeInterval(TimeInterval(voce.tag * 60)))
        aggiornaIcona()
    }

    @objc private func finoAlleOtto() {
        motore.avvia(scadenza: Testi.prossima("8:00", dopo: Date()))
        aggiornaIcona()
    }

    @objc private func aNanna() {
        motore.ferma(motivo: nil)
        aggiornaIcona()
    }

    @objc private func cambiaCoperchio() {
        let accendere = !motore.preferenze.coperchio
        if accendere && !sistema.permessoCoperchio {
            let a = NSAlert()
            a.messageText = "Niente nanna anche a coperchio chiuso"
            a.informativeText = """
                Serve un permesso che si dà una volta sola, con la password del Mac. \
                Niente Nanna potrà lanciare soltanto «pmset -a disablesleep 1» e «pmset -a disablesleep 0», \
                nient'altro. Sta in \(Costanti.filePermesso) e si toglie dal menu Altro.

                Un Mac chiuso nello zaino si scalda: per i viaggi usa un tempo, non «senza limite».
                """
            a.addButton(withTitle: "Continua")
            a.addButton(withTitle: "Annulla")
            NSApp.activate(ignoringOtherApps: true)
            guard a.runModal() == .alertFirstButtonReturn else { return }
            let esito = Permesso.installa()
            guard esito.ok else {
                if esito.errore != "Annullato" { avvisa("Il permesso non è stato installato", esito.errore) }
                return
            }
        }
        motore.impostaCoperchio(accendere)
        aggiornaIcona()
    }

    @objc private func cambiaSchermo() {
        motore.impostaSchermo(!motore.preferenze.schermo)
    }

    @objc private func cambiaSoglia(_ voce: NSMenuItem) {
        motore.impostaSoglia(voce.tag)
        aggiornaIcona()
    }

    @objc private func cambiaLogin() {
        AvvioAlLogin.imposta(!AvvioAlLogin.attivo)
    }

    @objc private func riattivaSonno() {
        if !sistema.permessoCoperchio {
            avvisa("Serve il permesso del coperchio",
                   "Attiva una volta «Anche a coperchio chiuso» (chiede la password), poi riprova. Oppure da Terminale: sudo pmset -a disablesleep 0")
            return
        }
        _ = motore.riattivaSonnoDiSistema()
        aggiornaIcona()
    }

    @objc private func togliPermesso() {
        motore.impostaCoperchio(false)
        let esito = Permesso.togli()
        if !esito.ok && esito.errore != "Annullato" { avvisa("Il permesso è rimasto", esito.errore) }
    }

    @objc private func apriProgetto() {
        if let url = URL(string: "https://github.com/Andreavisi1/niente-nanna") { NSWorkspace.shared.open(url) }
    }

    @objc private func disinstalla() {
        let a = NSAlert()
        a.messageText = "Disinstallare Niente Nanna?"
        a.informativeText = "Toglie l'app, l'apertura al login e le preferenze. Se c'è il permesso del coperchio, chiede la password per toglierlo. Il Mac torna a dormire come prima."
        a.addButton(withTitle: "Disinstalla")
        a.addButton(withTitle: "Annulla")
        NSApp.activate(ignoringOtherApps: true)
        guard a.runModal() == .alertFirstButtonReturn else { return }
        motore.ferma(motivo: nil)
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
    }

    /// Al primo avvio da Applicazioni si accende da sola; poi si riscrive a ogni avvio,
    /// così segue l'app se è stata spostata.
    static func primoAvvio() {
        guard !posizioneProvvisoria else { return }
        let d = UserDefaults.standard
        if !d.bool(forKey: "giaAvviata") {
            d.set(true, forKey: "giaAvviata")
            imposta(true)
        } else if attivo {
            imposta(true)
        }
    }
}
