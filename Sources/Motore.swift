// Motore.swift: la logica di Niente Nanna, senza interfaccia.
// Tutto quello che tocca il sistema passa dal protocollo `Sistema`, così le prove
// (tests/main.swift) usano un sistema finto e non cambiano niente sul Mac.

import Foundation

struct Batteria: Equatable {
    var percento: Int
    var aBatteria: Bool
}

/// Quello che il motore chiede al Mac.
protocol Sistema: AnyObject {
    var adesso: Date { get }
    /// `pmset -g` → SleepDisabled: true se il Mac non dorme mai, neanche a coperchio chiuso.
    func sonnoDisattivato() -> Bool?
    /// `sudo -n pmset -a disablesleep 1|0`. Restituisce false se non è riuscito.
    func disattivaSonno(_ si: Bool) -> Bool
    var permessoCoperchio: Bool { get }
    func batteria() -> Batteria?
    /// Asserzioni IOKit: tengono sveglio il Mac a coperchio aperto, finché l'app è viva.
    func asserzioni(sistema: Bool, schermo: Bool)
    /// Rimette il sonno da solo alla scadenza anche se l'app viene chiusa a forza. nil = disarma.
    func armaGuardiano(scadenza: Date?)
}

struct Sessione: Codable, Equatable {
    var scadenza: Date?            // nil = senza limite
    var coperchioNostro = false    // disablesleep=1 l'abbiamo messo noi: tocca a noi toglierlo
}

struct Preferenze: Codable, Equatable {
    var coperchio = false          // anche a coperchio chiuso
    var schermo = false            // tieni acceso anche lo schermo
    var sogliaBatteria = 20        // a batteria si ferma a questa percentuale; 0 = mai
}

protocol Archivio: AnyObject {
    var sessione: Sessione? { get set }
    var preferenze: Preferenze { get set }
}

final class Motore {
    let sistema: Sistema
    let archivio: Archivio
    /// Una riga da mostrare nel menu: perché si è fermato, o cosa non è andato.
    private(set) var avviso: String?
    /// SleepDisabled=1 messo da qualcun altro (a mano o da un'altra app): non lo tocchiamo da soli.
    private(set) var sonnoDisattivatoDaAltri = false

    init(sistema: Sistema, archivio: Archivio) {
        self.sistema = sistema
        self.archivio = archivio
    }

    var sessione: Sessione? { archivio.sessione }
    var preferenze: Preferenze { archivio.preferenze }
    var attivo: Bool { archivio.sessione != nil }

    /// All'avvio. Se c'è una sessione salvata, l'app si era chiusa male (al Quit la sessione si
    /// cancella): se è scaduta si rimette tutto a posto, altrimenti si riprende.
    func riprendi() {
        guard let s = archivio.sessione else { controllaSistema(); return }
        if let scadenza = s.scadenza, scadenza <= sistema.adesso {
            ferma(motivo: nil)
        } else {
            applica()
        }
    }

    func avvia(scadenza: Date?) {
        avviso = nil
        let p = archivio.preferenze
        if p.sogliaBatteria > 0, let b = sistema.batteria(), b.aBatteria, b.percento <= p.sogliaBatteria {
            avviso = "Batteria al \(b.percento)%: sotto il \(p.sogliaBatteria)%, non parto"
            return
        }
        var s = archivio.sessione ?? Sessione()
        s.scadenza = scadenza
        archivio.sessione = s
        applica()
    }

    func ferma(motivo: String?) {
        avviso = motivo
        if let s = archivio.sessione, s.coperchioNostro, !sistema.disattivaSonno(false) {
            avviso = "Non sono riuscito a riattivare il sonno (pmset)"
        }
        archivio.sessione = nil
        sistema.asserzioni(sistema: false, schermo: false)
        sistema.armaGuardiano(scadenza: nil)
        controllaSistema()
    }

    func impostaCoperchio(_ si: Bool) {
        archivio.preferenze.coperchio = si
        if attivo { applica() }
    }

    func impostaSchermo(_ si: Bool) {
        archivio.preferenze.schermo = si
        if attivo { applica() }
    }

    func impostaSoglia(_ percento: Int) {
        archivio.preferenze.sogliaBatteria = percento
        _ = controlla()
    }

    /// Ogni pochi secondi: scadenza e batteria. Restituisce true se ha fermato la sessione.
    @discardableResult
    func controlla() -> Bool {
        guard let s = archivio.sessione else { return false }
        if let scadenza = s.scadenza, scadenza <= sistema.adesso {
            ferma(motivo: nil)
            return true
        }
        let soglia = archivio.preferenze.sogliaBatteria
        if soglia > 0, let b = sistema.batteria(), b.aBatteria, b.percento <= soglia {
            ferma(motivo: "Fermato alle \(Testi.ora(sistema.adesso)): batteria al \(b.percento)%")
            return true
        }
        return false
    }

    /// Rilegge pmset: il sonno può averlo disattivato qualcun altro.
    func controllaSistema() {
        let nostro = archivio.sessione?.coperchioNostro ?? false
        sonnoDisattivatoDaAltri = !nostro && sistema.sonnoDisattivato() == true
    }

    /// Rimette SleepDisabled=0 quando l'aveva messo qualcun altro (lo chiede l'utente dal menu).
    func riattivaSonnoDiSistema() -> Bool {
        let ok = sistema.disattivaSonno(false)
        if !ok { avviso = "Non sono riuscito a riattivare il sonno (pmset)" }
        controllaSistema()
        return ok
    }

    /// Porta il Mac nello stato chiesto da sessione + preferenze.
    private func applica() {
        guard var s = archivio.sessione else { return }
        let p = archivio.preferenze
        sistema.asserzioni(sistema: true, schermo: p.schermo)
        if p.coperchio, !s.coperchioNostro {
            if sistema.sonnoDisattivato() == true {
                // Già disattivato da qualcun altro: va bene così, ma non è nostro e non lo togliamo.
            } else if sistema.disattivaSonno(true) {
                s.coperchioNostro = true
            } else {
                avviso = "A coperchio chiuso non riesco: manca il permesso?"
            }
        } else if !p.coperchio, s.coperchioNostro, sistema.disattivaSonno(false) {
            s.coperchioNostro = false
        }
        archivio.sessione = s
        sistema.armaGuardiano(scadenza: s.coperchioNostro ? s.scadenza : nil)
        controllaSistema()
    }
}

/// Testi del menu, qui perché si provano insieme al motore.
enum Testi {
    static func ora(_ d: Date, calendario: Calendar = .current) -> String {
        let c = calendario.dateComponents([.hour, .minute], from: d)
        return String(format: "%d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    /// «alle 14:30», «domani alle 8:00»
    static func quando(_ d: Date, adesso: Date, calendario: Calendar = .current) -> String {
        if calendario.isDate(d, inSameDayAs: adesso) { return "alle \(ora(d, calendario: calendario))" }
        if let domani = calendario.date(byAdding: .day, value: 1, to: adesso),
           calendario.isDate(d, inSameDayAs: domani) {
            return "domani alle \(ora(d, calendario: calendario))"
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "it_IT")
        f.calendar = calendario
        f.timeZone = calendario.timeZone
        f.dateFormat = "d MMMM"
        return "il \(f.string(from: d)) alle \(ora(d, calendario: calendario))"
    }

    /// Minuti arrotondati per eccesso: «45 min», «1 h», «2 h 5 min».
    static func durata(_ secondi: TimeInterval) -> String {
        let m = max(0, Int((secondi / 60).rounded(.up)))
        if m < 60 { return "\(m) min" }
        return m % 60 == 0 ? "\(m / 60) h" : "\(m / 60) h \(m % 60) min"
    }

    /// Accanto all'icona: «45m», «1:05».
    static func breve(_ secondi: TimeInterval) -> String {
        let m = max(0, Int((secondi / 60).rounded(.up)))
        return m < 60 ? "\(m)m" : String(format: "%d:%02d", m / 60, m % 60)
    }

    /// Il prossimo «8:00» (o «8», «08:30») dopo `adesso`: oggi se non è ancora passato, se no domani.
    static func prossima(_ testo: String, dopo adesso: Date, calendario: Calendar = .current) -> Date? {
        let parti = testo.split(separator: ":").map { Int($0) }
        guard (1...2).contains(parti.count), let h = parti[0], (0...23).contains(h) else { return nil }
        let m = parti.count == 2 ? parti[1] : 0
        guard let m, (0...59).contains(m) else { return nil }
        return calendario.nextDate(after: adesso, matching: DateComponents(hour: h, minute: m, second: 0),
                                   matchingPolicy: .nextTime)
    }
}
