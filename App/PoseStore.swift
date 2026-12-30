import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

@main
struct PoseStoreApp: App {
    var body: some Scene {
        WindowGroup { Home() }
    }
}

private enum SectionTab: Hashable { case library, explore, catalog, profiles, settings }

struct Home: View {
    private static let store = Library(root: URL.applicationSupportDirectory.appendingPathComponent("Packages"))
    @StateObject private var reminder = Reminder()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("showLaunchIntro") private var introEnabled = true
    @State private var introPending = true
    private var showingIntro: Bool { introPending && introEnabled && !reduceMotion }

    private func dismissIntro() {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { introPending = false }
    }

    @State private var records: [Record] = []
    @State private var search = ""
    @State private var importing = false
    @State private var job: Task<Void, Never>?
    @State private var stage = ""
    @State private var percent: Int?
    @State private var token = UUID()
    @State private var problems = [String]()
    @Environment(\.scenePhase) private var phase
    private var busy: Bool { job != nil }
    @State private var failure: String?
    @State private var selection = SectionTab.library
    @State private var unresolved = [URL]()
    @State private var removing: Record?
    @AppStorage("poseAudio") private var audio = true
    @AppStorage("poseHaptics") private var haptics = true
    @AppStorage("automaticFeeds") private var automaticFeeds = false
    @AppStorage("appearance") private var theme = 0

    private var filtered: [Record] {
        records.filter { search.isEmpty || $0.info.name.localizedCaseInsensitiveContains(search)
            || $0.info.bundle.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack {
                library
                    .navigationTitle("PoseStore")
                    .searchable(text: $search, prompt: "Nome o identificativo")
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Importa IPA", systemImage: "plus") { importing = true }
                                .accessibilityIdentifier("importIPA")
                                .disabled(busy)
                        }
                    }
                    .navigationDestination(for: Record.self) { record in
                        details(record)
                    }
            }
            .tabItem { Label("Libreria", systemImage: "square.grid.2x2") }
            .tag(SectionTab.library)

            Explore(library: Self.store, records: records) { await load() }
                .tabItem { Label("Esplora", systemImage: "safari") }
                .tag(SectionTab.explore)

            CatalogView()
                .tabItem { Label("Catalogo", systemImage: "square.stack.3d.up") }
                .tag(SectionTab.catalog)

            NavigationStack {
                Profiles(records: records, reminder: reminder)
                    .navigationDestination(for: Record.self) { details($0) }
            }
            .tabItem { Label("Scadenze", systemImage: "calendar.badge.clock") }
            .tag(SectionTab.profiles)

            NavigationStack {
                Form {
                    Section("Aspetto") {
                        Toggle("Animazione di apertura", isOn: $introEnabled)
                        if reduceMotion {
                            Text("Animazione sospesa da Riduci movimento.").font(.footnote)
                        } else if introEnabled {
                            Button("Rivedi animazione", systemImage: "play.circle") { introPending = true }
                        }
                        Picker("Tema", selection: $theme) {
                            Text("Sistema").tag(0)
                            Text("Chiaro").tag(1)
                            Text("Scuro").tag(2)
                        }.pickerStyle(.segmented)
                    }
                    Section("Suoni e feedback") {
                        Toggle("Feedback tattile", isOn: $haptics)
                        Toggle("Suoni dell’app", isOn: $audio)
                        Button("Prova feedback", systemImage: "waveform") { Feedback.success.play() }
                            .disabled(!audio && !haptics)
                    }
                    Section("Sorgenti") {
                        Toggle("Aggiorna quando apro Esplora", isOn: $automaticFeeds)
                        Text("Contatta solo le sorgenti aggiunte, al massimo una volta ogni sei ore per indice aggiornato. Nessuna IPA viene installata automaticamente.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Section("Controlli offline") {
                        Button("Verifica libreria", systemImage: "checkmark.shield") { verify() }
                            .disabled(busy)
                        Text("Confronta ogni IPA con l’impronta SHA-256 salvata all’importazione e ricostruisce gli indici mancanti. Non verifica la firma Apple.")
                            .font(.footnote).foregroundStyle(.secondary)
                        ForEach(problems.indices, id: \.self) { i in Text(problems[i]) }
                    }
                    Section("Spazio locale") {
                        LabeledContent("Pacchetti", value: "\(records.count)")
                        LabeledContent("Dimensione", value: ByteCountFormatter.string(
                            fromByteCount: records.reduce(Int64(0)) { $0 + $1.info.bytes }, countStyle: .file))
                        Text("Le copie restano su questo dispositivo e non vengono incluse nel backup. Conserva gli originali in File.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Section("PoseStore") {
                        LabeledContent("Versione", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—")
                        LabeledContent("Autore", value: "EnricoPos")
                        Text("Accesso Apple, firma, installazione e rinnovo sono gestiti da Pose’s Ipa Loader su Windows.")
                            .font(.footnote)
                    }
                }.navigationTitle("Impostazioni")
            }
            .tabItem { Label("Impostazioni", systemImage: "gearshape") }
            .tag(SectionTab.settings)
        }
        .onChange(of: selection) { _, _ in Feedback.tap.play() }
        .preferredColorScheme(theme == 0 ? nil : (theme == 1 ? .light : .dark))
        .task { await load() }
        .task(id: phase) {
            if phase == .active { await reminder.refresh() }
        }
        .disabled(busy)
        .overlay {
            if busy {
                VStack(spacing: 14) {
                    Text(stage).font(.headline).lineLimit(3)
                    if let percent {
                        ProgressView(value: Double(percent), total: 100)
                        Text("\(percent)%").monospacedDigit()
                    } else { ProgressView() }
                    Button("Annulla", role: .cancel) { job?.cancel() }
                }
                .padding(24).frame(maxWidth: 320)
                .floatingSurface(RoundedRectangle(cornerRadius: 22))
            }
        }
        .accessibilityHidden(showingIntro)
        .allowsHitTesting(!showingIntro)
        .overlay {
            if showingIntro {
                LaunchIntro(finish: dismissIntro).transition(.opacity)
            }
        }
        .onAppear { if reduceMotion || !introEnabled { introPending = false } }
        .onChange(of: reduceMotion) { _, value in if value { introPending = false } }
        .onChange(of: phase) { _, value in if value == .background { introPending = false } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.data], allowsMultipleSelection: true) { result in
            do { receive(try result.get()) }
            catch { failure = error.localizedDescription }
        }
        .onOpenURL { introPending = false; receive([$0]) }
        .alert("PoseStore", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("Chiudi", role: .cancel) {}
        } message: { Text(failure ?? "") }
        .confirmationDialog("Rimuovere la copia da PoseStore?", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }
        ), titleVisibility: .visible, presenting: removing) { record in
            Button("Rimuovi", role: .destructive) {
                Task {
                    do { try await Self.store.remove(record); await load() }
                    catch { failure = error.localizedDescription }
                }
            }
            Button("Annulla", role: .cancel) {}
        } message: { record in Text(record.info.name + " · Il file originale resterà in File.") }
    }

    private func details(_ record: Record) -> some View {
        let previous = records.first {
            $0.info.bundle == record.info.bundle && $0.date < record.date
        }
        return PackageDetails(record: record, previous: previous) {
            stage = "Verifica e preparazione USB…"
            percent = nil
            job = Task { @MainActor in
                defer { job = nil }
                do {
                    let file = try await Self.store.export(record, to: URL.documentsDirectory)
                    Feedback.success.play()
                    failure = "Copia pronta · " + file.lastPathComponent +
                        "\n\nCollega il cavo. Nel Loader sul PC scegli Importa da PoseStore, seleziona la copia e premi Installa. Dopo il trasferimento puoi eliminare la copia da File."
                } catch is CancellationError {} catch { Feedback.warning.play(); failure = error.localizedDescription }
            }
        }
    }

    private var library: some View {
        List {
            if search.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 14) {
                        Image(systemName: "square.and.arrow.down.on.square.fill")
                            .font(.system(size: 34, weight: .medium))
                        Text("Importa da File").font(.title2.bold())
                        Text("Leggi versione, requisiti e profilo di firma di un pacchetto IPA.")
                            .font(.subheadline)
                        Button { Feedback.tap.play(); importing = true } label: {
                            Label("Scegli IPA", systemImage: "plus").font(.headline)
                                .padding(.horizontal, 18).padding(.vertical, 11)
                                .floatingSurface(Capsule(), interactive: true)
                                .foregroundStyle(Color(uiColor: .label))
                        }.buttonStyle(.plain).disabled(busy).accessibilityIdentifier("chooseIPA")
                    }
                    .foregroundStyle(.white).padding(22).frame(maxWidth: .infinity, alignment: .leading)
                    .background {
                        ZStack {
                            LinearGradient(colors: [Color(red: 0.06, green: 0.18, blue: 0.51), .indigo],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
                            RadialGradient(colors: [.cyan.opacity(0.65), .clear], center: .topTrailing,
                                           startRadius: 0, endRadius: 190)
                            Circle().stroke(.white.opacity(0.13), lineWidth: 32).offset(x: 150, y: 80)
                        }.clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    }
                    .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                }
            }
            if !unresolved.isEmpty {
                Section("Da completare · \(unresolved.count)") {
                    Button("Riprova solo i file in sospeso", systemImage: "arrow.clockwise") {
                        receive(unresolved)
                    }
                    Button("Scegli altre copie", systemImage: "folder") { importing = true }
                    Button("Ignora elenco", role: .cancel) { unresolved = [] }
                }
            }
            if !problems.isEmpty {
                Button("Problemi con \(problems.count) file · Controlla in Impostazioni") { selection = .settings }
            }
            Section("Pacchetti") {
                if filtered.isEmpty {
                    Text(search.isEmpty ? "Nessuna IPA importata" : "Nessun risultato").foregroundStyle(.secondary)
                }
                ForEach(filtered) { record in
                    NavigationLink(value: record) { PackageRow(record: record) }
                        .swipeActions {
                            Button("Rimuovi", role: .destructive) { removing = record }
                        }
                }
            }
        }
    }

    @MainActor private func load(verify: Bool = false) async {
        do {
            let scan = try await Self.store.scan(verify: verify)
            records = scan.records
            problems = scan.problems
            if verify { (scan.problems.isEmpty ? Feedback.success : .warning).play() }
            if verify || scan.repaired > 0 {
                failure = "IPA leggibili: \(records.count) · Indici riparati: \(scan.repaired) · Problemi: \(problems.count)"
            }
        } catch is CancellationError {} catch { Feedback.warning.play(); failure = error.localizedDescription }
    }

    private func verify() {
        guard !busy else { return }
        stage = "Verifica locale delle IPA…"
        percent = nil
        job = Task { @MainActor in
            defer { job = nil }
            await load(verify: true)
        }
    }

    private func receive(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        guard !busy else { failure = "Attendi la fine del controllo e riprova."; return }
        selection = .library
        search = ""
        job = Task { @MainActor in
            defer { job = nil }
            var added = 0, duplicates = 0
            var errors = [String]()
            var pending = unresolved.filter { !urls.contains($0) }
            var processed = 0
            for (index, url) in urls.enumerated() {
                if Task.isCancelled { break }
                let current = UUID()
                token = current
                percent = nil
                stage = "\(index + 1) di \(urls.count) · " + url.lastPathComponent
                do {
                    try await Self.store.add(url) { bytes, size in
                        guard let size, size > 0 else { return }
                        let value = min(100, bytes * 100 / size)
                        Task { @MainActor in
                            if token == current, value > (percent ?? -1) {
                                percent = value
                                if value == 100 { stage = "Analisi · " + url.lastPathComponent }
                            }
                        }
                    }
                    added += 1
                } catch is CancellationError { break }
                catch InspectionError.duplicate { duplicates += 1 }
                catch {
                    errors.append(url.lastPathComponent + " · " + Remedy(error).text)
                    pending.append(url)
                }
                processed = index + 1
            }
            token = UUID()
            let stopped = Task.isCancelled
            pending.append(contentsOf: urls.dropFirst(processed))
            unresolved = pending
            // A cancelled import must still display the files already committed.
            await Task { @MainActor in await load() }.value
            if !stopped && (added > 0 || !errors.isEmpty) { (errors.isEmpty ? Feedback.success : .warning).play() }
            if stopped || duplicates > 0 || !errors.isEmpty || urls.count > 1 {
                let summary = (stopped ? "Interrotto. " : "") +
                    "Importate: \(added) · Già presenti: \(duplicates) · Errori: \(errors.count)"
                failure = ([summary] + Array(errors.prefix(5))).joined(separator: "\n")
            }
        }
    }

}

private struct PackageRow: View {
    let record: Record
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "shippingbox.fill").font(.title3).foregroundStyle(.white)
                .frame(width: 46, height: 46).background(.indigo.gradient, in: RoundedRectangle(cornerRadius: 13))
            VStack(alignment: .leading, spacing: 4) {
                Text(record.info.name).font(.headline).lineLimit(2)
                Text("v\(record.info.version) · \(record.info.bytes.formatted(.byteCount(style: .file)))")
                    .font(.caption).foregroundStyle(.secondary)
                if let date = record.info.expires {
                    Expiry(date: date)
                }
            }
        }
    }
}

private struct Expiry: View {
    let date: Date
    var body: some View {
        Label(date.formatted(date: .abbreviated, time: .shortened), systemImage: date <= .now ? "exclamationmark.triangle" : "clock")
            .font(.caption.weight(.medium))
            .foregroundStyle(date <= .now ? Color.red : Color.secondary)
    }
}

private struct PackageDetails: View {
    let record: Record
    let previous: Record?
    let prepareUSB: () -> Void
    var body: some View {
        List {
            Section { PackageRow(record: record) }
            Section {
                Button("Prepara per Windows", systemImage: "cable.connector", action: prepareUSB)
                ShareLink(item: record.file) { Label("Condividi IPA", systemImage: "square.and.arrow.up") }
            } footer: {
                Text("La copia USB resta visibile in File e in Dispositivi Apple finché non la elimini. Occupa spazio aggiuntivo.")
            }
            Section {
                if let access = record.info.access {
                    if let previous, let added = record.info.additions(since: previous.info) {
                        Text("Rispetto alla precedente importazione (v\(previous.info.version))")
                            .font(.subheadline).foregroundStyle(.secondary)
                        if added.isEmpty { Text("Nessuna nuova categoria dichiarata") }
                        ForEach(added.sorted(), id: \.self) { name in
                            Label("Nuovo · " + name, systemImage: "plus.circle").foregroundStyle(.orange)
                        }
                        ForEach(access.filter { !added.contains($0) }, id: \.self) { Text($0) }
                    } else if access.isEmpty {
                        Text("Nessuna categoria riconosciuta")
                    } else {
                        ForEach(access, id: \.self) { Text($0) }
                    }
                    if let previous {
                        LabeledContent("Versione precedente", value: previous.info.version)
                        let delta = record.info.bytes - previous.info.bytes
                        LabeledContent("Differenza dimensione", value: (delta > 0 ? "+" : "") + delta.formatted(.byteCount(style: .file)))
                    }
                } else {
                    Text("Usa Verifica libreria in Impostazioni per aggiornare i dati.")
                }
            } header: {
                Text("Accessi dichiarati")
            } footer: {
                Text("Categorie riconosciute nel file Info.plist dell’app principale. Non indicano autorizzazioni concesse o uso effettivo.")
            }
            Section("Dettagli") {
                LabeledContent("ID", value: record.info.bundle).textSelection(.enabled)
                LabeledContent("iOS minimo", value: record.info.minimum ?? "—")
                if let minimum = record.info.minimum, !minimum.isEmpty,
                   minimum.compare(UIDevice.current.systemVersion, options: .numeric) == .orderedDescending {
                    Label("Richiede una versione più recente di iOS", systemImage: "exclamationmark.triangle")
                }
                LabeledContent("Importazione", value: record.date.formatted())
                LabeledContent("File", value: record.file.lastPathComponent)
            }
            Section("Profilo nell’archivio") {
                if let expiry = record.info.expires { Expiry(date: expiry) }
                else { Text("Scadenza non disponibile") }
                Text("La data proviene dal profilo incorporato. Non conferma che la firma sia valida o che l’app sia installata.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Impronta SHA-256 all’importazione") {
                Text(record.id).font(.caption.monospaced()).textSelection(.enabled)
            }
        }.navigationTitle("Dettagli").navigationBarTitleDisplayMode(.inline)
    }
}
