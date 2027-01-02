import Foundation

/// Copia di sicurezza dei mondi nei file dell'app, accanto a quella che la pagina tiene in IndexedDB (come Copie162 su Android).
/// Ogni mondo è "mondi__nome.json" più "mondi__nome.json.n" con il numero del salvataggio: all'avvio il gioco confronta i numeri
/// e riprende questa copia solo se è più avanti.
final class Copie {
    private let dir: URL
    private let blocco = NSLock()
    init(_ dir: URL) { self.dir = dir }

    /// Solo "mondi/x.json" e "mondi_multi/x.json": niente altri percorsi.
    static func nomeBuono(_ n: String) -> Bool {
        n.count < 200 && !n.contains("..") && !n.contains("\\") && !n.contains("\0")
            && (n.hasPrefix("mondi/") || n.hasPrefix("mondi_multi/")) && n.hasSuffix(".json") && n.filter { $0 == "/" }.count == 1
    }
    private func file(_ n: String) -> URL { dir.appendingPathComponent(n.replacingOccurrences(of: "/", with: "__")) }

    @discardableResult
    func scrivi(_ nome: String, _ numero: String, _ testo: String) -> Bool {
        guard Self.nomeBuono(nome), testo.utf8.count >= 2, let n = Int64(numero), n > 0 else { return false }
        blocco.lock(); defer { blocco.unlock() }
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let f = file(nome)
            try Data(testo.utf8).write(to: f, options: .atomic)
            try Data(String(n).utf8).write(to: URL(fileURLWithPath: f.path + ".n"), options: .atomic)
            return true
        } catch { Registro.scrivi("copia del mondo non riuscita: \(error)"); return false }
    }

    /// Una riga per mondo: nome, tabulazione, numero.
    func elenco() -> String {
        blocco.lock(); defer { blocco.unlock() }
        let l = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return l.sorted().compactMap { q -> String? in
            guard q.hasSuffix(".json"), let r = q.range(of: "__"), r.lowerBound != q.startIndex else { return nil }
            let nome = q[..<r.lowerBound] + "/" + q[r.upperBound...]
            guard Self.nomeBuono(String(nome)),
                  let s = try? String(contentsOf: dir.appendingPathComponent(q + ".n"), encoding: .utf8),
                  let n = Int64(s.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
            return "\(nome)\t\(n)"
        }.joined(separator: "\n")
    }

    func leggi(_ nome: String) -> String {
        guard Self.nomeBuono(nome) else { return "" }
        blocco.lock(); defer { blocco.unlock() }
        return (try? String(contentsOf: file(nome), encoding: .utf8)) ?? ""
    }

    func togli(_ nome: String) {
        guard Self.nomeBuono(nome) else { return }
        blocco.lock(); defer { blocco.unlock() }
        let f = file(nome)
        try? FileManager.default.removeItem(at: f)
        try? FileManager.default.removeItem(atPath: f.path + ".n")
    }
}
