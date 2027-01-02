import UIKit

/// Schermata di download: stesso sfondo, emblema, barra e caratteri della pagina di avvio del gioco.
final class Scaricamento: UIView {
    var riprova: () -> Void = {}, salta: () -> Void = {}
    private let sfondo = UIImageView(image: immagine("load_bg")), velo = CAGradientLayer(), emblema = UIImageView(), cristallo = UIImageView(image: immagine("load_cristallo"))
    private let titolo = Scaricamento.testo(15, Colori.oro), percento = Scaricamento.testo(15, .white), info = Scaricamento.testo(14, Colori.sabbia), avviso = Scaricamento.testo(14, Colori.calmo)
    private let barra = Barra(), bRiprova = Scaricamento.bottone(), bSalta = Scaricamento.bottone()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Colori.notte
        clipsToBounds = true
        sfondo.contentMode = .scaleAspectFill
        sfondo.layer.magnificationFilter = .nearest
        emblema.image = Self.immagine("load_emblema"); emblema.contentMode = .scaleAspectFit
        velo.colors = [0.0, 0.1, 0.8].map { UIColor(red: 7 / 255, green: 10 / 255, blue: 34 / 255, alpha: $0).cgColor }
        avviso.numberOfLines = 0; avviso.textAlignment = .center
        percento.textAlignment = .right
        addSubview(sfondo); layer.addSublayer(velo); addSubview(emblema); emblema.addSubview(cristallo)
        [titolo, percento, info, avviso, barra, bRiprova, bSalta].forEach(addSubview)
        bRiprova.addAction(UIAction { [weak self] _ in self?.riprova() }, for: .touchUpInside)
        bSalta.addAction(UIAction { [weak self] _ in self?.salta() }, for: .touchUpInside)
        isAccessibilityElement = false
    }
    required init?(coder: NSCoder) { fatalError() }

    func mostra(titolo t: String, info i: String, avviso a: String = "", colore: UIColor = Colori.calmo, frazione: Double? = nil, riprova r: String? = nil, salta s: String? = nil) {
        titolo.text = t; info.text = i; avviso.text = a; avviso.textColor = colore
        if let f = frazione { barra.frazione = f; percento.text = "\(Int(f * 100))%" }
        for (b, x) in [(bRiprova, r), (bSalta, s)] { b.isHidden = x == nil; if let x = x { b.setTitle(x, for: .normal) } }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, h = bounds.height
        sfondo.frame = bounds
        CATransaction.begin(); CATransaction.setDisableActions(true); velo.frame = bounds; CATransaction.commit()
        let ew = min(w * 0.92, h * 0.46 * 1641 / 768), eh = ew * 768 / 1641
        emblema.frame = CGRect(x: (w - ew) / 2, y: h * 0.018, width: ew, height: eh)
        cristallo.frame = CGRect(x: ew * 0.5314, y: eh * 0.3672, width: ew * 0.07374, height: eh * 0.2279)
        let l = min(680, w * 0.78), x = (w - l) / 2
        var y = h - max(12, safeAreaInsets.bottom) - 20
        info.frame = CGRect(x: x, y: y, width: l, height: 18)
        y -= 16; barra.frame = CGRect(x: x, y: y, width: l, height: 12)
        y -= 22; titolo.frame = CGRect(x: x, y: y, width: l - 60, height: 20); percento.frame = CGRect(x: x + l - 60, y: y, width: 60, height: 20)
        let visibili = [bRiprova, bSalta].filter { !$0.isHidden }
        if !visibili.isEmpty {
            y -= 52
            let misure = visibili.map { max(130, $0.intrinsicContentSize.width) }
            var bx = (w - misure.reduce(0, +) - CGFloat(visibili.count - 1) * 20) / 2
            for (b, m) in zip(visibili, misure) { b.frame = CGRect(x: bx, y: y, width: m, height: 44); bx += m + 20 }
        }
        let ah = avviso.sizeThatFits(CGSize(width: l, height: 200)).height
        avviso.frame = CGRect(x: x, y: y - ah - 8, width: l, height: ah)
    }

    static func immagine(_ n: String) -> UIImage? { Bundle.main.url(forResource: n, withExtension: "webp").flatMap { UIImage(contentsOfFile: $0.path) } }

    private static let caratteri: [String] = ["load_font", "load_font_bold"].compactMap { n in
        guard let u = Bundle.main.url(forResource: n, withExtension: "ttf"), let p = CGDataProvider(url: u as CFURL), let f = CGFont(p) else { return nil }
        CTFontManagerRegisterGraphicsFont(f, nil)
        return f.postScriptName as String?
    }
    static func carattere(_ s: CGFloat, grassetto: Bool = false) -> UIFont {
        let n = grassetto ? caratteri.last : caratteri.first
        return n.flatMap { UIFont(name: $0, size: s) } ?? .monospacedSystemFont(ofSize: s, weight: grassetto ? .bold : .regular)
    }
    private static func testo(_ s: CGFloat, _ c: UIColor) -> UILabel {
        let l = UILabel(); l.font = carattere(s); l.textColor = c
        l.shadowColor = Colori.hex(0x1a0d05); l.shadowOffset = CGSize(width: 1, height: 1)
        return l
    }
    private static func bottone() -> UIButton {
        let b = UIButton(type: .custom)
        b.titleLabel?.font = carattere(16, grassetto: true); b.setTitleColor(Colori.hex(0xfff3c8), for: .normal)
        b.backgroundColor = Colori.hex(0x6f4726); b.layer.borderWidth = 2; b.layer.borderColor = Colori.hex(0xe2a93a).cgColor
        b.contentEdgeInsets = UIEdgeInsets(top: 8, left: 18, bottom: 8, right: 18); b.isHidden = true
        return b
    }

    /// Filo d'oro con una piccola gemma in testa.
    private final class Barra: UIView {
        var frazione = 0.0 { didSet { setNeedsDisplay() } }
        override init(frame: CGRect) { super.init(frame: frame); isOpaque = false; contentMode = .redraw }
        required init?(coder: NSCoder) { fatalError() }
        override func draw(_ r: CGRect) {
            let l: CGFloat = 5, d = bounds.width - 5, m = bounds.midY
            func riga(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat, _ s: CGFloat, _ c: UInt32) { Colori.hex(c).setFill(); UIRectFill(CGRect(x: a, y: t, width: b - a, height: s)) }
            riga(l - 2, d + 2, m - 3.5, 7, 0x120a08); riga(l - 1, d + 1, m - 2.5, 5, 0x9e7029); riga(l, d, m - 1.5, 3, 0x170f29)
            guard frazione > 0 else { return }
            let x = l + (d - l) * min(1, frazione)
            riga(l, x, m - 1.5, 1, 0xffe9a0); riga(l, x, m - 0.5, 1, 0xe3a22a); riga(l, x, m + 0.5, 1, 0xc07d1c)
            for (q, c) in [(CGFloat(4.5), UInt32(0x0c1c30)), (3.5, 0x5cd2f2), (1.5, 0xe8fcff)] {
                let p = UIBezierPath(); p.move(to: CGPoint(x: x - q, y: m)); p.addLine(to: CGPoint(x: x, y: m - q)); p.addLine(to: CGPoint(x: x + q, y: m)); p.addLine(to: CGPoint(x: x, y: m + q)); p.close()
                Colori.hex(c).setFill(); p.fill()
            }
        }
    }
}
