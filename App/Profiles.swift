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
                if reminder.enabled {
                    Button("Rimuovi avviso", systemImage: "bell.slash") { reminder.disable() }
                        .disabled(reminder.busy)
                }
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
    }
}
