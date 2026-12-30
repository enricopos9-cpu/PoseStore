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

    static let storeID = "io.github.enricopos9.posestore"

    static func read(from file: URL) throws -> [Self] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= 65536 else { throw InspectionError.tooLarge }
        let rows = try JSONDecoder().decode([Self].self, from: Data(contentsOf: file))
        guard rows.count <= 100, Set(rows.map(\.id)).count == rows.count,
              rows.allSatisfy({ !$0.id.isEmpty && $0.id.utf8.count <= 255 &&
                  $0.id.range(of: "[^a-zA-Z0-9.-]", options: .regularExpression) == nil })
        else { throw InspectionError.invalid }
        return rows
    }

    static func queueStore(at file: URL, now: Date) throws {
        var rows = try read(from: file).filter { $0.id != storeID }
        guard rows.count < 100 else { throw InspectionError.tooLarge }
        rows.append(Self(id: storeID, created: Int(now.timeIntervalSince1970)))
        try write(rows, to: file)
    }

    static func write(_ requests: [Self], to file: URL) throws {
        let data = try JSONEncoder().encode(requests)
        try data.write(to: file, options: .atomic)
    }
}
