import SwiftUI

struct Explore: View {
    private static let store = FeedStorage(folder: URL.applicationSupportDirectory.appendingPathComponent("Feeds"))
    let library: Library
    let records: [Record]
    let reload: @MainActor () async -> Void
    @State private var feeds = [Feed]()
    @State private var query = ""
    @State private var address = ""
    @State private var adding = false
    @State private var filter = 0
    @State private var message: String?
    @AppStorage("sideStoreEnabled") private var sideStoreEnabled = false
    @AppStorage("automaticFeeds") private var automaticFeeds = false
    @State private var failedFeeds = [URL]()
    @State private var retryDownload: (Release, Listing)?
    @State private var task: Task<Void, Never>?
    @State private var status = ""
    @State private var progress: Int?
    @State private var ticket = UUID()
    @AppStorage("savedBundles") private var saved = Data()
    private var favorites: Set<String> { (try? JSONDecoder().decode(Set<String>.self, from: saved)) ?? [] }
    private var local: [String: String] {
        Dictionary(records.map { ($0.info.bundle, $0.info.version) }, uniquingKeysWith: {
            $0.compare($1, options: .numeric) == .orderedAscending ? $1 : $0
        })
    }

    var body: some View {
        NavigationStack {
            List {
                Picker("Mostra", selection: $filter) {
                    Text("Tutte").tag(0)
                    Text("Preferite").tag(1)
                    Text("Novità").tag(2)
                }.pickerStyle(.segmented).listRowBackground(Color.clear)
                if feeds.isEmpty {
                    Section {
                        Button("Aggiungi sorgente", systemImage: "plus.circle.fill") { adding = true }
                    } footer: {
                        Text("Usa l’indirizzo HTTPS di un indice JSON di cui ti fidi. Le schede restano disponibili offline.")
                    }
                }
                if filter == 2 {
                    Text("Versioni più recenti rispetto alle IPA nella libreria. Le app installate sul dispositivo non vengono lette.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                let versions = local
                let stars = favorites
                let os = UIDevice.current.systemVersion
                ForEach(feeds) { feed in
                    section(feed, versions: versions, stars: stars, os: os)
                }
            }
            .navigationTitle("Esplora")
            .searchable(text: $query, prompt: "App, autore o ID")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Aggiorna sorgenti", systemImage: "arrow.clockwise") {
                        refresh(feeds.map(\.url))
                    }.disabled(feeds.isEmpty)
                    Button("Aggiungi", systemImage: "plus") { adding = true }
                }
            }
        }
        .disabled(task != nil)
        .overlay {
            if let task {
                VStack(spacing: 14) {
                    Text(status).font(.headline)
                    if let progress {
                        ProgressView(value: Double(progress), total: 100)
                        Text("\(progress)%").monospacedDigit()
                    } else { ProgressView() }
                    Button("Annulla", role: .cancel) { task.cancel() }
                }.padding(24).frame(maxWidth: 320).floatingSurface(RoundedRectangle(cornerRadius: 22))
            }
        }
        .task {
            do {
                guard task == nil else { return }
                feeds = try await Self.store.saved()
                let stale = feeds.filter { $0.refreshed.timeIntervalSinceNow < -21600 }.map(\.url)
                if automaticFeeds && !stale.isEmpty { refresh(stale) }
            }
            catch { message = error.localizedDescription }
        }
        .alert("Sorgente HTTPS", isPresented: $adding) {
            TextField("https://…/apps.json", text: $address)
                .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
            Button("Aggiungi") {
                guard let url = URL(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
                      Feed.allowed(url) else { message = FeedError.invalid.localizedDescription; return }
                address = ""
                refresh([url])
            }
            Button("Annulla", role: .cancel) {}
        } message: { Text("Usa solo sorgenti fidate. L’indirizzo viene salvato sul dispositivo.") }
        .alert("Esplora", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            if let retryDownload {
                Button("Riprova download") { download(retryDownload.0, app: retryDownload.1) }
            }
            if !failedFeeds.isEmpty {
                Button("Riprova solo le sorgenti non aggiornate") { refresh(failedFeeds) }
            }
            Button("Chiudi", role: .cancel) { retryDownload = nil; failedFeeds = [] }
        } message: { Text(message ?? "") }
    }

    private func section(_ feed: Feed, versions: [String: String], stars: Set<String>, os: String) -> some View {
        let results = feed.apps.filter { app in
            (filter != 1 || stars.contains(app.id)) &&
            (filter != 2 || app.update(local: versions, os: os) != nil) &&
            (query.isEmpty || [app.name, app.id, app.developerName ?? ""].contains { $0.localizedCaseInsensitiveContains(query) })
        }
        return Section {
            if results.isEmpty { Text("Nessun risultato").foregroundStyle(.secondary) }
            ForEach(results) { app in
                NavigationLink {
                    details(app, feed: feed, os: os)
                } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(app.name).font(.headline)
                            Text(app.developerName ?? app.id).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if stars.contains(app.id) { Image(systemName: "star.fill").foregroundStyle(.yellow) }
                        if let newer = app.update(local: versions, os: os) {
                            Text("v" + newer).font(.caption.bold()).foregroundStyle(Color.accentColor)
                        }
                    }
                }
            }
        } header: {
            HStack {
                Text(feed.name)
                Spacer()
                Menu {
                    Button("Aggiorna", systemImage: "arrow.clockwise") { refresh([feed.url]) }
                    Button("Rimuovi sorgente", systemImage: "trash", role: .destructive) {
                        Task {
                            do {
                                try await Self.store.remove(feed.url)
                                feeds.removeAll { $0.url == feed.url }
                            } catch { message = error.localizedDescription }
                        }
                    }
                } label: { Image(systemName: "ellipsis.circle").accessibilityLabel("Gestisci sorgente") }
            }
        } footer: {
            Text((feed.url.host ?? "") + " · " + feed.refreshed.formatted())
        }
    }

    private func details(_ app: Listing, feed: Feed, os: String) -> some View {
        List {
            Section {
                Text(app.name).font(.title2.bold())
                Text(app.id).textSelection(.enabled)
                Text(feed.url.host ?? "")
                if sideStoreEnabled {
                    ExternalAction(title: "Aggiungi sorgente a SideStore", icon: "plus.circle",
                                   destination: PhoneActions.sideStore(.source, url: feed.url),
                                   explanation: "Condividi con SideStore l’indirizzo completo della sorgente su " + (feed.url.host ?? "") + ", inclusi eventuali parametri privati.")
                }
                if let description = app.localizedDescription { Text(description) }
                Button(favorites.contains(app.id) ? "Rimuovi dalle preferite" : "Aggiungi alle preferite",
                       systemImage: favorites.contains(app.id) ? "star.fill" : "star") {
                    var set = favorites
                    if !set.insert(app.id).inserted { set.remove(app.id) }
                    if let data = try? JSONEncoder().encode(set) { saved = data }
                    Feedback.tap.play()
                }
            }
            ForEach(app.versions.indices, id: \.self) { i in
                let release = app.versions[i]
                Section("Versione " + release.version) {
                    if let notes = release.localizedDescription { Text(notes) }
                    Text(release.downloadURL.host ?? "").font(.caption)
                    if let hash = release.sha256 {
                        Text(hash).font(.caption.monospaced()).textSelection(.enabled)
                    } else { Text("Impronta non pubblicata").font(.caption) }
                    if sideStoreEnabled && release.supports(os) {
                        ExternalAction(title: "Installa con SideStore", icon: "arrow.up.forward.app",
                                       destination: PhoneActions.sideStore(.install, url: release.downloadURL),
                                       explanation: app.name + " · " + release.version + " · " + (release.downloadURL.host ?? "") + "\nSideStore riceverà il link completo e scaricherà una nuova copia. PoseStore non può verificare questo download. Controlla l’esito in SideStore.")
                    }
                    if !release.supports(os) {
                        Text("Fuori dai requisiti iOS dichiarati").foregroundStyle(.secondary)
                    } else if records.contains(where: { $0.info.bundle == app.id && $0.info.version == release.version }) {
                        Label("In libreria", systemImage: "checkmark.circle")
                    } else {
                        Button("Scarica IPA", systemImage: "arrow.down.circle") { download(release, app: app) }
                    }
                }
            }
        }.navigationTitle("Versioni").navigationBarTitleDisplayMode(.inline)
    }

    private func refresh(_ urls: [URL]) {
        guard task == nil else { return }
        failedFeeds = []
        retryDownload = nil
        progress = nil
        task = Task { @MainActor in
            defer { task = nil }
            var errors = [String]()
            for url in urls {
                if Task.isCancelled { return }
                status = "Aggiorno " + (url.host ?? "")
                do {
                    let feed = try await Self.store.refresh(url)
                    feeds.removeAll { $0.url == url }
                    feeds.append(feed)
                } catch is CancellationError { return }
                catch {
                    failedFeeds.append(url)
                    errors.append((url.host ?? "") + " · " + Remedy(error).text)
                }
            }
            if !errors.isEmpty { message = errors.prefix(4).joined(separator: "\n") + "\nLe schede già salvate restano disponibili."; Feedback.warning.play() }
            else { Feedback.success.play() }
        }
    }

    private func download(_ release: Release, app: Listing) {
        guard task == nil else { return }
        retryDownload = nil
        failedFeeds = []
        let current = UUID()
        ticket = current
        status = app.name + " · " + release.version
        progress = nil
        task = Task { @MainActor in
            defer { task = nil; ticket = UUID() }
            do {
                try await Self.store.download(release, bundle: app.id, library: library) { value in
                    Task { @MainActor in
                        if ticket == current && value > (progress ?? -1) {
                            progress = value
                            if value == 100 { status = "Verifica dell’IPA…" }
                        }
                    }
                }
                await reload()
                message = "IPA salvata in Libreria. Per la firma e l’installazione apri Prepara per Windows."
                Feedback.success.play()
            } catch is CancellationError {} catch {
                let help = Remedy(error)
                message = help.text
                if help.retry { retryDownload = (release, app) }
                Feedback.warning.play()
            }
        }
    }
}
