import WebKit

/// Serve alla pagina i file del gioco dall'indirizzo lumora://gioco/ e le risposte immediate dell'app (lumora://gioco/__app/...).
final class Pagina: NSObject, WKURLSchemeHandler {
    static let schema = "lumora", inizio = URL(string: "lumora://gioco/index.html")!
    var cartella: URL?
    /// Risponde alle richieste sincrone di LumoraApp (nome, argomento).
    var risposta: (String, String) -> String = { _, _ in "" }
    private var vivi = Set<ObjectIdentifier>()   // solo thread principale
    private let coda = DispatchQueue(label: "lumora.file", qos: .userInitiated, attributes: .concurrent)

    func webView(_ w: WKWebView, start t: WKURLSchemeTask) {
        guard let u = t.request.url else { return }
        let p = String(u.path.dropFirst())
        if p.hasPrefix("__app/") {
            let q = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "q" }?.value ?? ""
            let d = Data(risposta(String(p.dropFirst(6)), q).utf8)
            t.didReceive(Self.testata(u, 200, "text/plain; charset=utf-8", d.count)); t.didReceive(d); t.didFinish()
            return
        }
        let id = ObjectIdentifier(t)
        vivi.insert(id)
        let f = cartella.flatMap { Updater.sicuro(p) ? $0.appendingPathComponent(p) : nil }
        coda.async { [weak self] in
            func consegna(_ f: @escaping () -> Void) -> Bool {
                DispatchQueue.main.sync { guard let s = self, s.vivi.contains(id) else { return false }; f(); return true }
            }
            guard let f = f, let h = try? FileHandle(forReadingFrom: f) else {
                _ = consegna { t.didReceive(Self.testata(u, 404, "text/plain", 0)); t.didFinish(); self?.vivi.remove(id) }
                return
            }
            defer { try? h.close() }
            let testa = (try? h.read(upToCount: 4)) ?? Data()
            try? h.seek(toOffset: 0)
            guard consegna({ t.didReceive(Self.testata(u, 200, Self.tipo(p, testa), Updater.dimensione(f))) }) else { return }
            var avanti = true
            while avanti {
                avanti = autoreleasepool {
                    guard let d = try? h.read(upToCount: 1 << 20), !d.isEmpty else { return false }
                    return consegna { t.didReceive(d) }
                }
            }
            _ = consegna { t.didFinish(); self?.vivi.remove(id) }
        }
    }

    func webView(_ w: WKWebView, stop t: WKURLSchemeTask) { vivi.remove(ObjectIdentifier(t)) }

    private static func testata(_ u: URL, _ codice: Int, _ tipo: String, _ n: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: u, statusCode: codice, httpVersion: "HTTP/1.1", headerFields: [
            "Content-Type": tipo, "Content-Length": String(n), "Access-Control-Allow-Origin": "*", "Cache-Control": "no-store"])!
    }

    private static func tipo(_ p: String, _ testa: Data) -> String {
        if testa == Data([0, 0x61, 0x73, 0x6d]) { return "application/wasm" }
        switch (p as NSString).pathExtension {
        case "html": return "text/html; charset=utf-8"
        case "js": return "application/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json": return "application/json; charset=utf-8"
        case "png": return "image/png"
        case "webp": return "image/webp"
        case "jpg": return "image/jpeg"
        case "ico": return "image/x-icon"
        case "ttf": return "font/ttf"
        default: return "application/octet-stream"
        }
    }

    /// La stessa interfaccia LumoraApp dell'app Android. Quello che chiede una risposta passa da una richiesta sincrona.
    static let ponte = """
    (() => {
      const manda = (n, ...a) => { try { webkit.messageHandlers.lumora.postMessage([n, ...a.map(String)]); } catch (e) { } };
      const chiedi = (n, q) => { const x = new XMLHttpRequest(); x.open('GET', '/__app/' + n + '?q=' + encodeURIComponent(q || ''), false); x.send(); return x.responseText; };
      window.LumoraApp = {
        ready: () => manda('ready'), exit: () => manda('exit'), quit: () => manda('exit'),
        updateStatus: () => chiedi('stato'), salvato162: ok => manda('salvato', ok ? 1 : 0),
        copia162: (nome, numero, testo) => { manda('copia', nome, numero, testo); return true; },
        copie162: () => chiedi('copie'), leggiCopia162: nome => chiedi('leggi', nome), togliCopia162: nome => manda('togli', nome),
        schermo169: acceso => manda('schermo', acceso ? 1 : 0), lingua: c => manda('lingua', c)
      };
      // registro dell'app: errori, avvisi e i messaggi LUMORA del gioco
      ['log', 'warn', 'error'].forEach(k => { const v = console[k].bind(console); console[k] = (...a) => { v(...a); const s = a.map(x => x && x.stack ? x + ' ' + x.stack : String(x)).join(' '); if (k !== 'log' || s.includes('LUMORA')) manda('registro', k + ': ' + s.slice(0, 1500)); }; });
      addEventListener('error', e => manda('registro', 'errore: ' + e.message + ' ' + e.filename + ':' + e.lineno));
      addEventListener('unhandledrejection', e => manda('registro', 'promessa: ' + (e.reason && e.reason.stack || e.reason)));
      // iOS a volte toglie la scheda grafica alla pagina (memoria, app a lungo in background): il gioco non può continuare e va ricaricato
      addEventListener('webglcontextlost', e => { if (e.target && e.target.id === 'unity-canvas') manda('grafica'); }, true);
      // la pagina si mette in pausa quando perde il fuoco: qui la pausa la decide l'app (chiamate, tendina, cambio app), perché una
      // WKWebView perde il fuoco anche da sola, all'avvio o con la tastiera, e il gioco resterebbe fermo sullo schermo vuoto
      addEventListener('blur', e => { if (e.target === window) e.stopImmediatePropagation(); }, true);
      // la pagina toglie la selezione a tutto: su iOS così nei campi di testo non si riesce a scrivere
      const st = document.createElement('style'); st.textContent = 'input,textarea{-webkit-user-select:text!important;user-select:text!important}';
      document.documentElement.appendChild(st);
    })();
    """

    /// Prove automatiche nel simulatore (LUMORA_PROVA = [[secondi, x, y, durata ms], ...], x e y da 0 a 1): tocca lo schermo del gioco
    /// e ogni 10 secondi scrive nel registro come sta la pagina.
    static let prova = """
    (passi => {
      const c = document.querySelector('#unity-canvas'); let giri = 0, id = 100;
      const conta = () => { giri++; requestAnimationFrame(conta); }; conta();
      const stato = () => requestAnimationFrame(() => {
        const q = document.createElement('canvas'); q.width = q.height = 4; const x = q.getContext('2d'); let colore = '';
        try { x.drawImage(c, 0, 0, 4, 4); colore = Array.from(x.getImageData(1, 1, 2, 2).data).join(' '); } catch (e) { colore = e; }
        const g = c.getContext('webgl2');
        console.log('LUMORA stato: fuoco ' + document.hasFocus() + ', nascosta ' + document.hidden + ', fermo ' + window.lumoraLoopStopped + ', persa ' + (g && g.isContextLost()) + ', errore ' + (g && g.getError()) + ', fotogrammi ' + giri + ', disegno ' + c.width + 'x' + c.height + ' su ' + innerWidth + 'x' + innerHeight + 'x' + devicePixelRatio + ', colori ' + colore + ', sicura ' + isSecureContext + ', rtc ' + typeof RTCPeerConnection);
      });
      setInterval(stato, 10000); setTimeout(stato, 1000);
      const tocca = (tipo, x, y, n) => { const t = new Touch({ identifier: n, target: c, clientX: x * innerWidth, clientY: y * innerHeight, pageX: x * innerWidth, pageY: y * innerHeight });
        const giu = tipo === 'touchend' ? [] : [t]; c.dispatchEvent(new TouchEvent(tipo, { bubbles: true, cancelable: true, touches: giu, targetTouches: giu, changedTouches: [t] })); };
      passi.forEach(([s, x, y, d]) => setTimeout(() => { const n = id++; tocca('touchstart', x, y, n); setTimeout(() => tocca('touchend', x, y, n), d || 120); }, s * 1000));
    })
    """
}
