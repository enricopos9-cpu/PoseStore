import SwiftUI
import AppIntents

struct ExternalAction: View {
    let title: String
    let icon: String
    let destination: URL?
    let explanation: String
    @Environment(\.openURL) private var openURL
    @State private var confirm = false
    @State private var failed = false

    var body: some View {
        Button(title, systemImage: icon) { confirm = true }
            .disabled(destination == nil)
            .confirmationDialog(title, isPresented: $confirm, titleVisibility: .visible) {
                Button("Continua") {
                    guard let destination else { return }
                    openURL(destination) { accepted in
                        Task { @MainActor in
                            failed = !accepted
                            if !accepted { Feedback.warning.play() }
                        }
                    }
                }
                Button("Annulla", role: .cancel) {}
            } message: { Text(explanation) }
            .alert("Apertura non riuscita", isPresented: $failed) {
                Button("Chiudi", role: .cancel) {}
            } message: {
                Text(destination?.scheme == "shortcuts"
                     ? "Apri Comandi Rapidi e verifica che il comando esista. Controlla il nome nelle impostazioni di PoseStore."
                     : "Verifica che SideStore sia installato e si apra. Altrimenti scarica la IPA in Libreria e scegli Prepara per Windows.")
            }
    }
}

struct PhoneSettings: View {
    @AppStorage("sideStoreEnabled") private var enabled = false
    @AppStorage("renewShortcut") private var shortcut = ""

    var body: some View {
        Form {
            Section {
                Toggle("Mostra azioni SideStore", isOn: $enabled)
                if enabled {
                    ExternalAction(title: "Apri SideStore", icon: "arrow.up.forward.app",
                                   destination: URL(string: "sidestore://"),
                                   explanation: "Gestisci l’accesso Apple direttamente in SideStore. PoseStore non riceve l’account o la password.")
                }
            } header: {
                Text("Installazione da Esplora")
            } footer: {
                Text("Facoltativo. Richiede SideStore configurato. Per le IPA online puoi inoltrare il link dalla pagina della versione. Per un file locale usa Condividi IPA o Prepara per Windows.")
            }
            Section {
                TextField("Nome del comando di rinnovo", text: $shortcut)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                if !shortcut.isEmpty && PhoneActions.shortcut(shortcut) == nil {
                    Text("Usa un nome da 1 a 120 caratteri su una sola riga.").foregroundStyle(.secondary)
                }
                Link("Apri Comandi Rapidi", destination: URL(string: "shortcuts://")!)
            } header: {
                Text("Rinnovo su iPhone")
            } footer: {
                Text("Se hai già un comando che rinnova le app, inserisci il suo nome esatto. Potrai avviarlo da Scadenze. Il comando esegue le azioni che hai configurato. Controlla l’esito nell’app di destinazione.")
            }
            Section("Automazione con il Loader") {
                Text("In Comandi Rapidi cerca Richiedi rinnovo di PoseStore sul PC. Puoi usarlo in un’automazione personale. Per completare il rinnovo collega il dispositivo e conferma in Rinnovi sul PC.")
            }
        }.navigationTitle("Azioni su iPhone").navigationBarTitleDisplayMode(.inline)
    }
}

struct PhoneRenewal: View {
    @AppStorage("renewShortcut") private var shortcut = ""
    var body: some View {
        Section {
            if let destination = PhoneActions.shortcut(shortcut) {
                ExternalAction(title: "Avvia comando di rinnovo", icon: "arrow.triangle.2.circlepath",
                               destination: destination,
                               explanation: "Verrà eseguito il comando «\(shortcut)». Controlla il risultato in Comandi Rapidi.")
            }
            NavigationLink("Configura azioni su iPhone") { PhoneSettings() }
        } header: { Text("Su questo dispositivo") }
    }
}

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
