import Foundation
import AppIntents

private enum QueueError: LocalizedError {
    case cannotSave
    var errorDescription: String? { "Richiesta non salvata. Apri Scadenze in PoseStore e controlla le richieste." }
}

struct QueuePoseRenewal: AppIntent {
    static var title: LocalizedStringResource = "Richiedi rinnovo di PoseStore sul PC"
    static var description = IntentDescription("Prepara la richiesta. Per completarla usa Pose’s Ipa Loader su Windows.")
    static var openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let file = URL.documentsDirectory.appendingPathComponent("Pose-Renewals.json")
        do {
            try RenewalRequest.queueStore(at: file, now: Date())
            return .result(dialog: "Richiesta pronta. Collega il dispositivo via USB e conferma in Rinnovi sul PC.")
        } catch {
            throw QueueError.cannotSave
        }
    }
}
