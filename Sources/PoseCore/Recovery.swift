import Foundation

struct Remedy {
    let text: String
    let retry: Bool

    init(_ error: Error) {
        let detail = error.localizedDescription
        switch error {
        case let e as URLError:
            switch e.code {
            case .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed:
                text = "Controlla la rete e l’indirizzo della sorgente. Puoi continuare a usare la libreria offline."
                retry = true
            case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate:
                text = "Connessione non verificata. Controlla data e ora, poi chiedi al gestore di verificare il certificato."
                retry = false
            default:
                text = detail + " Verifica l’indirizzo o scegli un’altra sorgente."
                retry = false
            }
        case FeedError.mismatch:
            text = detail + " Aggiorna la sorgente o scegli un’altra versione. La copia precedente è intatta."
            retry = false
        case FeedError.network:
            text = detail + " Controlla che l’indirizzo sia pubblico e ancora valido."
            retry = true
        case FeedError.invalid, FeedError.limit, InspectionError.duplicate:
            text = detail
            retry = false
        case InspectionError.space, InspectionError.write, CocoaError.fileWriteOutOfSpace:
            text = "Spazio insufficiente o scrittura non riuscita. Libera spazio per il download e la copia locale, poi riprova."
            retry = true
        case InspectionError.tooLarge:
            text = "La IPA supera i limiti. Scegli un archivio fino a 4 GiB con massimo 60.000 voci."
            retry = false
        case is InspectionError:
            text = detail + " Seleziona un’altra copia dell’originale da File."
            retry = false
        case CocoaError.fileReadNoPermission, CocoaError.fileNoSuchFile, CocoaError.fileReadNoSuchFile:
            text = "Scarica il file sul dispositivo nell’app File e selezionalo di nuovo."
            retry = false
        default:
            text = detail + " Verifica che il file sia disponibile e completo."
            retry = true
        }
    }
}

struct RenewalRequest: Codable, Identifiable, Hashable {
    let id: String
    let created: Int

    static func write(_ requests: [Self], to file: URL) throws {
        let data = try JSONEncoder().encode(requests)
        try data.write(to: file, options: .atomic)
    }
}
