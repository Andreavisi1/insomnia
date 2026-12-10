// Prove di Insomnia: ./prove.sh
// Il motore gira su un sistema finto; il guardiano usa un pmset finto (tests/pmset-finto.sh).
// Niente qui tocca il sonno vero del Mac.

import Foundation

var fallite = 0
var fatte = 0
func verifica(_ condizione: @autoclosure () -> Bool, _ cosa: String, riga: Int = #line) {
    fatte += 1
    if !condizione() { fallite += 1; print("  ✗ riga \(riga): \(cosa)") }
}

final class SistemaFinto: Sistema {
    var adesso = Date(timeIntervalSince1970: 1_800_000_000)
    var sonno = false                       // SleepDisabled
    var pmsetFunziona = true
    var permessoCoperchio = true
    var batteriaFinta: Batteria? = Batteria(percento: 80, aBatteria: false)
    var asserzioneSistema = false
    var asserzioneSchermo = false
    var guardiano: Date?
    var armamenti = 0
    var chiamatePmset: [Bool] = []
    var chiuso = false                      // coperchio chiuso, senza schermi esterni
    var dormite = 0                         // pmset sleepnow

    func sonnoDisattivato() -> Bool? { sonno }
    func disattivaSonno(_ si: Bool) -> Bool {
        chiamatePmset.append(si)
        guard pmsetFunziona else { return false }
        sonno = si
        return true
    }
    func batteria() -> Batteria? { batteriaFinta }
    func asserzioni(sistema: Bool, schermo: Bool) { asserzioneSistema = sistema; asserzioneSchermo = schermo }
    func armaGuardiano(scadenza: Date?) { guardiano = scadenza; armamenti += 1 }
    func chiusoSenzaSchermi() -> Bool { chiuso }
    func dormiOra() { dormite += 1 }
}

final class ArchivioFinto: Archivio {
    var sessione: Sessione?
    var preferenze = Preferenze()
    var coperchioNostro = false
}

func nuovo(_ prepara: (SistemaFinto, ArchivioFinto) -> Void = { _, _ in }) -> (Motore, SistemaFinto, ArchivioFinto) {
    let s = SistemaFinto(), a = ArchivioFinto()
    prepara(s, a)
    return (Motore(sistema: s, archivio: a), s, a)
}

func prova(_ nome: String, _ corpo: () -> Void) {
    let prima = fallite
    Lingua.attuale = .it
    corpo()
    print(fallite == prima ? "✓ \(nome)" : "✗ \(nome)")
}

let respiro = Motore.respiro

if CommandLine.arguments.count > 1 {
    // Modo usato da prove.sh: arma il guardiano e ESCE subito, come un'app chiusa a forza.
    let pmset = CommandLine.arguments[1], cartella = CommandLine.arguments[2]
    let secondi = Double(CommandLine.arguments[3])!
    let sistema = SistemaMac(pmsetScrittura: [pmset], pmsetLettura: pmset,
                             cartella: URL(fileURLWithPath: cartella), filePermesso: pmset)
    sistema.armaGuardiano(scadenza: Date().addingTimeInterval(secondi))
    if CommandLine.arguments.count > 4 { sistema.armaGuardiano(scadenza: nil) }  // «disarma»
    exit(0)
}

// MARK: Acceso a mano

prova("senza limite: solo l'asserzione, pmset non si tocca") {
    let (m, s, a) = nuovo()
    m.avvia(scadenza: nil)
    verifica(s.asserzioneSistema && !s.asserzioneSchermo, "asserzione di sistema accesa, schermo no")
    verifica(s.chiamatePmset.isEmpty && s.guardiano == nil, "nessuna chiamata a pmset, nessun guardiano")
    verifica(a.sessione == Sessione(scadenza: nil), "sessione salvata")
    m.ferma(motivo: nil)
    verifica(!s.asserzioneSistema && a.sessione == nil, "torna a dormire: asserzione spenta, sessione cancellata")
}

prova("coperchio chiuso: pmset a 1 e, alla fine, di nuovo a 0") {
    let (m, s, a) = nuovo { _, a in a.preferenze.coperchio = true }
    let scadenza = s.adesso.addingTimeInterval(300)
    m.avvia(scadenza: scadenza)
    verifica(s.sonno && a.coperchioNostro, "SleepDisabled=1, ed è nostro")
    verifica(s.guardiano == scadenza, "guardiano armato alla scadenza (fra 5 minuti)")
    m.ferma(motivo: nil)
    verifica(!s.sonno && s.chiamatePmset == [true, false], "pmset 1 poi 0")
    verifica(s.guardiano == nil && !a.coperchioNostro, "guardiano disarmato")
    verifica(s.dormite == 0, "fermato a mano: nessun «dormi adesso»")
}

prova("coperchio senza limite: guardiano a 10 minuti, rinnovato finché l'app è viva") {
    let (m, s, _) = nuovo { _, a in a.preferenze.coperchio = true }
    m.avvia(scadenza: nil)
    let primo = s.adesso.addingTimeInterval(respiro)
    verifica(s.sonno && s.guardiano == primo, "pmset a 1, guardiano fra 10 minuti")
    s.adesso += 200
    m.controlla()
    verifica(s.guardiano == primo && s.armamenti == 1, "dopo 3 minuti: non serve rinnovarlo")
    s.adesso += 150
    m.controlla()
    verifica(s.guardiano == s.adesso.addingTimeInterval(respiro) && s.armamenti == 2,
             "a meno di 5 minuti dallo scatto: rinnovato di altri 10")
}

prova("scadenza lontana: prima il respiro, poi la scadenza vera") {
    let (m, s, _) = nuovo { _, a in a.preferenze.coperchio = true }
    let scadenza = s.adesso.addingTimeInterval(3600)
    m.avvia(scadenza: scadenza)
    verifica(s.guardiano == s.adesso.addingTimeInterval(respiro), "fra 10 minuti, non fra un'ora")
    s.adesso = scadenza.addingTimeInterval(-400)
    m.controlla()
    verifica(s.guardiano == scadenza, "negli ultimi 10 minuti: alla scadenza vera")
}

prova("sonno già spento da altri: non lo facciamo nostro e non lo tocchiamo") {
    let (m, s, a) = nuovo { s, a in s.sonno = true; a.preferenze.coperchio = true }
    m.riprendi()
    verifica(m.sonnoDisattivatoDaAltri, "riconosciuto all'avvio")
    m.avvia(scadenza: s.adesso.addingTimeInterval(600))
    verifica(!a.coperchioNostro && s.chiamatePmset.isEmpty, "non è nostro, pmset intatto")
    m.ferma(motivo: nil)
    verifica(s.sonno && s.chiamatePmset.isEmpty, "alla fine resta com'era")
    verifica(m.riattivaSonnoDiSistema() && !s.sonno && !m.sonnoDisattivatoDaAltri, "«Rimetti il sonno normale» lo rimette")
}

prova("scadenza passata: si ferma da solo, e se è chiuso va a dormire") {
    let (m, s, a) = nuovo { _, a in a.preferenze.coperchio = true }
    m.avvia(scadenza: s.adesso.addingTimeInterval(900))
    s.adesso += 899
    verifica(!m.controlla() && a.sessione != nil, "un secondo prima: ancora sveglio")
    s.chiuso = true
    s.adesso += 1
    verifica(m.controlla() && a.sessione == nil && !s.sonno, "alla scadenza: fermo e pmset a 0")
    verifica(s.dormite == 1, "coperchio chiuso senza schermi: «dormi adesso»")
    verifica(m.avviso == nil, "nessun avviso per un tempo finito normalmente")
}

prova("batteria: si ferma alla soglia, ma solo a batteria") {
    let (m, s, a) = nuovo { _, a in a.preferenze.coperchio = true }
    m.avvia(scadenza: nil)
    s.batteriaFinta = Batteria(percento: 15, aBatteria: false)
    verifica(!m.controlla(), "in carica al 15%: continua")
    s.batteriaFinta = Batteria(percento: 21, aBatteria: true)
    verifica(!m.controlla(), "a batteria al 21%: continua")
    s.batteriaFinta = Batteria(percento: 20, aBatteria: true)
    verifica(m.controlla() && a.sessione == nil && !s.sonno, "a batteria al 20%: fermo e pmset a 0")
    verifica(m.avviso?.contains("batteria al 20%") == true, "avviso: \(m.avviso ?? "nessuno")")
}

prova("batteria: sotto la soglia non parte; soglia «mai» parte") {
    let (m, s, a) = nuovo { s, _ in s.batteriaFinta = Batteria(percento: 10, aBatteria: true) }
    m.avvia(scadenza: nil)
    verifica(a.sessione == nil && !s.asserzioneSistema, "non parte")
    verifica(m.avviso?.contains("non parto") == true, "avviso: \(m.avviso ?? "nessuno")")
    m.impostaSoglia(0)
    m.avvia(scadenza: nil)
    verifica(a.sessione != nil && m.avviso == nil, "con soglia «mai» parte")
}

prova("Mac fisso (senza batteria): nessun limite e niente pmset") {
    let (m, s, a) = nuovo { s, a in s.batteriaFinta = nil; a.preferenze.coperchio = true }
    m.avvia(scadenza: nil)
    verifica(!m.controlla() && a.sessione != nil && s.asserzioneSistema, "continua, con l'asserzione")
    verifica(s.chiamatePmset.isEmpty, "senza coperchio pmset non serve")
}

prova("coperchio acceso e spento a sessione in corso") {
    let (m, s, a) = nuovo()
    m.avvia(scadenza: nil)
    m.impostaCoperchio(true)
    verifica(s.sonno && a.coperchioNostro, "acceso: pmset a 1")
    m.impostaCoperchio(false)
    verifica(!s.sonno && !a.coperchioNostro, "spento: pmset a 0")
    verifica(a.sessione != nil && s.asserzioneSistema, "ma resta sveglio a coperchio aperto")
}

prova("schermo acceso e spento") {
    let (m, s, _) = nuovo()
    m.avvia(scadenza: nil)
    m.impostaSchermo(true)
    verifica(s.asserzioneSchermo, "schermo acceso")
    m.impostaSchermo(false)
    verifica(!s.asserzioneSchermo && s.asserzioneSistema, "schermo spento, sistema ancora sveglio")
}

prova("pmset che non va (permesso mancante): resta sveglio a coperchio aperto, lo dice, non insiste") {
    let (m, s, a) = nuovo { s, a in s.pmsetFunziona = false; a.preferenze.coperchio = true }
    m.avvia(scadenza: nil)
    verifica(s.asserzioneSistema && !a.coperchioNostro, "asserzione sì, coperchio no")
    verifica(m.avviso?.contains("permesso") == true, "avviso: \(m.avviso ?? "nessuno")")
    m.controlla(); m.controlla()
    verifica(s.chiamatePmset.count == 1, "nessun nuovo tentativo a ogni giro (\(s.chiamatePmset.count))")
    s.pmsetFunziona = true
    m.controllaSistema(); m.controlla()
    verifica(a.coperchioNostro && m.avviso == nil, "col permesso arrivato: riprova al minuto, e l'avviso sparisce")
}

prova("nuovo tempo durante una sessione: la scadenza si sposta") {
    let (m, s, a) = nuovo { _, a in a.preferenze.coperchio = true }
    m.avvia(scadenza: s.adesso.addingTimeInterval(300))
    verifica(s.guardiano == s.adesso.addingTimeInterval(300), "guardiano a 5 minuti")
    let nuova = s.adesso.addingTimeInterval(7200)
    m.avvia(scadenza: nuova)
    verifica(a.sessione?.scadenza == nuova && s.guardiano == s.adesso.addingTimeInterval(300), "sessione spostata, guardiano ancora vicino")
    s.adesso += 100
    m.controlla()
    verifica(s.guardiano == s.adesso.addingTimeInterval(respiro), "poi allungato col respiro")
    verifica(s.chiamatePmset == [true], "pmset chiamato una volta sola")
}

// MARK: Sveglio in carica

prova("in carica: sveglio anche chiuso, senza sessione") {
    let (m, s, a) = nuovo()
    m.impostaInCarica(true)
    verifica(m.sveglio && !m.attivo && a.sessione == nil, "sveglio per la carica, non a mano")
    verifica(s.asserzioneSistema && !s.asserzioneSchermo && s.sonno && a.coperchioNostro, "asserzione e pmset a 1, nostro")
    verifica(s.guardiano == s.adesso.addingTimeInterval(respiro), "guardiano a 10 minuti")
}

prova("in carica: stacchi la spina → torna a dormire, e se è chiuso dorme subito") {
    let (m, s, a) = nuovo()
    m.impostaInCarica(true)
    s.chiuso = true
    s.batteriaFinta = Batteria(percento: 79, aBatteria: true)
    m.controlla()
    verifica(!m.sveglio && !s.asserzioneSistema && !s.sonno && !a.coperchioNostro, "tutto spento, pmset a 0")
    verifica(s.guardiano == nil && s.dormite == 1, "guardiano disarmato, «dormi adesso»")
    s.chiuso = false
    s.batteriaFinta = Batteria(percento: 79, aBatteria: false)
    m.controlla()
    verifica(m.sveglio && s.sonno && a.coperchioNostro, "riattacchi la spina: di nuovo sveglio")
}

prova("in carica: spina staccata a coperchio aperto → niente «dormi adesso»") {
    let (m, s, _) = nuovo()
    m.impostaInCarica(true)
    s.batteriaFinta = Batteria(percento: 79, aBatteria: true)
    m.controlla()
    verifica(!s.sonno && s.dormite == 0, "pmset a 0, ma il Mac lo stai usando")
}

prova("in carica + sessione a mano: staccata la spina resta la sessione") {
    let (m, s, a) = nuovo()
    m.impostaInCarica(true)
    m.avvia(scadenza: s.adesso.addingTimeInterval(3600))
    s.chiuso = true
    s.batteriaFinta = Batteria(percento: 79, aBatteria: true)
    m.controlla()
    verifica(a.sessione != nil && s.asserzioneSistema, "sessione a mano ancora accesa, a coperchio aperto")
    verifica(!s.sonno && s.dormite == 1, "a coperchio chiuso no (non l'avevi chiesto): pmset a 0 e dorme")
}

prova("in carica: «Torna a dormire» chiude solo la sessione a mano") {
    let (m, s, a) = nuovo()
    m.impostaInCarica(true)
    m.avvia(scadenza: nil)
    m.ferma(motivo: nil)
    verifica(a.sessione == nil && m.sveglio && s.sonno, "attaccato: resta sveglio per la carica")
}

prova("in carica, Mac fisso: sempre sveglio con la sola asserzione") {
    let (m, s, _) = nuovo { s, _ in s.batteriaFinta = nil }
    m.impostaInCarica(true)
    verifica(m.sveglio && s.asserzioneSistema && s.chiamatePmset.isEmpty, "asserzione sì, pmset no")
}

prova("in carica, sonno già spento a mano (il Mac di oggi): non lo tocca; tolto quello, subentra") {
    let (m, s, a) = nuovo { s, _ in s.sonno = true }
    m.riprendi()
    m.impostaInCarica(true)
    verifica(m.sonnoDisattivatoDaAltri && !a.coperchioNostro && s.chiamatePmset.isEmpty, "non lo fa suo")
    s.sonno = false  // sudo pmset -b sleep 1 disablesleep 0, a mano
    m.controllaSistema()
    m.controlla()
    verifica(s.sonno && a.coperchioNostro && !m.sonnoDisattivatoDaAltri, "entro un minuto lo rimette, ed è suo")
}

prova("in carica: il guardiano scattato da solo viene rimediato al minuto") {
    let (m, s, a) = nuovo()
    m.impostaInCarica(true)
    s.sonno = false  // il guardiano ha rimesso il sonno (app ferma troppo a lungo)
    m.controllaSistema()
    verifica(!m.sonnoDisattivatoDaAltri, "non è «di altri»")
    m.controlla()
    verifica(s.sonno && a.coperchioNostro, "pmset di nuovo a 1")
}

prova("Esci con «Sveglio in carica» acceso: tutto a posto, ma la preferenza resta") {
    let (m, s, a) = nuovo()
    m.impostaInCarica(true)
    m.esci()
    verifica(!s.asserzioneSistema && !s.sonno && !a.coperchioNostro && s.guardiano == nil, "asserzione, pmset e guardiano spenti")
    verifica(a.preferenze.inCarica, "al prossimo avvio riparte da sola")
    verifica(s.dormite == 0, "uscendo non forza il sonno (potrebbe essere uno spegnimento)")
}

prova("Esci con pmset che non risponde: il guardiano resta armato e ci riprova lui") {
    let (m, s, a) = nuovo()
    m.impostaInCarica(true)
    s.pmsetFunziona = false
    m.esci()
    verifica(a.coperchioNostro && s.guardiano != nil, "ancora nostro, guardiano armato")
}

// MARK: Riavvii

prova("riavvio dopo un crash: sessione scaduta → si rimette tutto a posto") {
    let (m, s, a) = nuovo { s, a in
        s.sonno = true
        a.coperchioNostro = true
        a.preferenze.coperchio = true
        a.sessione = Sessione(scadenza: s.adesso.addingTimeInterval(-60))
    }
    m.riprendi()
    verifica(a.sessione == nil && !s.sonno && s.chiamatePmset == [false], "pmset a 0, sessione chiusa")
}

prova("riavvio dopo un crash: sessione ancora valida → riprende") {
    let (m, s, a) = nuovo { s, a in
        s.sonno = true
        a.coperchioNostro = true
        a.preferenze.coperchio = true
        a.sessione = Sessione(scadenza: s.adesso.addingTimeInterval(300))
    }
    m.riprendi()
    verifica(a.coperchioNostro && s.asserzioneSistema, "riprende, sempre nostro")
    verifica(s.chiamatePmset.isEmpty && s.guardiano == a.sessione?.scadenza, "pmset intatto, guardiano riarmato")
    verifica(!m.sonnoDisattivatoDaAltri, "non lo scambia per sonno spento da altri")
}

prova("riavvio con «Sveglio in carica» acceso: riparte senza sessione") {
    let (m, s, a) = nuovo { s, a in a.preferenze.inCarica = true }
    m.riprendi()
    verifica(m.sveglio && s.sonno && a.coperchioNostro, "sveglio e coperchio nostro")
}

prova("preferenze salvate da una versione vecchia (senza «inCarica»): si leggono") {
    let vecchie = #"{"coperchio":true,"schermo":false,"sogliaBatteria":30}"#.data(using: .utf8)!
    let p = try? JSONDecoder().decode(Preferenze.self, from: vecchie)
    verifica(p?.coperchio == true && p?.sogliaBatteria == 30 && p?.inCarica == false, "\(String(describing: p))")
}

// MARK: Testi

prova("testi del menu, in italiano e in inglese") {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Europe/Rome")!
    let adesso = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 23, minute: 15))!
    verifica(Testi.durata(45 * 60) == "45 min", "45 min")
    verifica(Testi.durata(60 * 60) == "1 h", "1 h")
    verifica(Testi.durata(125 * 60 - 10) == "2 h 5 min", "arrotonda per eccesso: \(Testi.durata(125 * 60 - 10))")
    verifica(Testi.breve(65 * 60) == "1:05" && Testi.breve(59) == "1m", "breve: \(Testi.breve(65 * 60)) \(Testi.breve(59))")
    let nove = Testi.prossima("9:00", dopo: adesso, calendario: cal)!
    verifica(Testi.fino(nove, adesso: adesso, calendario: cal) == "fino a domani alle 9:00", Testi.fino(nove, adesso: adesso, calendario: cal))
    let tardi = Testi.prossima("23:45", dopo: adesso, calendario: cal)!
    verifica(Testi.fino(tardi, adesso: adesso, calendario: cal) == "fino alle 23:45", "stesso giorno")
    let otto = cal.date(from: DateComponents(year: 2027, month: 1, day: 8, hour: 9))!
    verifica(Testi.fino(otto, adesso: adesso, calendario: cal) == "fino all'8 gennaio alle 9:00", Testi.fino(otto, adesso: adesso, calendario: cal))
    let primo = cal.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 9))!
    verifica(Testi.fino(primo, adesso: adesso, calendario: cal) == "fino al 1° gennaio alle 9:00", Testi.fino(primo, adesso: adesso, calendario: cal))
    verifica(Testi.prossima("25:00", dopo: adesso) == nil && Testi.prossima("8:61", dopo: adesso) == nil
             && Testi.prossima("ciao", dopo: adesso) == nil, "orari sbagliati rifiutati")
    verifica(Testi.prossima("9", dopo: adesso, calendario: cal) == nove, "«9» = «9:00»")

    Lingua.attuale = .en
    verifica(Testi.fino(nove, adesso: adesso, calendario: cal) == "until tomorrow at 9:00", Testi.fino(nove, adesso: adesso, calendario: cal))
    verifica(Testi.fino(tardi, adesso: adesso, calendario: cal) == "until 23:45", Testi.fino(tardi, adesso: adesso, calendario: cal))
    verifica(Testi.fino(otto, adesso: adesso, calendario: cal) == "until January 8 at 9:00", Testi.fino(otto, adesso: adesso, calendario: cal))
    let (m, _, _) = nuovo { s, _ in s.batteriaFinta = Batteria(percento: 10, aBatteria: true) }
    m.avvia(scadenza: nil)
    verifica(m.avviso == "Battery at 10%: below 20%, not starting", "avviso in inglese: \(m.avviso ?? "nessuno")")
}

prova("permesso: la riga di sudoers passa da AppleScript intatta e visudo la accetta") {
    // Stesso percorso del vero (AppleScript → sh → printf → visudo → install), ma senza password:
    // file di prova in una cartella temporanea e senza «-o root -g wheel».
    let cartella = FileManager.default.temporaryDirectory.appendingPathComponent("insomnia prova \(getpid())")
    try? FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: cartella) }
    let file = cartella.appendingPathComponent("insomnia").path
    verifica(Permesso.shellInstallazione(utente: "mario; rm -rf ~", file: file) == nil, "nome utente strano rifiutato")
    let shell = Permesso.shellInstallazione(utente: "mario.rossi", file: file)!
        .replacingOccurrences(of: "-o root -g wheel ", with: "")
    let (codice, uscita) = esegui(["/usr/bin/osascript", "-e", Permesso.appleScript(shell, perché: nil, amministratore: false)])
    verifica(codice == 0, "osascript: \(uscita)")
    let scritto = (try? String(contentsOfFile: file, encoding: .utf8)) ?? ""
    let atteso = "mario.rossi ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1\n"
    verifica(scritto == atteso, "contenuto: \(scritto.debugDescription)")
    let permessi = (try? FileManager.default.attributesOfItem(atPath: file)[.posixPermissions] as? Int) ?? 0
    verifica(permessi == 0o440, "permessi \(String(permessi, radix: 8))")
    verifica(Permesso.appleScript("echo \"ciao\" \\ fine", perché: "x").hasPrefix(#"do shell script "echo \"ciao\" \\ fine" with prompt "x""#),
             "virgolette e barre rovesciate protette")
}

print("\n\(fatte - fallite)/\(fatte) verifiche passate")
exit(fallite == 0 ? 0 : 1)
