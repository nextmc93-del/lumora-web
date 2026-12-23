import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        Registro.inizia()
        application.isIdleTimerDisabled = true
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.backgroundColor = Colori.notte
        w.rootViewController = GameController()
        w.makeKeyAndVisible()
        window = w
        return true
    }
}

enum Colori {
    static let notte = hex(0x0a1030), oro = hex(0xffe8a0), sabbia = hex(0xd8cba6), calmo = hex(0xcfc6e0), avviso = hex(0xffc79a), verde = hex(0xb8f0a0)
    static func hex(_ v: UInt32) -> UIColor {
        UIColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
    }
}

/// Cartelle dell'app. Il gioco scaricato sta fuori dal backup di iCloud (si riscarica); le copie dei mondi invece ci entrano.
enum Cartelle {
    static let base: URL = {
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
    static let web: URL = {
        var u = base.appendingPathComponent("web", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        try? u.setResourceValues(v)
        return u
    }()
    static let mondi = base.appendingPathComponent("salvataggi162", isDirectory: true)
    static let documenti = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
}

/// Registro leggibile dall'app File (Sul mio iPhone > Lumora): quello dell'avvio in corso e quello di prima.
enum Registro {
    private static let coda = DispatchQueue(label: "lumora.registro")
    private static var file: FileHandle?
    private static var scritti = 0
    private static let ora: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"; f.locale = Locale(identifier: "en_US_POSIX"); return f }()

    static func inizia() {
        let f = FileManager.default, u = Cartelle.documenti.appendingPathComponent("registro.txt"), prima = Cartelle.documenti.appendingPathComponent("registro_prima.txt")
        try? f.removeItem(at: prima)
        try? f.moveItem(at: u, to: prima)
        f.createFile(atPath: u.path, contents: nil)
        file = try? FileHandle(forWritingTo: u)
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        scrivi("Lumora per iOS, app \(v), \(UIDevice.current.model) iOS \(UIDevice.current.systemVersion)")
    }
    static func scrivi(_ s: String) {
        NSLog("LUMORA %@", s)
        let adesso = Date()
        coda.async {
            guard scritti < 1_000_000, let d = (ora.string(from: adesso) + " " + s + "\n").data(using: .utf8) else { return }
            scritti += d.count
            try? file?.write(contentsOf: d)
        }
    }
}
