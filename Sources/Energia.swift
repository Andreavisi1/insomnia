// Energia.swift: il `Sistema` vero (IOKit, pmset, batteria), il permesso per pmset e le preferenze.
// Niente AppKit qui: le prove lo compilano insieme al motore.

import CoreGraphics
import Foundation
import IOKit
import IOKit.ps
import IOKit.pwr_mgt

enum Costanti {
    static let identificativo = Bundle.main.bundleIdentifier ?? "io.github.andreavisi1.insomnia"
    static let pagina = "https://github.com/Andreavisi1/insomnia"
    /// Senza punti nel nome: sudo ignora i file di sudoers.d che contengono un punto.
    static let filePermesso = "/etc/sudoers.d/insomnia"
    static let pmset = "/usr/bin/pmset"
    /// Col bundle id, non «Insomnia»: quella cartella è dell'Insomnia di Kong.
    static var cartella: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(identificativo, isDirectory: true)
    }
}

/// Esegue un programma e restituisce codice d'uscita e testo stampato (stdout + stderr).
@discardableResult
func esegui(_ comando: [String]) -> (codice: Int32, uscita: String) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: comando[0])
    p.arguments = Array(comando.dropFirst())
    let tubo = Pipe()
    p.standardOutput = tubo
    p.standardError = tubo
    p.standardInput = FileHandle.nullDevice
    do { try p.run() } catch { return (-1, "\(error)") }
    let dati = tubo.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return (p.terminationStatus, String(decoding: dati, as: UTF8.self))
}

/// Tra apici singoli per /bin/sh.
func apici(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

final class SistemaMac: Sistema {
    private let pmsetScrittura: [String]
    private let pmsetLettura: String
    private let fileGuardiano: URL
    private let filePermesso: String
    private var idSistema: IOPMAssertionID = 0
    private var idSchermo: IOPMAssertionID = 0
    private var guardianoArmato: Date?

    /// I parametri servono alle prove, che passano un pmset finto.
    init(pmsetScrittura: [String] = ["/usr/bin/sudo", "-n", Costanti.pmset],
         pmsetLettura: String = Costanti.pmset,
         cartella: URL = Costanti.cartella,
         filePermesso: String = Costanti.filePermesso) {
        self.pmsetScrittura = pmsetScrittura
        self.pmsetLettura = pmsetLettura
        self.fileGuardiano = cartella.appendingPathComponent("guardiano")
        self.filePermesso = filePermesso
    }

    var adesso: Date { Date() }

    func sonnoDisattivato() -> Bool? {
        let (codice, uscita) = esegui([pmsetLettura, "-g"])
        guard codice == 0 else { return nil }
        for riga in uscita.split(separator: "\n") {
            let parti = riga.split(whereSeparator: { $0 == " " || $0 == "\t" })
            if parti.count >= 2, parti[0] == "SleepDisabled" { return parti[1] == "1" }
        }
        return false  // la riga c'è solo se qualcuno l'ha impostata
    }

    func disattivaSonno(_ si: Bool) -> Bool {
        esegui(pmsetScrittura + ["-a", "disablesleep", si ? "1" : "0"]).codice == 0
    }

    var permessoCoperchio: Bool { FileManager.default.fileExists(atPath: filePermesso) }

    func batteria() -> Batteria? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let fonti = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for fonte in fonti {
            guard let d = IOPSGetPowerSourceDescription(info, fonte)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            let attuale = d[kIOPSCurrentCapacityKey] as? Int ?? 0
            let massima = d[kIOPSMaxCapacityKey] as? Int ?? 100
            return Batteria(percento: massima > 0 ? attuale * 100 / massima : attuale,
                            aBatteria: d[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue)
        }
        return nil  // Mac fisso: niente batteria
    }

    func asserzioni(sistema: Bool, schermo: Bool) {
        imposta(&idSistema, tipo: "PreventUserIdleSystemSleep", acceso: sistema)
        imposta(&idSchermo, tipo: "PreventUserIdleDisplaySleep", acceso: sistema && schermo)
    }

    private func imposta(_ id: inout IOPMAssertionID, tipo: String, acceso: Bool) {
        if acceso, id == 0 {
            var nuovo: IOPMAssertionID = 0
            let esito = IOPMAssertionCreateWithName(tipo as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                    "Insomnia" as CFString, &nuovo)
            if esito == kIOReturnSuccess { id = nuovo }
        } else if !acceso, id != 0 {
            IOPMAssertionRelease(id)
            id = 0
        }
    }

    func chiusoSenzaSchermi() -> Bool {
        let radice = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard radice != 0 else { return false }
        defer { IOObjectRelease(radice) }
        let chiuso = IORegistryEntryCreateCFProperty(radice, "AppleClamshellState" as CFString,
                                                     kCFAllocatorDefault, 0)?.takeRetainedValue() as? Bool
        guard chiuso == true else { return false }
        // Coperchio chiuso con un monitor esterno attaccato: qualcuno lo sta usando, non si addormenta.
        var quanti: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &quanti) == .success else { return false }
        var schermi = [CGDirectDisplayID](repeating: 0, count: Int(quanti))
        guard CGGetOnlineDisplayList(quanti, &schermi, &quanti) == .success else { return false }
        return !schermi.prefix(Int(quanti)).contains { CGDisplayIsBuiltin($0) == 0 }
    }

    func dormiOra() {
        esegui([pmsetLettura, "sleepnow"])
    }

    /// Un processo staccato (`sleep N; pmset -a disablesleep 0`) che sopravvive all'app.
    /// Scatta solo se il file `guardiano` contiene ancora il suo gettone: quando la sessione
    /// cambia o finisce, l'app riscrive o cancella il file e il vecchio guardiano non fa niente.
    func armaGuardiano(scadenza: Date?) {
        if guardianoArmato == scadenza { return }
        guardianoArmato = nil
        try? FileManager.default.removeItem(at: fileGuardiano)
        guard let scadenza else { return }
        let gettone = String(Int(scadenza.timeIntervalSince1970))
        do {
            try FileManager.default.createDirectory(at: fileGuardiano.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try gettone.write(to: fileGuardiano, atomically: true, encoding: .utf8)
        } catch { return }
        let secondi = max(1, Int(scadenza.timeIntervalSince(adesso).rounded(.up)))
        let f = apici(fileGuardiano.path)
        let spegni = (pmsetScrittura + ["-a", "disablesleep", "0"]).map(apici).joined(separator: " ")
        let corpo = "sleep \(secondi); [ \"$(cat \(f) 2>/dev/null)\" = \(apici(gettone)) ] && \(spegni) && rm -f \(f)"
        if avviaStaccato("(\(corpo)) &") { guardianoArmato = scadenza }
    }

    /// `sh -c "( … ) &"` in una sessione nuova: la shell esterna esce subito (e la raccogliamo),
    /// quella interna passa a launchd e non muore con l'app.
    private func avviaStaccato(_ script: String) -> Bool {
        var attributi: posix_spawnattr_t?
        posix_spawnattr_init(&attributi)
        defer { posix_spawnattr_destroy(&attributi) }
        posix_spawnattr_setflags(&attributi, Int16(POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT))
        var azioni: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&azioni)
        defer { posix_spawn_file_actions_destroy(&azioni) }
        posix_spawn_file_actions_addopen(&azioni, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_addopen(&azioni, 1, "/dev/null", O_WRONLY, 0)
        posix_spawn_file_actions_addopen(&azioni, 2, "/dev/null", O_WRONLY, 0)
        func cStringhe(_ v: [String]) -> [UnsafeMutablePointer<CChar>?] { v.map { strdup($0) } + [nil] }
        let argomenti = cStringhe(["/bin/sh", "-c", script])
        let ambiente = cStringhe(["PATH=/usr/bin:/bin:/usr/sbin:/sbin"])
        defer { (argomenti + ambiente).forEach { free($0) } }
        var pid: pid_t = 0
        guard posix_spawn(&pid, "/bin/sh", &azioni, &attributi, argomenti, ambiente) == 0 else { return false }
        var stato: Int32 = 0
        waitpid(pid, &stato, 0)
        return true
    }
}

/// Il permesso per il coperchio chiuso: una riga in /etc/sudoers.d che lascia lanciare senza
/// password SOLO `pmset -a disablesleep 0` e `pmset -a disablesleep 1`. Si mette una volta,
/// con la password del Mac (finestra di sistema), e `visudo` lo controlla prima di installarlo.
enum Permesso {
    static func installa() -> (ok: Bool, errore: String) {
        let utente = NSUserName()
        guard let shell = shellInstallazione(utente: utente, file: Costanti.filePermesso) else {
            return (false, "Nome utente non previsto: \(utente)")
        }
        return comeAmministratore(shell, perché: t(
            "Insomnia chiede la password una volta sola, per tenere sveglio il Mac anche a coperchio chiuso.",
            "Insomnia asks for your password once, to keep your Mac awake with the lid closed."))
    }

    static func togli() -> (ok: Bool, errore: String) {
        comeAmministratore("rm -f \(Costanti.filePermesso)", perché: t(
            "Insomnia toglie il suo permesso per pmset.", "Insomnia is removing its pmset permission."))
    }

    /// La riga di sudoers, controllata da `visudo` prima di essere installata (0440 root:wheel).
    static func shellInstallazione(utente: String, file: String) -> String? {
        guard utente.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil else { return nil }
        let regola = "%s ALL=(root) NOPASSWD: \(Costanti.pmset) -a disablesleep 0, \(Costanti.pmset) -a disablesleep 1\\n"
        return """
            T=$(/usr/bin/mktemp) && printf '\(regola)' '\(utente)' > "$T" && /usr/sbin/visudo -cf "$T" >/dev/null \
            && /usr/bin/install -m 0440 -o root -g wheel "$T" \(apici(file)); R=$?; rm -f "$T"; exit $R
            """
    }

    static func appleScript(_ shell: String, perché: String?, amministratore: Bool = true) -> String {
        func testo(_ s: String) -> String {
            "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
        }
        var script = "do shell script \(testo(shell))"
        if let perché { script += " with prompt \(testo(perché))" }
        if amministratore { script += " with administrator privileges" }
        return script
    }

    private static func comeAmministratore(_ shell: String, perché: String) -> (ok: Bool, errore: String) {
        let (codice, uscita) = esegui(["/usr/bin/osascript", "-e", appleScript(shell, perché: perché)])
        if codice == 0 { return (true, "") }
        if uscita.contains("-128") { return (false, "Annullato") }
        return (false, uscita.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

/// Sessione e preferenze nelle preferenze dell'app (UserDefaults).
final class ArchivioDefaults: Archivio {
    private let d: UserDefaults
    init(_ d: UserDefaults = .standard) { self.d = d }

    var sessione: Sessione? {
        get { d.data(forKey: "sessione").flatMap { try? JSONDecoder().decode(Sessione.self, from: $0) } }
        set {
            if let v = newValue, let dati = try? JSONEncoder().encode(v) { d.set(dati, forKey: "sessione") }
            else { d.removeObject(forKey: "sessione") }
        }
    }

    var preferenze: Preferenze {
        get { d.data(forKey: "preferenze").flatMap { try? JSONDecoder().decode(Preferenze.self, from: $0) } ?? Preferenze() }
        set { d.set(try? JSONEncoder().encode(newValue), forKey: "preferenze") }
    }

    var coperchioNostro: Bool {
        get { d.bool(forKey: "coperchioNostro") }
        set { d.set(newValue, forKey: "coperchioNostro") }
    }
}
