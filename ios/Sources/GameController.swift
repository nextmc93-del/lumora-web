import UIKit
import WebKit

/// Il gioco a tutto schermo in una WKWebView, con download al primo avvio, aggiornamenti, pausa e salvataggio in background.
final class GameController: UIViewController, WKScriptMessageHandler, WKNavigationDelegate, UIScrollViewDelegate {
    private let updater = Updater(web: Cartelle.web), copie = Copie(Cartelle.mondi), pagina = Pagina()
    private var web: WKWebView!
    private var schermata: Scaricamento?
    private var primoAvvio = false, scaricando = false
    private var stato = "controllo in corso…"   // il gioco lo mostra (e lo traduce) nelle Opzioni
    private var conto: Timer?
    private var attesaSalvataggio: UIBackgroundTaskIdentifier = .invalid
    private var ultimaCaduta = Date.distantPast
    /// Un aggiornamento trovato entro questo tempo si installa subito; più tardi si scarica in silenzio, senza interrompere la partita.
    private static let finestra = 30.0
    private let avvio = Date()

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Colori.notte
        creaPagina()
        let n = NotificationCenter.default
        n.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.js("window.lumoraHostPause&&lumoraHostPause(true)") }
        n.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in self?.inBackground() }
        n.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            guard let s = self, s.schermata == nil else { return }
            s.js("window.lumoraHostPause&&lumoraHostPause(false)")
        }
        // la tastiera sposta la pagina: quando si chiude torna al suo posto
        n.addObserver(forName: UIResponder.keyboardDidHideNotification, object: nil, queue: .main) { [weak self] _ in self?.web.scrollView.contentOffset = .zero }

        updater.pulisci()
        let v = updater.installata()
        primoAvvio = v == 0
        if primoAvvio { apriSchermata(); scarica() } else { carica(v); cercaAggiornamento() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // il gioco disegna i comandi fino al bordo: qui resta fuori dalla tacca e dagli angoli arrotondati
        let i = view.safeAreaInsets
        web.frame = view.bounds.inset(by: UIEdgeInsets(top: 0, left: i.left, bottom: 0, right: i.right))
        schermata?.frame = view.bounds
    }

    private func creaPagina() {
        let c = WKWebViewConfiguration()
        c.setURLSchemeHandler(pagina, forURLScheme: Pagina.schema)
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        c.defaultWebpagePreferences.preferredContentMode = .mobile
        // senza "Safari" nel nome Unity non riconosce il browser
        c.applicationNameForUserAgent = "Version/\(UIDevice.current.systemVersion) Safari/604.1"
        c.userContentController.addUserScript(WKUserScript(source: Pagina.ponte, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        if let f = ProcessInfo.processInfo.environment["LUMORA_PROVA_JS"], let t = try? String(contentsOfFile: f, encoding: .utf8) {
            c.userContentController.addUserScript(WKUserScript(source: t, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        c.userContentController.add(Debole(self), name: "lumora")
        web = WKWebView(frame: view.bounds, configuration: c)
        web.isOpaque = false; web.backgroundColor = Colori.notte
        web.navigationDelegate = self
        web.allowsLinkPreview = false
        let s = web.scrollView
        s.isScrollEnabled = false; s.bounces = false; s.contentInsetAdjustmentBehavior = .never; s.backgroundColor = Colori.notte
        s.delegate = self
        view.addSubview(web)
        pagina.risposta = { [weak self] nome, q in
            guard let s = self else { return "" }
            switch nome {
            case "stato": return s.stato
            case "copie": return s.copie.elenco()
            case "leggi": return s.copie.leggi(q)
            default: return ""
            }
        }
    }
    func viewForZooming(in scrollView: UIScrollView) -> UIView? { nil }

    private func js(_ s: String) { web.evaluateJavaScript(s + ";0", completionHandler: nil) }

    private func carica(_ v: Int) {
        Registro.scrivi("avvio il gioco v\(v)")
        pagina.cartella = updater.cartella(v)
        web.load(URLRequest(url: Pagina.inizio))
    }

    // MARK: messaggi della pagina

    func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage) {
        guard let a = m.body as? [String], let nome = a.first else { return }
        switch nome {
        case "ready":
            Registro.scrivi("il gioco è al menu dopo \(Int(Date().timeIntervalSince(avvio))) s")
            web.becomeFirstResponder()
            if schermata == nil && UIApplication.shared.applicationState == .active { js("window.lumoraHostPause&&lumoraHostPause(false)") }
            if let p = ProcessInfo.processInfo.environment["LUMORA_PROVA"] { js(Pagina.prova + "(" + p + ")") }
        case "registro" where a.count > 1: Registro.scrivi(a[1])
        case "lingua" where a.count > 1: Lingua.salva(a[1])
        case "schermo" where a.count > 1: UIApplication.shared.isIdleTimerDisabled = a[1] == "1"
        case "copia" where a.count > 3: copie.scrivi(a[1], a[2], a[3])
        case "togli" where a.count > 1: copie.togli(a[1])
        case "salvato": Registro.scrivi("salvataggio " + (a.last == "1" ? "sul disco" : "non confermato")); fineBackground()
        case "grafica": Registro.scrivi("grafica persa"); ricarica()
        case "exit": esci()
        default: break
        }
    }

    /// Pulsante "Esci" del gioco: la pagina ha già salvato e spento l'audio.
    private func esci() {
        Registro.scrivi("uscita dal gioco")
        UIView.animate(withDuration: 0.25, animations: { self.view.alpha = 0 }) { _ in exit(0) }
    }

    // MARK: background

    /// Pausa e salvataggio: iOS tiene viva l'app finché la pagina conferma che il mondo è sul disco (al massimo 5 s).
    private func inBackground() {
        guard schermata == nil else { return }
        fineBackground()
        attesaSalvataggio = UIApplication.shared.beginBackgroundTask { [weak self] in self?.fineBackground() }
        let questa = attesaSalvataggio
        web.evaluateJavaScript("window.lumoraPausa162?lumoraPausa162():0") { [weak self] r, _ in
            if (r as? NSNumber)?.intValue != 1 { self?.fineBackground() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in if self?.attesaSalvataggio == questa { self?.fineBackground() } }
    }
    private func fineBackground() {
        guard attesaSalvataggio != .invalid else { return }
        UIApplication.shared.endBackgroundTask(attesaSalvataggio)
        attesaSalvataggio = .invalid
    }

    // MARK: pagina

    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler ok: @escaping (WKNavigationActionPolicy) -> Void) {
        let u = a.request.url
        if u?.scheme == Pagina.schema || u?.scheme == "about" || u?.scheme == "blob" { ok(.allow); return }
        ok(.cancel)
        if let u = u, u.scheme == "https" { UIApplication.shared.open(u) }
    }

    /// iOS chiude la pagina se usa troppa memoria.
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { Registro.scrivi("pagina chiusa da iOS"); ricarica() }

    /// La prima volta si riparte da soli, se ricapita subito lo si dice.
    private func ricarica() {
        let subito = Date().timeIntervalSince(ultimaCaduta) < 120
        ultimaCaduta = Date()
        fineBackground()
        guard schermata == nil, ProcessInfo.processInfo.environment["LUMORA_PROVA_JS"] == nil else { return }
        guard subito else { web.load(URLRequest(url: Pagina.inizio)); return }
        apriSchermata()
        schermata?.riprova = { [weak self] in self?.chiudiSchermata(); self?.web.load(URLRequest(url: Pagina.inizio)) }
        schermata?.mostra(titolo: "Lumora", info: "", avviso: Lingua.t("iOS ha chiuso il gioco perché la memoria era piena.\nI mondi sono salvati: chiudi le altre app e riprova."), colore: Colori.avviso, riprova: Lingua.t("Riprova adesso"))
    }

    // MARK: download

    private func cercaAggiornamento() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let s = self else { return }
            let e = s.updater.controlla(attesa: 6)
            DispatchQueue.main.async {
                switch e {
                case .niente: s.stato = "nessuna novità, hai l'ultima versione (v\(s.updater.installata()))"
                case .fallito: s.stato = "Aggiornamenti non raggiungibili (\(s.updater.motivo))"
                case .nuova(let v):
                    if Date().timeIntervalSince(s.avvio) < Self.finestra && UIApplication.shared.applicationState == .active {
                        s.js("window.lumoraHostPause&&lumoraHostPause(true)")
                        s.apriSchermata(); s.scarica()
                    } else {
                        DispatchQueue.global(qos: .utility).async {
                            let ok = s.updater.scarica()
                            DispatchQueue.main.async { s.stato = ok ? "scaricata la v\(v), si usa dal prossimo avvio" : "Aggiornamenti non raggiungibili (\(s.updater.motivo))" }
                        }
                    }
                }
            }
        }
    }

    private func apriSchermata() {
        guard schermata == nil else { return }
        let s = Scaricamento(frame: view.bounds)
        s.riprova = { [weak self] in self?.scarica() }
        s.salta = { [weak self] in self?.gioca() }
        view.addSubview(s)
        schermata = s
    }
    private func chiudiSchermata() { conto?.invalidate(); schermata?.removeFromSuperview(); schermata = nil }

    /// "Gioca senza aggiornare".
    private func gioca() {
        updater.annulla = true
        stato = "aggiornamento rimandato: si riprova al prossimo avvio"
        chiudiSchermata()
        js("window.lumoraHostPause&&lumoraHostPause(false)")
    }

    private var titolo: String {
        let v = updater.remota
        if primoAvvio { return v > 0 ? Lingua.t("Primo avvio: scarico Lumora v{0}", v) : Lingua.t("Primo avvio: scarico il gioco") }
        return Lingua.t("Aggiornamento di Lumora alla v{0}", v)
    }

    private func scarica() {
        guard !scaricando else { return }
        scaricando = true
        conto?.invalidate()
        updater.annulla = false
        schermata?.mostra(titolo: titolo, info: Lingua.t("Collegamento al server…"), frazione: 0)
        var t0 = Date.distantPast, b0 = 0, velocita = 0.0, avviso = ""
        updater.avanzamento = { [weak self] fatti, totale in
            DispatchQueue.main.async {
                guard let s = self, s.scaricando else { return }
                let dt = Date().timeIntervalSince(t0)
                if dt > 60 || fatti < b0 { t0 = Date(); b0 = fatti }
                else if dt >= 0.4 { let v = Double(fatti - b0) / dt; velocita = velocita <= 0 ? v : velocita * 0.7 + v * 0.3; t0 = Date(); b0 = fatti; avviso = "" }
                s.schermata?.mostra(titolo: s.titolo, info: Self.riga(fatti, totale, velocita), avviso: avviso, frazione: totale > 0 ? min(1, Double(fatti) / Double(totale)) : nil)
            }
        }
        updater.riprovo = { [weak self] n in
            DispatchQueue.main.async {
                guard let s = self, s.scaricando else { return }
                avviso = Lingua.t(n <= 2 ? "Il server risponde piano: richiedo il file…" : "La rete va a tratti: continuo da dove ero arrivato.")
                s.schermata?.mostra(titolo: s.titolo, info: "", avviso: avviso)
            }
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let s = self else { return }
            var pronto = !s.primoAvvio || s.updater.remota > 0
            if !pronto, case .nuova = s.updater.controlla(attesa: 10) { pronto = true }
            let ok = pronto && s.updater.scarica()
            DispatchQueue.main.async {
                s.scaricando = false
                guard s.schermata != nil else { return }   // nel frattempo ha scelto di giocare senza aggiornare
                if ok { s.installato() } else { s.fallito() }
            }
        }
    }

    private static func mb(_ b: Int) -> String { String(format: "%.1f MB", locale: .current, Double(b) / 1_048_576) }
    private static func riga(_ fatti: Int, _ totale: Int, _ v: Double) -> String {
        var s = totale > 0 ? Lingua.t("{0} di {1}", mb(fatti), mb(totale)) : mb(fatti)
        guard v > 1024 else { return s }
        s += "  ·  " + mb(Int(v)) + "/s"
        if totale > fatti {
            let sec = Int(Double(totale - fatti) / v)
            s += "  ·  " + (sec >= 60 ? Lingua.t("circa {0} min {1} s alla fine", sec / 60, sec % 60) : Lingua.t("circa {0} s alla fine", sec))
        }
        return s
    }

    private func installato() {
        let v = updater.installata()
        schermata?.mostra(titolo: titolo, info: Lingua.t("Download completo e verificato. Installazione…"), frazione: 1)
        stato = "nessuna novità, hai l'ultima versione (v\(v))"
        primoAvvio = false
        carica(v)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.chiudiSchermata(); self?.updater.pulisci() }
    }

    private func fallito() {
        var resta = 15
        let info = primoAvvio ? Lingua.t("Serve una connessione a internet per il primo avvio ({0}).", Lingua.t(updater.motivo)) : ""
        let avviso = primoAvvio
            ? Lingua.t("Lumora scarica il gioco una volta sola (circa 60 MB), poi si gioca anche senza rete.\nCollegati al Wi-Fi o ai dati mobili: riprovo da solo ogni 15 secondi.")
            : Lingua.t("Download non riuscito: {0}.\nI file già scaricati restano: si riprende da lì.", Lingua.t(updater.motivo))
        let mostra = { [weak self] in
            guard let s = self else { return }
            s.schermata?.mostra(titolo: s.titolo, info: info, avviso: avviso, colore: Colori.avviso, riprova: Lingua.t("Riprova adesso ({0} s)", resta), salta: s.primoAvvio ? nil : Lingua.t("Gioca senza aggiornare"))
        }
        mostra()
        conto?.invalidate()
        conto = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            resta -= 1
            if resta <= 0 { self?.scarica() } else { mostra() }
        }
    }
}

/// WKUserContentController tiene stretto chi riceve i messaggi: questo passaggio evita il ciclo.
private final class Debole: NSObject, WKScriptMessageHandler {
    weak var a: WKScriptMessageHandler?
    init(_ a: WKScriptMessageHandler) { self.a = a }
    func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage) { a?.userContentController(u, didReceive: m) }
}
