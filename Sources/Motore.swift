// Motore.swift: la logica di Insomnia, senza interfaccia.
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
    /// nil = Mac fisso, senza batteria (e senza coperchio).
    func batteria() -> Batteria?
    /// Asserzioni IOKit: tengono sveglio il Mac a coperchio aperto, finché l'app è viva.
    func asserzioni(sistema: Bool, schermo: Bool)
    /// Un processo staccato che alla scadenza rimette il sonno anche se l'app è morta. nil = disarma.
    func armaGuardiano(scadenza: Date?)
    /// Coperchio chiuso e nessuno schermo esterno: nessuno sta usando il Mac.
    func chiusoSenzaSchermi() -> Bool
    /// `pmset sleepnow`
    func dormiOra()
}

/// Acceso a mano: «Resta sveglio» o «Resta sveglio per…».
struct Sessione: Codable, Equatable {
    var scadenza: Date?            // nil = senza limite
}

struct Preferenze: Codable, Equatable {
    var coperchio = false          // anche a coperchio chiuso
    var schermo = false            // tieni acceso anche lo schermo
    var sogliaBatteria = 20        // a batteria si ferma a questa percentuale; 0 = mai
    var inCarica = false           // sveglio, anche chiuso, finché è attaccato alla corrente

    init() {}

    /// Le chiavi che mancano (preferenze salvate da una versione più vecchia) prendono il valore di serie.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let base = Preferenze()
        coperchio = try c.decodeIfPresent(Bool.self, forKey: .coperchio) ?? base.coperchio
        schermo = try c.decodeIfPresent(Bool.self, forKey: .schermo) ?? base.schermo
        sogliaBatteria = try c.decodeIfPresent(Int.self, forKey: .sogliaBatteria) ?? base.sogliaBatteria
        inCarica = try c.decodeIfPresent(Bool.self, forKey: .inCarica) ?? base.inCarica
    }
}

protocol Archivio: AnyObject {
    var sessione: Sessione? { get set }
    var preferenze: Preferenze { get set }
    /// SleepDisabled=1 l'abbiamo messo noi: tocca a noi toglierlo (anche dopo un crash).
    var coperchioNostro: Bool { get set }
}

final class Motore {
    /// Se l'app muore, il guardiano rimette il sonno entro questo tempo.
    static let respiro: TimeInterval = 600
    static var avvisoPermesso: String {
        t("A coperchio chiuso non riesco: manca il permesso?", "Can't stay awake with the lid closed: missing permission?")
    }

    let sistema: Sistema
    let archivio: Archivio
    /// Una riga da mostrare nel menu: perché si è fermato, o cosa non è andato.
    private(set) var avviso: String?
    /// SleepDisabled=1 messo da qualcun altro (a mano o da un'altra app): non lo tocchiamo da soli.
    private(set) var sonnoDisattivatoDaAltri = false
    private var guardianoArmato: Date?
    /// pmset ha già detto di no: non si riprova a ogni giro (si riprova una volta al minuto).
    private var permessoMancante = false

    init(sistema: Sistema, archivio: Archivio) {
        self.sistema = sistema
        self.archivio = archivio
    }

    var sessione: Sessione? { archivio.sessione }
    var preferenze: Preferenze { archivio.preferenze }
    var coperchioNostro: Bool { archivio.coperchioNostro }
    /// Acceso a mano.
    var attivo: Bool { archivio.sessione != nil }
    /// «Sveglio in carica» acceso e Mac attaccato alla corrente. Un Mac fisso è sempre attaccato.
    var sveglioPerCarica: Bool { archivio.preferenze.inCarica && sistema.batteria()?.aBatteria != true }
    var sveglio: Bool { attivo || sveglioPerCarica }
    /// Solo i portatili hanno un coperchio (e una batteria).
    var haCoperchio: Bool { sistema.batteria() != nil }

    /// All'avvio, anche dopo un crash: una sessione scaduta si chiude, il resto si rimette com'era.
    func riprendi() {
        controllaSistema()
        if let scadenza = archivio.sessione?.scadenza, scadenza <= sistema.adesso {
            archivio.sessione = nil
        }
        applica(addormentaSeChiuso: false)
    }

    func avvia(scadenza: Date?) {
        avviso = nil
        let p = archivio.preferenze
        if p.sogliaBatteria > 0, let b = sistema.batteria(), b.aBatteria, b.percento <= p.sogliaBatteria {
            avviso = t("Batteria al \(b.percento)%: sotto il \(p.sogliaBatteria)%, non parto",
                       "Battery at \(b.percento)%: below \(p.sogliaBatteria)%, not starting")
            return
        }
        archivio.sessione = Sessione(scadenza: scadenza)
        permessoMancante = false
        applica(addormentaSeChiuso: false)
    }

    /// «Torna a dormire»: chiude la sessione a mano. «Sveglio in carica», se acceso, resta.
    func ferma(motivo: String?) {
        avviso = motivo
        archivio.sessione = nil
        applica(addormentaSeChiuso: false)
    }

    /// L'app si chiude (Esci, logout, spegnimento, `pkill`): il Mac torna a dormire come prima.
    /// Le preferenze restano, così al prossimo avvio «Sveglio in carica» riparte da solo.
    func esci() {
        archivio.sessione = nil
        sistema.asserzioni(sistema: false, schermo: false)
        if archivio.coperchioNostro {
            guard sistema.disattivaSonno(false) else { return }  // ci riprova il guardiano
            archivio.coperchioNostro = false
        }
        sistema.armaGuardiano(scadenza: nil)
        guardianoArmato = nil
    }

    func impostaCoperchio(_ si: Bool) {
        archivio.preferenze.coperchio = si
        permessoMancante = false
        applica(addormentaSeChiuso: false)
    }

    func impostaSchermo(_ si: Bool) {
        archivio.preferenze.schermo = si
        applica(addormentaSeChiuso: false)
    }

    func impostaInCarica(_ si: Bool) {
        archivio.preferenze.inCarica = si
        permessoMancante = false
        applica(addormentaSeChiuso: false)
    }

    func impostaSoglia(_ percento: Int) {
        archivio.preferenze.sogliaBatteria = percento
        controlla()
    }

    /// Ogni pochi secondi e quando cambia l'alimentazione: scadenza, batteria, caricatore e guardiano.
    /// Restituisce true se ha chiuso la sessione a mano.
    @discardableResult
    func controlla() -> Bool {
        var chiusa = false
        if let s = archivio.sessione {
            let soglia = archivio.preferenze.sogliaBatteria
            if let scadenza = s.scadenza, scadenza <= sistema.adesso {
                archivio.sessione = nil
                avviso = nil
                chiusa = true
            } else if soglia > 0, let b = sistema.batteria(), b.aBatteria, b.percento <= soglia {
                archivio.sessione = nil
                avviso = t("Fermato alle \(Testi.ora(sistema.adesso)): batteria al \(b.percento)%",
                           "Stopped at \(Testi.ora(sistema.adesso)): battery at \(b.percento)%")
                chiusa = true
            }
        }
        applica(addormentaSeChiuso: true)
        return chiusa
    }

    /// Rilegge pmset (una volta al minuto): il sonno può averlo cambiato qualcun altro, o il guardiano.
    func controllaSistema() {
        let stato = sistema.sonnoDisattivato()
        if archivio.coperchioNostro, stato == false {
            archivio.coperchioNostro = false  // tolto da fuori: al prossimo giro si rimette, se serve
        }
        sonnoDisattivatoDaAltri = !archivio.coperchioNostro && stato == true
        permessoMancante = false
    }

    /// Rimette SleepDisabled=0 quando l'aveva messo qualcun altro (lo chiede l'utente dal menu).
    func riattivaSonnoDiSistema() -> Bool {
        let ok = sistema.disattivaSonno(false)
        if !ok { avviso = t("Non sono riuscito a riattivare il sonno (pmset)", "Couldn't turn sleep back on (pmset)") }
        controllaSistema()
        return ok
    }

    /// Porta il Mac nello stato chiesto da sessione, preferenze e alimentazione.
    private func applica(addormentaSeChiuso: Bool) {
        let p = archivio.preferenze
        let manuale = archivio.sessione != nil
        let carica = sveglioPerCarica
        sistema.asserzioni(sistema: manuale || carica, schermo: manuale && p.schermo)

        let vuoleCoperchio = haCoperchio && ((manuale && p.coperchio) || carica)
        if vuoleCoperchio, !archivio.coperchioNostro {
            if sonnoDisattivatoDaAltri || permessoMancante {
                // Già spento da altri: va bene così, ma non è nostro e non lo togliamo.
            } else if sistema.sonnoDisattivato() == true {
                sonnoDisattivatoDaAltri = true
            } else if sistema.disattivaSonno(true) {
                archivio.coperchioNostro = true
                if avviso == Motore.avvisoPermesso { avviso = nil }
            } else {
                permessoMancante = true
                avviso = Motore.avvisoPermesso
            }
        } else if !vuoleCoperchio, archivio.coperchioNostro {
            if sistema.disattivaSonno(false) {
                archivio.coperchioNostro = false
                // Finito da solo (scadenza, batteria, spina staccata) mentre è chiuso: va a dormire adesso.
                if addormentaSeChiuso, sistema.chiusoSenzaSchermi() { sistema.dormiOra() }
            } else {
                avviso = t("Non sono riuscito a riattivare il sonno (pmset)", "Couldn't turn sleep back on (pmset)")
            }
        }
        rinnovaGuardiano()
    }

    /// Finché SleepDisabled=1 è nostro c'è sempre un guardiano: scatta alla scadenza della sessione
    /// o, al più tardi, fra `respiro`. Si rinnova quando mancano meno di metà del respiro, quindi
    /// finché l'app è viva non scatta mai prima del tempo; se l'app muore, il sonno torna da solo.
    private func rinnovaGuardiano() {
        guard archivio.coperchioNostro else {
            if guardianoArmato != nil {
                sistema.armaGuardiano(scadenza: nil)
                guardianoArmato = nil
            }
            return
        }
        let adesso = sistema.adesso
        var obiettivo = adesso.addingTimeInterval(Motore.respiro)
        if !sveglioPerCarica, let s = archivio.sessione?.scadenza, s < obiettivo { obiettivo = s }
        if let g = guardianoArmato {
            let prima = obiettivo < g
            let daAllungare = obiettivo > g && g.timeIntervalSince(adesso) < Motore.respiro / 2
            if !prima && !daAllungare { return }
        }
        sistema.armaGuardiano(scadenza: obiettivo)
        guardianoArmato = obiettivo
    }
}

/// La lingua dei testi: italiano se il Mac è in italiano, se no inglese.
enum Lingua {
    case it, en
    static var attuale: Lingua = Locale.preferredLanguages.first?.lowercased().hasPrefix("it") == true ? .it : .en
}

func t(_ it: String, _ en: String) -> String { Lingua.attuale == .it ? it : en }

/// Testi del menu, qui perché si provano insieme al motore.
enum Testi {
    static func ora(_ d: Date, calendario: Calendar = .current) -> String {
        let c = calendario.dateComponents([.hour, .minute], from: d)
        return String(format: "%d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    /// «fino alle 14:30», «fino a domani alle 9:00», «fino all'8 gennaio alle 9:00»; «until 14:30», …
    static func fino(_ d: Date, adesso: Date, calendario: Calendar = .current) -> String {
        let h = ora(d, calendario: calendario)
        if calendario.isDate(d, inSameDayAs: adesso) { return t("fino alle \(h)", "until \(h)") }
        if let domani = calendario.date(byAdding: .day, value: 1, to: adesso),
           calendario.isDate(d, inSameDayAs: domani) {
            return t("fino a domani alle \(h)", "until tomorrow at \(h)")
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: Lingua.attuale == .it ? "it_IT" : "en_US")
        f.calendar = calendario
        f.timeZone = calendario.timeZone
        f.dateFormat = "MMMM"
        let mese = f.string(from: d)
        let giorno = calendario.component(.day, from: d)
        switch giorno {
        case 1: return t("fino al 1° \(mese) alle \(h)", "until \(mese) 1 at \(h)")
        case 8, 11: return t("fino all'\(giorno) \(mese) alle \(h)", "until \(mese) \(giorno) at \(h)")
        default: return t("fino al \(giorno) \(mese) alle \(h)", "until \(mese) \(giorno) at \(h)")
        }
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

    /// Il prossimo «9:00» (o «9», «09:30») dopo `adesso`: oggi se non è ancora passato, se no domani.
    static func prossima(_ testo: String, dopo adesso: Date, calendario: Calendar = .current) -> Date? {
        let parti = testo.split(separator: ":").map { Int($0) }
        guard (1...2).contains(parti.count), let h = parti[0], (0...23).contains(h) else { return nil }
        let m = parti.count == 2 ? parti[1] : 0
        guard let m, (0...59).contains(m) else { return nil }
        return calendario.nextDate(after: adesso, matching: DateComponents(hour: h, minute: m, second: 0),
                                   matchingPolicy: .nextTime)
    }
}
