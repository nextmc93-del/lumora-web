import Compression
import CryptoKit
import Foundation

/// Scarica la build web del gioco dal repository e la tiene aggiornata (come WebUpdater su Android).
/// version.json elenca file, dimensioni e impronte SHA-256. Ogni versione si scarica in web/tmp_<N>, con ripresa; solo quando è
/// completa e verificata diventa web/v<N> e current.txt la indica: non si usa mai una build a metà.
final class Updater {
    enum Esito { case niente, nuova(Int), fallito }
    struct Errore: Error { let motivo: String; var definitivo = false }

    static let repository = "https://raw.githubusercontent.com/nextmc93-del/lumora-web/main/"
    private static let attese: [Double] = [0.5, 1, 2, 3, 5, 8, 8, 8, 8]
    private static let tempi: [Double] = [12, 18, 30, 45]

    private struct Versione: Decodable {
        let version: Int, files: [String], shellFiles: [String]?, sizes: [String: Int]?, sha256: [String: String]?
    }

    let web: URL, base: String
    private(set) var remota = 0
    private(set) var motivo = ""
    private var pronta: Versione?
    private var scarico: Scarico?
    private let blocco = NSLock()
    private var _annulla = false
    var annulla: Bool {
        get { blocco.lock(); defer { blocco.unlock() }; return _annulla }
        set { blocco.lock(); _annulla = newValue; let s = scarico; blocco.unlock(); if newValue { s?.ferma() } }
    }
    /// Chiamati dal thread che scarica: byte fatti e totali; numero del tentativo dopo un'interruzione.
    var avanzamento: ((Int, Int) -> Void)?
    var riprovo: ((Int) -> Void)?

    init(web: URL, base: String = Updater.repository) { self.web = web; self.base = base }

    // MARK: versione installata

    private var corrente: URL { web.appendingPathComponent("current.txt") }
    func cartella(_ v: Int) -> URL { web.appendingPathComponent("v\(v)", isDirectory: true) }

    /// Versione scaricata e completa (0 se nessuna).
    func installata() -> Int {
        guard let s = try? String(contentsOf: corrente, encoding: .utf8), let v = Int(s.trimmingCharacters(in: .whitespacesAndNewlines)),
              Self.completa(cartella(v)) else { return 0 }
        return v
    }

    private static func completa(_ dir: URL) -> Bool {
        guard let s = try? String(contentsOf: dir.appendingPathComponent("files.txt"), encoding: .utf8) else { return false }
        let righe = s.split(separator: "\n")
        return !righe.isEmpty && righe.allSatisfy { r in
            guard let i = r.lastIndex(of: " "), let n = Int(r[r.index(after: i)...]), n > 0 else { return false }
            return dimensione(dir.appendingPathComponent(String(r[..<i]))) == n
        }
    }

    /// Toglie le versioni vecchie; resta il download a metà della versione più recente, che riprende da dove era arrivato.
    func pulisci() {
        let tieni = installata()
        let nomi = (try? FileManager.default.contentsOfDirectory(atPath: web.path)) ?? []
        let ultima = nomi.compactMap { $0.hasPrefix("tmp_") ? Int($0.dropFirst(4)) : nil }.max() ?? -1
        for n in nomi where n != "current.txt" && n != "v\(tieni)" && !(n == "tmp_\(ultima)" && ultima > tieni) {
            try? FileManager.default.removeItem(at: web.appendingPathComponent(n))
        }
    }

    // MARK: controllo e download (da chiamare fuori dal thread principale)

    func controlla(attesa: Double) -> Esito {
        do {
            var dati = Data()
            _ = try richiesta(URL(string: base + "version.json?t=\(Int(Date().timeIntervalSince1970 * 1000))")!, da: 0, attesa: attesa) { dati.append($0) }
            guard let v = try? JSONDecoder().decode(Versione.self, from: dati) else { throw Errore(motivo: "risposta del server non valida") }
            remota = v.version
            if v.version <= installata() { return .niente }
            pronta = v
            return .nuova(v.version)
        } catch { motivo = Self.motivo(error); Registro.scrivi("controllo aggiornamenti: \(motivo)"); return .fallito }
    }

    /// Scarica la versione letta da controlla(). Vero se è completa, verificata e in uso dal prossimo caricamento.
    func scarica() -> Bool {
        guard let v = pronta else { return false }
        do {
            let tutti = v.files + (v.shellFiles ?? [])
            for f in tutti where !Self.sicuro(f) { throw Errore(motivo: "risposta del server non valida", definitivo: true) }
            for f in v.files where !f.hasPrefix("Build/") { throw Errore(motivo: "risposta del server non valida: \(f)", definitivo: true) }
            let totale = tutti.reduce(0) { $0 + (v.sizes?[$1] ?? 0) }
            let tmp = web.appendingPathComponent("tmp_\(v.version)", isDirectory: true)
            var prima = 0, elenco = ""
            for f in tutti {
                let out = tmp.appendingPathComponent(f)
                try FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
                prima += try scaricaFile(f, versione: v.version, in: out, attesi: v.sizes?[f] ?? 0, impronta: v.sha256?[f], prima: prima, totale: totale)
            }
            // il wasm si scompatta qui una volta sola: la pagina lo compila mentre lo legge, senza tenerne due copie in memoria
            for f in tutti {
                let out = tmp.appendingPathComponent(f)
                if f.hasSuffix(".wasm.unityweb") { Self.scompattaWasm(out) }
                elenco += "\(f) \(Self.dimensione(out))\n"
            }
            try Data(elenco.utf8).write(to: tmp.appendingPathComponent("files.txt"), options: .atomic)
            guard Self.completa(tmp) else { throw Errore(motivo: "file scaricato rovinato (impronta diversa)") }
            let dir = cartella(v.version)
            try? FileManager.default.removeItem(at: dir)
            try FileManager.default.moveItem(at: tmp, to: dir)
            try Data(String(v.version).utf8).write(to: corrente, options: .atomic)
            pronta = nil
            Registro.scrivi("scaricata la versione \(v.version)")
            return true
        } catch { motivo = Self.motivo(error); Registro.scrivi("download non riuscito: \(motivo)"); return false }
    }

    private func scaricaFile(_ nome: String, versione: Int, in out: URL, attesi: Int, impronta: String?, prima: Int, totale: Int) throws -> Int {
        let url = URL(string: base + nome + "?v=\(versione)")!
        var tentativo = 0, partenza = -1
        while true {
            if annulla { throw Errore(motivo: "annullato", definitivo: true) }
            var fatti = max(0, Self.dimensione(out))
            if attesi > 0 && fatti > attesi { try? FileManager.default.removeItem(at: out); fatti = 0 }
            if partenza >= 0 && fatti - partenza >= 524_288 { tentativo = 0 }   // la rete c'è: i tentativi si ricontano
            partenza = fatti
            do {
                if !(attesi > 0 && fatti == attesi) {
                    if fatti == 0 { FileManager.default.createFile(atPath: out.path, contents: nil) }
                    let h = try FileHandle(forWritingTo: out)
                    defer { try? h.close() }
                    try h.seekToEnd()
                    var ultimo = Date.distantPast
                    let codice = try richiesta(url, da: fatti, attesa: Self.tempi[min(tentativo, Self.tempi.count - 1)], daCapo: { try h.truncate(atOffset: 0); fatti = 0 }) { [weak self] d in
                        try h.write(contentsOf: d); fatti += d.count
                        if Date().timeIntervalSince(ultimo) > 0.1 { ultimo = Date(); self?.avanzamento?(prima + fatti, totale) }
                    }
                    if codice == 416 { throw Errore(motivo: "file scaricato rovinato (impronta diversa)") }
                }
                if attesi > 0 && fatti < attesi { throw Errore(motivo: "la rete si è interrotta") }
                let buona = try impronta.map { try Self.sha(out) == $0.lowercased() } ?? true
                if (attesi > 0 && fatti != attesi) || !buona {
                    throw Errore(motivo: "file scaricato rovinato (impronta diversa)")
                }
                avanzamento?(prima + fatti, totale)
                return fatti
            } catch {
                let e = error as? Errore
                if annulla { throw Errore(motivo: "annullato", definitivo: true) }
                if e?.definitivo == true || tentativo >= Self.attese.count { throw error }
                if e?.motivo.hasPrefix("file scaricato rovinato") == true { try? FileManager.default.removeItem(at: out) }
                Registro.scrivi("riprovo \(nome): \(Self.motivo(error))")
                riprovo?(tentativo + 1)
                Thread.sleep(forTimeInterval: Self.attese[tentativo])
                tentativo += 1
            }
        }
    }

    // MARK: rete

    /// Richiesta sincrona che consegna i byte man mano. Ritorna 200, 206 o 416; gli altri codici sono errori.
    private func richiesta(_ url: URL, da: Int, attesa: Double, daCapo: () throws -> Void = {}, dati: @escaping (Data) throws -> Void) throws -> Int {
        var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: attesa)
        r.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        if da > 0 { r.setValue("bytes=\(da)-", forHTTPHeaderField: "Range") }
        return try withoutActuallyEscaping(daCapo) { capo in
            let s = Scarico(da: da, daCapo: capo, dati: dati)
            blocco.lock(); scarico = s; blocco.unlock()
            defer { blocco.lock(); scarico = nil; blocco.unlock() }
            return try s.esegui(r)
        }
    }

    private final class Scarico: NSObject, URLSessionDataDelegate {
        private let da: Int, daCapo: () throws -> Void, dati: (Data) throws -> Void
        private let fine = DispatchSemaphore(value: 0)
        private var codice = 0, errore: Error?, task: URLSessionDataTask?
        init(da: Int, daCapo: @escaping () throws -> Void, dati: @escaping (Data) throws -> Void) { self.da = da; self.daCapo = daCapo; self.dati = dati }
        func ferma() { task?.cancel() }
        func esegui(_ r: URLRequest) throws -> Int {
            let s = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: nil)
            task = s.dataTask(with: r); task?.resume()
            fine.wait()
            s.finishTasksAndInvalidate()
            if let e = errore { throw e }
            return codice
        }
        func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive r: URLResponse, completionHandler ok: @escaping (URLSession.ResponseDisposition) -> Void) {
            codice = (r as? HTTPURLResponse)?.statusCode ?? 0
            do {
                switch codice {
                case 200: if da > 0 { try daCapo() }
                case 206: break
                case 416: ok(.cancel); return
                case 404: throw Errore(motivo: "HTTP 404: il server degli aggiornamenti non trova i file (repository privato o spostato)", definitivo: true)
                default: throw Errore(motivo: "HTTP \(codice)")
                }
                ok(.allow)
            } catch { errore = error; ok(.cancel) }
        }
        func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive d: Data) {
            guard errore == nil else { return }
            do { try dati(d) } catch { errore = error; dataTask.cancel() }
        }
        func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError e: Error?) {
            if errore == nil && codice != 416 { errore = e }
            fine.signal()
        }
    }

    // MARK: file

    /// Percorso relativo dentro la cartella dell'app: niente "..", niente assoluti, solo caratteri semplici.
    static func sicuro(_ f: String) -> Bool {
        !f.isEmpty && f.utf8.count <= 120 && !f.contains("..") && !f.contains("//") && !f.hasPrefix("/") && !f.hasSuffix("/") && f != "files.txt"
            && f.utf8.allSatisfy { (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || [45, 46, 47, 95].contains($0) }
    }
    static func dimensione(_ u: URL) -> Int {
        ((try? FileManager.default.attributesOfItem(atPath: u.path))?[.size] as? NSNumber)?.intValue ?? -1
    }
    private static func sha(_ u: URL) throws -> String {
        let h = try FileHandle(forReadingFrom: u); defer { try? h.close() }
        var s = SHA256()
        while try autoreleasepool(invoking: { guard let d = try h.read(upToCount: 1 << 20), !d.isEmpty else { return false }; s.update(data: d); return true }) {}
        return s.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Se non riesce resta il file compresso, che la pagina sa scompattare da sé.
    private static func scompattaWasm(_ u: URL) {
        let t = URL(fileURLWithPath: u.path + ".tmp")
        do {
            let i = try FileHandle(forReadingFrom: u); defer { try? i.close() }
            FileManager.default.createFile(atPath: t.path, contents: nil)
            let o = try FileHandle(forWritingTo: t)
            let filtro = try OutputFilter(.decompress, using: .brotli) { if let d = $0 { try o.write(contentsOf: d) } }
            while try autoreleasepool(invoking: { guard let d = try i.read(upToCount: 1 << 18), !d.isEmpty else { return false }; try filtro.write(d); return true }) {}
            try filtro.finalize()
            try o.close()
            let r = try FileHandle(forReadingFrom: t); defer { try? r.close() }
            guard try r.read(upToCount: 4) == Data([0, 0x61, 0x73, 0x6d]) else { throw Errore(motivo: "non è wasm") }
            _ = try FileManager.default.replaceItemAt(u, withItemAt: t)
            Registro.scrivi("wasm scompattato: \(dimensione(u)) byte")
        } catch { try? FileManager.default.removeItem(at: t); Registro.scrivi("wasm lasciato compresso: \(error)") }
    }

    private static func motivo(_ e: Error) -> String {
        if let x = e as? Errore { return x.motivo }
        guard let u = e as? URLError else { return e.localizedDescription }
        switch u.code {
        case .notConnectedToInternet, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff: return "nessuna connessione a internet"
        case .timedOut: return "il server non risponde (tempo scaduto)"
        case .networkConnectionLost: return "la rete si è interrotta"
        case .cancelled: return "annullato"
        case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateNotYetValid, .serverCertificateHasUnknownRoot: return "connessione sicura non riuscita"
        default: return u.localizedDescription
        }
    }
}
