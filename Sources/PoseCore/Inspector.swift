import Foundation
import ZIPFoundation

struct PackageInfo: Codable, Equatable, Sendable {
    let name: String
    let bundle: String
    let version: String
    let minimum: String?
    let expires: Date?
    let bytes: Int64
    let access: [String]?

    static let categories = [
        "NSCameraUsageDescription": "Fotocamera",
        "NSMicrophoneUsageDescription": "Microfono",
        "NSContactsUsageDescription": "Contatti",
        "NSPhotoLibraryUsageDescription": "Libreria foto",
        "NSPhotoLibraryAddUsageDescription": "Aggiunta foto",
        "NSLocationWhenInUseUsageDescription": "Posizione durante l’uso",
        "NSLocationAlwaysUsageDescription": "Posizione in background",
        "NSLocationAlwaysAndWhenInUseUsageDescription": "Posizione in background",
        "NSBluetoothAlwaysUsageDescription": "Bluetooth",
        "NSLocalNetworkUsageDescription": "Rete locale",
        "NSHealthShareUsageDescription": "Lettura dati Salute",
        "NSHealthUpdateUsageDescription": "Scrittura dati Salute",
        "NSMotionUsageDescription": "Movimento",
        "NSFaceIDUsageDescription": "Face ID",
        "NSCalendarsFullAccessUsageDescription": "Calendari",
        "NSCalendarsUsageDescription": "Calendari",
        "NSUserTrackingUsageDescription": "Tracciamento",
        "NSSpeechRecognitionUsageDescription": "Riconoscimento vocale"
    ]

    static func declarations(_ fields: [String: Any]) -> [String] {
        Set(fields.keys.compactMap { categories[$0] }).sorted()
    }

    func additions(since previous: PackageInfo) -> Set<String>? {
        guard previous.bundle == bundle, let access, let old = previous.access else { return nil }
        return Set(access).subtracting(old)
    }
}

enum InspectionError: LocalizedError {
    case invalid, tooLarge, ambiguous, missingExecutable, corrupt, duplicate, changed, space, write
    var errorDescription: String? {
        switch self {
        case .changed: return "La copia locale è cambiata. Reimporta l’originale per ripristinarla."
        case .space: return "Spazio insufficiente. Libera spazio sul dispositivo e riprova."
        case .write: return "Impossibile salvare la copia. Controlla lo spazio disponibile."
        case .invalid: return "Seleziona un file IPA con un Info.plist valido."
        case .tooLarge: return "Il pacchetto supera i limiti di importazione."
        case .ambiguous: return "Il pacchetto contiene percorsi ambigui o più app principali."
        case .missingExecutable: return "L’eseguibile dichiarato dall’app è assente."
        case .corrupt: return "I metadati dell’archivio sono danneggiati."
        case .duplicate: return "Questa copia è già nella libreria."
        }
    }
}

enum Inspector {
    static func profileExpiry(_ data: Data) -> Date? {
        // Display only. The embedded XML does not establish signature validity.
        guard let start = data.range(of: Data("<?xml".utf8))?.lowerBound,
              let end = data.range(of: Data("</plist>".utf8), in: start..<data.endIndex)?.upperBound,
              let object = try? PropertyListSerialization.propertyList(
                from: data.subdata(in: start..<end), format: nil
              ), let fields = object as? [String: Any] else { return nil }
        return fields["ExpirationDate"] as? Date
    }

    private static func read(_ entry: Entry, from archive: Archive) throws -> Data {
        let limit = 4 * 1024 * 1024
        guard entry.type == .file, entry.uncompressedSize <= UInt64(limit) else {
            throw InspectionError.tooLarge
        }
        var result = Data()
        let crc = try archive.extract(entry) { part in
            guard part.count <= limit - result.count else { throw InspectionError.tooLarge }
            result.append(part)
        }
        guard crc == entry.checksum, UInt64(result.count) == entry.uncompressedSize else {
            throw InspectionError.corrupt
        }
        return result
    }

    static func inspect(_ url: URL) throws -> PackageInfo {
        guard url.pathExtension.lowercased() == "ipa" else { throw InspectionError.invalid }
        let bytes = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard bytes <= 4_294_967_296 else { throw InspectionError.tooLarge }
        let archive = try Archive(url: url, accessMode: .read)
        var paths = Set<String>()
        var files = Set<String>()
        var main: Entry?
        var total: UInt64 = 0
        for item in archive {
            try Task.checkCancellation()
            let path = item.path
            guard paths.count < 60000, path.utf8.count < 1024,
                  item.uncompressedSize <= 12_884_901_888 - total else { throw InspectionError.tooLarge }
            total += item.uncompressedSize
            let parts = path.split(separator: "/", omittingEmptySubsequences: false)
            guard !path.hasPrefix("/"), !path.contains("\\"), !path.contains("\0"),
                  !parts.contains(".."), !parts.contains("."), !parts.dropLast().contains(""),
                  paths.insert(path.lowercased()).inserted else { throw InspectionError.ambiguous }
            guard item.type == .file else { continue }
            files.insert(path)
            if parts.count == 3, parts[0] == "Payload", parts[1].hasSuffix(".app"), parts[2] == "Info.plist" {
                guard main == nil else { throw InspectionError.ambiguous }
                main = item
            }
        }
        guard let main else { throw InspectionError.invalid }
        let raw = try read(main, from: archive)
        guard let fields = try PropertyListSerialization.propertyList(from: raw, format: nil) as? [String: Any],
              let bundle = fields["CFBundleIdentifier"] as? String,
              !bundle.isEmpty, bundle.utf8.count <= 255,
              bundle.range(of: "[^a-zA-Z0-9.-]", options: .regularExpression) == nil else {
            throw InspectionError.invalid
        }
        let base = String(main.path.dropLast("Info.plist".count))
        guard let executable = fields["CFBundleExecutable"] as? String,
              !executable.isEmpty, !executable.contains("/"), files.contains(base + executable) else {
            throw InspectionError.missingExecutable
        }
        var expiry: Date?
        if let profile = archive[base + "embedded.mobileprovision"] {
            expiry = profileExpiry(try read(profile, from: archive))
        }
        return PackageInfo(
            name: fields["CFBundleDisplayName"] as? String ?? fields["CFBundleName"] as? String ?? bundle,
            bundle: bundle,
            version: fields["CFBundleShortVersionString"] as? String ?? fields["CFBundleVersion"] as? String ?? "—",
            minimum: fields["MinimumOSVersion"] as? String, expires: expiry, bytes: Int64(bytes),
            access: PackageInfo.declarations(fields)
        )
    }
}
