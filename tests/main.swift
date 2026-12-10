// Prove di Niente Nanna: ./prove.sh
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
    var chiamatePmset: [Bool] = []

    func sonnoDisattivato() -> Bool? { sonno }
    func disattivaSonno(_ si: Bool) -> Bool {
        chiamatePmset.append(si)
        guard pmsetFunziona else { return false }
        sonno = si
        return true
    }
    func batteria() -> Batteria? { batteriaFinta }
    func asserzioni(sistema: Bool, schermo: Bool) { asserzioneSistema = sistema; asserzioneSchermo = schermo }
    func armaGuardiano(scadenza: Date?) { guardiano = scadenza }
}

final class ArchivioFinto: Archivio {
    var sessione: Sessione?
    var preferenze = Preferenze()
}

func nuovo(_ prepara: (SistemaFinto, ArchivioFinto) -> Void = { _, _ in }) -> (Motore, SistemaFinto, ArchivioFinto) {
    let s = SistemaFinto(), a = ArchivioFinto()
    prepara(s, a)
    return (Motore(sistema: s, archivio: a), s, a)
}

func prova(_ nome: String, _ corpo: () -> Void) {
    let prima = fallite
    corpo()
    print(fallite == prima ? "✓ \(nome)" : "✗ \(nome)")
}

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

prova("senza limite: solo l'asserzione, pmset non si tocca") {
    let (m, s, a) = nuovo()
    m.avvia(scadenza: nil)
    verifica(s.asserzioneSistema && !s.asserzioneSchermo, "asserzione di sistema accesa, schermo no")
    verifica(s.chiamatePmset.isEmpty, "nessuna chiamata a pmset")
    verifica(a.sessione == Sessione(scadenza: nil, coperchioNostro: false), "sessione salvata")
    m.ferma(motivo: nil)
    verifica(!s.asserzioneSistema && a.sessione == nil, "a nanna: asserzione spenta, sessione cancellata")
}

prova("coperchio chiuso: pmset a 1 e, alla fine, di nuovo a 0") {
    let (m, s, a) = nuovo { _, a in a.preferenze.coperchio = true }
    let scadenza = s.adesso.addingTimeInterval(3600)
    m.avvia(scadenza: scadenza)
    verifica(s.sonno && a.sessione?.coperchioNostro == true, "SleepDisabled=1, ed è nostro")
    verifica(s.guardiano == scadenza, "guardiano armato alla scadenza")
    m.ferma(motivo: nil)
    verifica(!s.sonno && s.chiamatePmset == [true, false], "pmset 1 poi 0")
    verifica(s.guardiano == nil, "guardiano disarmato")
}

prova("coperchio senza limite: niente guardiano") {
    let (m, s, _) = nuovo { _, a in a.preferenze.coperchio = true }
    m.avvia(scadenza: nil)
    verifica(s.sonno && s.guardiano == nil, "pmset a 1, guardiano no")
}

prova("sonno già spento da altri: non lo facciamo nostro e non lo tocchiamo") {
    let (m, s, a) = nuovo { s, a in s.sonno = true; a.preferenze.coperchio = true }
    m.riprendi()
    verifica(m.sonnoDisattivatoDaAltri, "riconosciuto all'avvio")
    m.avvia(scadenza: s.adesso.addingTimeInterval(600))
    verifica(a.sessione?.coperchioNostro == false && s.chiamatePmset.isEmpty, "non è nostro, pmset intatto")
    m.ferma(motivo: nil)
    verifica(s.sonno && s.chiamatePmset.isEmpty, "alla fine resta com'era")
    verifica(m.riattivaSonnoDiSistema() && !s.sonno && !m.sonnoDisattivatoDaAltri, "«Rimetti il sonno normale» lo rimette")
}

prova("scadenza passata: si ferma da solo") {
    let (m, s, a) = nuovo { _, a in a.preferenze.coperchio = true }
    m.avvia(scadenza: s.adesso.addingTimeInterval(900))
    s.adesso += 899
    verifica(!m.controlla() && a.sessione != nil, "un secondo prima: ancora sveglio")
    s.adesso += 1
    verifica(m.controlla() && a.sessione == nil && !s.sonno, "alla scadenza: fermo e pmset a 0")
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

prova("Mac fisso (senza batteria): nessun limite") {
    let (m, _, a) = nuovo { s, _ in s.batteriaFinta = nil }
    m.avvia(scadenza: nil)
    verifica(!m.controlla() && a.sessione != nil, "continua")
}

prova("coperchio acceso e spento a sessione in corso") {
    let (m, s, a) = nuovo()
    m.avvia(scadenza: nil)
    m.impostaCoperchio(true)
    verifica(s.sonno && a.sessione?.coperchioNostro == true, "acceso: pmset a 1")
    m.impostaCoperchio(false)
    verifica(!s.sonno && a.sessione?.coperchioNostro == false, "spento: pmset a 0")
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

prova("pmset che non va (permesso mancante): resta sveglio a coperchio aperto e lo dice") {
    let (m, s, a) = nuovo { s, a in s.pmsetFunziona = false; a.preferenze.coperchio = true }
    m.avvia(scadenza: nil)
    verifica(s.asserzioneSistema && a.sessione?.coperchioNostro == false, "asserzione sì, coperchio no")
    verifica(m.avviso?.contains("permesso") == true, "avviso: \(m.avviso ?? "nessuno")")
}

prova("riavvio dopo un crash: sessione scaduta → si rimette tutto a posto") {
    let (m, s, a) = nuovo { s, a in
        s.sonno = true
        a.sessione = Sessione(scadenza: s.adesso.addingTimeInterval(-60), coperchioNostro: true)
    }
    m.riprendi()
    verifica(a.sessione == nil && !s.sonno && s.chiamatePmset == [false], "pmset a 0, sessione chiusa")
}

prova("riavvio dopo un crash: sessione ancora valida → riprende") {
    let (m, s, a) = nuovo { s, a in
        s.sonno = true
        a.preferenze.coperchio = true
        a.sessione = Sessione(scadenza: s.adesso.addingTimeInterval(600), coperchioNostro: true)
    }
    m.riprendi()
    verifica(a.sessione?.coperchioNostro == true && s.asserzioneSistema, "riprende, sempre nostro")
    verifica(s.chiamatePmset.isEmpty && s.guardiano == a.sessione?.scadenza, "pmset intatto, guardiano riarmato")
    verifica(!m.sonnoDisattivatoDaAltri, "non lo scambia per sonno spento da altri")
}

prova("nuovo tempo durante una sessione: la scadenza si sposta") {
    let (m, s, a) = nuovo { _, a in a.preferenze.coperchio = true }
    m.avvia(scadenza: s.adesso.addingTimeInterval(600))
    let nuova = s.adesso.addingTimeInterval(7200)
    m.avvia(scadenza: nuova)
    verifica(a.sessione?.scadenza == nuova && s.guardiano == nuova, "scadenza e guardiano spostati")
    verifica(s.chiamatePmset == [true], "pmset chiamato una volta sola")
}

prova("testi del menu") {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Europe/Rome")!
    let adesso = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 23, minute: 15))!
    verifica(Testi.durata(45 * 60) == "45 min", "45 min")
    verifica(Testi.durata(60 * 60) == "1 h", "1 h")
    verifica(Testi.durata(125 * 60 - 10) == "2 h 5 min", "arrotonda per eccesso: \(Testi.durata(125 * 60 - 10))")
    verifica(Testi.breve(65 * 60) == "1:05" && Testi.breve(59) == "1m", "breve: \(Testi.breve(65 * 60)) \(Testi.breve(59))")
    let otto = Testi.prossima("8:00", dopo: adesso, calendario: cal)!
    verifica(Testi.quando(otto, adesso: adesso, calendario: cal) == "domani alle 8:00", Testi.quando(otto, adesso: adesso, calendario: cal))
    let tardi = Testi.prossima("23:45", dopo: adesso, calendario: cal)!
    verifica(Testi.quando(tardi, adesso: adesso, calendario: cal) == "alle 23:45", "stesso giorno")
    verifica(Testi.prossima("25:00", dopo: adesso) == nil && Testi.prossima("8:61", dopo: adesso) == nil
             && Testi.prossima("ciao", dopo: adesso) == nil, "orari sbagliati rifiutati")
    verifica(Testi.prossima("8", dopo: adesso, calendario: cal) == otto, "«8» = «8:00»")
}

prova("permesso: la riga di sudoers passa da AppleScript intatta e visudo la accetta") {
    // Stesso percorso del vero (AppleScript → sh → printf → visudo → install), ma senza password:
    // file di prova in una cartella temporanea e senza «-o root -g wheel».
    let cartella = FileManager.default.temporaryDirectory.appendingPathComponent("nn prova \(getpid())")
    try? FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: cartella) }
    let file = cartella.appendingPathComponent("niente-nanna").path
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
