import Foundation

/// Scritte dell'app nella lingua scelta nel gioco (la pagina la comunica con LumoraApp.lingua). La chiave è il testo italiano.
enum Lingua {
    private static let codici = ["it", "en", "fr", "es"]
    private static var l: Int = {
        let s = UserDefaults.standard.string(forKey: "lingua") ?? String((Locale.preferredLanguages.first ?? "it").prefix(2))
        return codici.firstIndex(of: s) ?? 0
    }()
    static func salva(_ c: String) {
        guard let i = codici.firstIndex(of: c) else { return }
        l = i; UserDefaults.standard.set(c, forKey: "lingua")
    }
    static func t(_ it: String, _ a: CustomStringConvertible...) -> String {
        var r = l == 0 ? it : (v[it]?[l - 1] ?? it)
        for (i, x) in a.enumerated() { r = r.replacingOccurrences(of: "{\(i)}", with: x.description) }
        return r
    }
    private static let v: [String: [String]] = [
        "Lumora aggiornato alla v{0}":
            ["Lumora updated to v{0}",
             "Lumora mis à jour en v{0}",
             "Lumora actualizado a la v{0}"],
        "Scaricata Lumora v{0}: si gioca dal prossimo avvio dell'app.":
            ["Lumora v{0} downloaded: it will be used the next time you open the app.",
             "Lumora v{0} téléchargé\u{00a0}: il sera utilisé au prochain démarrage de l'appli.",
             "Lumora v{0} descargado: se usará la próxima vez que abras la app."],
        "Riprova adesso":
            ["Try again now",
             "Réessayer",
             "Reintentar ahora"],
        "Riprova adesso ({0} s)":
            ["Try again now ({0} s)",
             "Réessayer ({0} s)",
             "Reintentar ahora ({0} s)"],
        "Gioca senza aggiornare":
            ["Play without updating",
             "Jouer sans mettre à jour",
             "Jugar sin actualizar"],
        "Esci":
            ["Quit",
             "Quitter",
             "Salir"],
        "Primo avvio: scarico il gioco":
            ["First launch: downloading the game",
             "Premier démarrage\u{00a0}: téléchargement du jeu",
             "Primer inicio: descargando el juego"],
        "Primo avvio: scarico Lumora v{0}":
            ["First launch: downloading Lumora v{0}",
             "Premier démarrage\u{00a0}: téléchargement de Lumora v{0}",
             "Primer inicio: descargando Lumora v{0}"],
        "Aggiornamento di Lumora alla v{0}":
            ["Updating Lumora to v{0}",
             "Mise à jour de Lumora vers la v{0}",
             "Actualizando Lumora a la v{0}"],
        "Collegamento al server…":
            ["Connecting to the server…",
             "Connexion au serveur…",
             "Conectando con el servidor…"],
        "Il server risponde piano: richiedo il file…":
            ["The server is slow to answer: asking for the file again…",
             "Le serveur répond lentement\u{00a0}: nouvelle demande du fichier…",
             "El servidor responde despacio: vuelvo a pedir el archivo…"],
        "La rete va a tratti: continuo da dove ero arrivato.":
            ["The network is patchy: carrying on from where it stopped.",
             "Le réseau est instable\u{00a0}: reprise là où c'était arrêté.",
             "La red va a ratos: continúo donde se quedó."],
        "il gioco nuovo chiede un'app più recente":
            ["the new game needs a newer app",
             "le nouveau jeu demande une appli plus récente",
             "el juego nuevo necesita una app más reciente"],
        "il server non ha una versione da scaricare":
            ["the server has no version to download",
             "le serveur n'a aucune version à télécharger",
             "el servidor no tiene ninguna versión para descargar"],
        "{0} di {1}":
            ["{0} of {1}",
             "{0} sur {1}",
             "{0} de {1}"],
        "circa {0} min {1} s alla fine":
            ["about {0} min {1} s left",
             "encore {0} min {1} s environ",
             "quedan unos {0} min {1} s"],
        "circa {0} s alla fine":
            ["about {0} s left",
             "encore {0} s environ",
             "quedan unos {0} s"],
        "Serve una connessione a internet per il primo avvio ({0}).":
            ["An internet connection is needed for the first launch ({0}).",
             "Une connexion internet est nécessaire au premier démarrage ({0}).",
             "Se necesita conexión a internet para el primer inicio ({0})."],
        "Non riesco a scaricare il gioco: {0}.":
            ["The game could not be downloaded: {0}.",
             "Impossible de télécharger le jeu\u{00a0}: {0}.",
             "No se puede descargar el juego: {0}."],
        "Lumora scarica il gioco una volta sola (circa 60 MB), poi si gioca anche senza rete.\nCollegati al Wi-Fi o ai dati mobili: riprovo da solo ogni 15 secondi.":
            ["Lumora downloads the game only once (about 60 MB), then you can play offline too.\nConnect to Wi-Fi or mobile data: it tries again every 15 seconds.",
             "Lumora télécharge le jeu une seule fois (environ 60 Mo), puis tu peux jouer même hors ligne.\nConnecte-toi au Wi-Fi ou aux données mobiles\u{00a0}: nouvel essai toutes les 15 secondes.",
             "Lumora descarga el juego una sola vez (unos 60 MB); después se juega también sin conexión.\nConéctate al Wi-Fi o a los datos móviles: se reintenta cada 15 segundos."],
        "Download non riuscito: {0}.\nI file già scaricati restano: si riprende da lì.":
            ["Download failed: {0}.\nFiles already downloaded are kept: it resumes from there.",
             "Échec du téléchargement\u{00a0}: {0}.\nLes fichiers déjà téléchargés sont conservés\u{00a0}: on reprendra de là.",
             "La descarga ha fallado: {0}.\nLos archivos ya descargados se conservan: se retomará desde ahí."],
        "Download completo e verificato. Installazione…":
            ["Download complete and verified. Installing…",
             "Téléchargement terminé et vérifié. Installation…",
             "Descarga completa y verificada. Instalando…"],
        "Riavvio di Lumora sulla v{0}…":
            ["Restarting Lumora on v{0}…",
             "Redémarrage de Lumora en v{0}…",
             "Reiniciando Lumora con la v{0}…"],
        "nessuna connessione a internet":
            ["no internet connection",
             "pas de connexion internet",
             "sin conexión a internet"],
        "il server non risponde (tempo scaduto)":
            ["the server is not responding (timed out)",
             "le serveur ne répond pas (délai dépassé)",
             "el servidor no responde (tiempo agotado)"],
        "HTTP 404: il server degli aggiornamenti non trova i file (repository privato o spostato)":
            ["HTTP 404: the update server cannot find the files (repository private or moved)",
             "HTTP 404\u{00a0}: le serveur de mises à jour ne trouve pas les fichiers (dépôt privé ou déplacé)",
             "HTTP 404: el servidor de actualizaciones no encuentra los archivos (repositorio privado o movido)"],
        "connessione sicura non riuscita":
            ["secure connection failed",
             "échec de la connexion sécurisée",
             "ha fallado la conexión segura"],
        "risposta del server non valida":
            ["invalid server response",
             "réponse du serveur invalide",
             "respuesta del servidor no válida"],
        "file scaricato rovinato (impronta diversa)":
            ["downloaded file is damaged (checksum mismatch)",
             "fichier téléchargé abîmé (empreinte différente)",
             "archivo descargado dañado (huella distinta)"],
        "annullato":
            ["cancelled",
             "annulé",
             "cancelado"],
        "la rete si è interrotta":
            ["the network was interrupted",
             "le réseau a été interrompu",
             "la red se ha interrumpido"],
        "iOS ha chiuso il gioco perché la memoria era piena.\nI mondi sono salvati: chiudi le altre app e riprova.":
            ["iOS closed the game because memory was full.\nYour worlds are saved: close other apps and try again.",
             "iOS a fermé le jeu car la mémoire était pleine.\nTes mondes sont sauvegardés\u{00a0}: ferme les autres applis et réessaie.",
             "iOS ha cerrado el juego porque la memoria estaba llena.\nTus mundos están guardados: cierra otras apps y vuelve a intentarlo."],
    ]
}
