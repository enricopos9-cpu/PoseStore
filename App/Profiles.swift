import SwiftUI
import UserNotifications

struct Profiles: View {
    let records: [Record]
    @State private var message = ""
    private let reminderID = "posestore.local.expiry"
    private var expiry: Date? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return nil }
        return Inspector.profileExpiry(data)
    }

    private var dated: [Record] {
        records.filter { $0.info.expires != nil }.sorted {
            ($0.info.expires ?? .distantFuture) < ($1.info.expires ?? .distantFuture)
        }
    }

    var body: some View {
        List {
            Section("PoseStore su questo dispositivo") {
                if let date = expiry {
                    LabeledContent("Scadenza", value: date.formatted(date: .abbreviated, time: .shortened))
                    if date.timeIntervalSinceNow > 86_400 {
                        Button("Avvisami 24 ore prima", systemImage: "bell.badge") {
                            Task { await schedule(date) }
                        }
                    } else {
                        Text("Controlla il rinnovo con Pose’s Ipa Loader su Windows.")
                    }
                } else {
                    Text("Profilo di PoseStore non disponibile.")
                }
                if !message.isEmpty { Text(message).font(.footnote) }
                Button("Rimuovi avviso", systemImage: "bell.slash") {
                    UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [reminderID])
                    message = "Avviso rimosso."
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

    @MainActor private func schedule(_ date: Date) async {
        let center = UNUserNotificationCenter.current()
        do {
            guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                message = "Abilita le notifiche per PoseStore in Impostazioni."
                return
            }
            let remaining = date.timeIntervalSinceNow - 86_400
            guard remaining > 1 else { message = "Mancano meno di 24 ore."; return }
            let content = UNMutableNotificationContent()
            content.title = "PoseStore scade domani"
            content.body = "Apri Pose’s Ipa Loader sul PC per rinnovare la firma."
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: remaining, repeats: false)
            try await center.add(UNNotificationRequest(identifier: reminderID, content: content, trigger: trigger))
            message = "Avviso programmato per " + date.addingTimeInterval(-86_400).formatted()
        } catch { message = error.localizedDescription }
    }
}
