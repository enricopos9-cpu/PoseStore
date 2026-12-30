import SwiftUI
import UserNotifications

@MainActor
final class Reminder: ObservableObject {
    @Published private(set) var message = ""
    @Published private(set) var busy = false
    @Published private(set) var enabled = UserDefaults.standard.bool(forKey: "expiryReminder")
    private let reminderID = "posestore.local.expiry"
    private let center = UNUserNotificationCenter.current()
    let expiry: Date? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return nil }
        return Inspector.profileExpiry(data)
    }()

    func disable() {
        enabled = false
        UserDefaults.standard.set(false, forKey: "expiryReminder")
        center.removePendingNotificationRequests(withIdentifiers: [reminderID])
        message = "Avviso rimosso."
    }

    func refresh(request: Bool = false) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            if request {
                guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                    message = "Abilita le notifiche in Impostazioni."
                    return
                }
                enabled = true
                UserDefaults.standard.set(true, forKey: "expiryReminder")
            }
            guard enabled else { return }
            guard let date = expiry, date.timeIntervalSinceNow > 86_401 else {
                center.removePendingNotificationRequests(withIdentifiers: [reminderID])
                message = expiry == nil ? "Avviso in pausa. Profilo non disponibile." : "Controlla ora il rinnovo sul PC."
                return
            }
            let settings = await center.notificationSettings()
            guard settings.authorizationStatus != .denied else {
                message = "Notifiche disattivate in Impostazioni."
                return
            }
            let content = UNMutableNotificationContent()
            content.title = "PoseStore scade tra 24 ore"
            content.body = "Apri Pose’s Ipa Loader sul PC per rinnovare la firma."
            content.sound = .default
            let fire = date.addingTimeInterval(-86_400)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, fire.timeIntervalSinceNow), repeats: false)
            try await center.add(UNNotificationRequest(identifier: reminderID, content: content, trigger: trigger))
            message = "Avviso programmato per " + fire.formatted()
        } catch { message = "Avviso non aggiornato. " + error.localizedDescription }
    }
}

struct Profiles: View {
    let records: [Record]
    @ObservedObject var reminder: Reminder
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var requests = [RenewalRequest]()
    @State private var queueError: String?
    private let queue = URL.documentsDirectory.appendingPathComponent("Pose-Renewals.json")
    private let storeID = "io.github.enricopos9.posestore"

    private func readQueue() {
        guard FileManager.default.fileExists(atPath: queue.path) else { requests = []; return }
        do {
            let size = try queue.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= 65536 else { throw InspectionError.tooLarge }
            let rows = try JSONDecoder().decode([RenewalRequest].self, from: Data(contentsOf: queue))
            guard rows.count <= 100, Set(rows.map(\.id)).count == rows.count else { throw InspectionError.invalid }
            requests = rows
            queueError = nil
        } catch { queueError = "Elenco illeggibile. Sposta Pose-Renewals.json fuori dalla cartella PoseStore in File e riapri Scadenze." }
    }

    private func change(_ rows: [RenewalRequest]) {
        guard rows.count <= 100 else { queueError = "Rimuovi una richiesta prima di aggiungerne altre."; return }
        do {
            try RenewalRequest.write(rows, to: queue)
            requests = rows
            queueError = nil
            Feedback.tap.play()
        } catch { queueError = Remedy(error).text }
    }

    private func request(_ id: String) {
        guard !requests.contains(where: { $0.id == id }) else { return }
        change(requests + [RenewalRequest(id: id, created: Int(Date().timeIntervalSince1970))])
    }

    private var dated: [Record] {
        records.filter { $0.info.expires != nil }.sorted {
            ($0.info.expires ?? .distantFuture) < ($1.info.expires ?? .distantFuture)
        }
    }

    var body: some View {
        List {
            Section("PoseStore su questo dispositivo") {
                if let date = reminder.expiry {
                    LabeledContent("Scadenza", value: date.formatted(date: .abbreviated, time: .shortened))
                    if date.timeIntervalSinceNow <= 86_401 {
                        Text("Controlla il rinnovo con Pose’s Ipa Loader su Windows.")
                    } else if !reminder.enabled {
                        Button("Avvisami 24 ore prima", systemImage: "bell.badge") {
                            Task { await reminder.refresh(request: true) }
                        }.disabled(reminder.busy)
                    }
                } else {
                    Text("Profilo di PoseStore non disponibile.")
                }
                if !reminder.message.isEmpty { Text(reminder.message).font(.footnote) }
                if reminder.message.contains("Impostazioni") {
                    Button("Apri impostazioni notifiche") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    }
                }
                if reminder.enabled {
                    Button("Rimuovi avviso", systemImage: "bell.slash") { reminder.disable() }
                        .disabled(reminder.busy)
                }
            }
            Section {
                if let queueError { Text(queueError) }
                Menu("Richiedi rinnovo sul PC", systemImage: "arrow.triangle.2.circlepath") {
                    Button("PoseStore") { request(storeID) }
                    ForEach(Set(records.map(\.info.bundle)).subtracting([storeID]).sorted(), id: \.self) { id in
                        Button(id) { request(id) }
                    }
                }
                ForEach(requests) { row in
                    VStack(alignment: .leading) {
                        Text(row.id == storeID ? "PoseStore" : row.id)
                        Text("Richiesta del " + Date(timeIntervalSince1970: Double(row.created)).formatted())
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .swipeActions {
                        Button("Rimuovi", role: .destructive) { change(requests.filter { $0.id != row.id }) }
                    }
                }
                if !requests.isEmpty {
                    Button("Svuota richieste") { change([]) }
                }
            } header: {
                Text("Rinnovi con Windows")
            } footer: {
                Text("Le richieste restano nella cartella condivisa. Collega l’iPhone via USB e apri Rinnovi → Richieste PoseStore sul PC. Conferma ogni app già gestita dal Loader. Dopo il rinnovo puoi rimuovere la richiesta.")
            }
            Section {
                if dated.isEmpty { Text("Nessuna data disponibile").foregroundStyle(.secondary) }
                ForEach(dated) { record in
                    NavigationLink(value: record) {
                        VStack(alignment: .leading) {
                            Text(record.info.name)
                            if let date = record.info.expires {
                                Text(date.formatted()).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } header: {
                Text("Profili nelle IPA importate")
            } footer: {
                Text("Queste date si riferiscono ai file originali. Una nuova firma può cambiare la scadenza.")
            }
        }.navigationTitle("Scadenze")
        .onAppear { readQueue() }
        .onChange(of: phase) { _, value in if value == .active { readQueue() } }
    }
}
