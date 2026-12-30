import SwiftUI
import UniformTypeIdentifiers

struct CatalogView: View {
    private let store = Catalog(location: URL.applicationSupportDirectory.appendingPathComponent("Catalog/Packages"))
    @State private var items: [CatalogItem] = []
    @State private var query = ""
    @State private var arch = ""
    @State private var picking = false
    @State private var error: String?
    @State private var busy = false
    @State private var confirm = false

    private var filtered: [CatalogItem] {
        items.filter {
            (arch.isEmpty || $0.architecture == arch || $0.architecture == "all") &&
            (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) ||
             $0.package.localizedCaseInsensitiveContains(query) || $0.category.localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button("Importa indice Packages", systemImage: "folder.badge.plus") {
                        if items.isEmpty { picking = true } else { confirm = true }
                    }.accessibilityIdentifier("importCatalog")
                    if busy { ProgressView("Lettura del catalogo…") }
                } footer: {
                    Text("Scegli un indice di testo non compresso da File. Le voci restano consultabili offline.")
                }
                if !items.isEmpty {
                    Picker("Architettura", selection: $arch) {
                        Text("Tutte").tag("")
                        ForEach(Set(items.map(\.architecture)).sorted(), id: \.self) { Text($0).tag($0) }
                    }
                    let results = filtered
                    Section("Pacchetti · \(results.count)") {
                        ForEach(results) { item in
                            NavigationLink(value: item) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.name).font(.headline).lineLimit(1)
                                    Text(item.version + " · " + item.architecture).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .disabled(busy)
            .navigationTitle("Catalogo")
            .searchable(text: $query, prompt: "Nome, ID o categoria")
            .navigationDestination(for: CatalogItem.self) { item in
                CatalogDetails(item: item, store: store)
            }
            .confirmationDialog("Sostituire il catalogo locale?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Scegli nuovo indice") { picking = true }
            } message: { Text("La sostituzione avviene solo dopo la lettura del nuovo indice.") }
            .fileImporter(isPresented: $picking, allowedContentTypes: [.item]) { result in
                do {
                    let url = try result.get()
                    Task { await load(url) }
                } catch { self.error = error.localizedDescription }
            }
            .alert("Catalogo", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("Chiudi", role: .cancel) {}
            } message: { Text(error ?? "") }
            .task { if items.isEmpty && !busy { await load(nil) } }
        }
    }

    @MainActor private func load(_ source: URL?) async {
        busy = true
        defer { busy = false }
        do {
            items = try await store.read(source)
            if source != nil { Feedback.success.play() }
            arch = ""
            query = ""
        } catch is CancellationError {} catch { Feedback.warning.play(); self.error = error.localizedDescription }
    }
}

private struct CatalogDetails: View {
    let item: CatalogItem
    let store: Catalog
    @State private var picking = false
    @State private var message = ""
    @State private var job: Task<Void, Never>?

    var body: some View {
        List {
            Section("Pacchetto") {
                Text(item.name).font(.title2.bold())
                if !item.summary.isEmpty { Text(item.summary) }
                LabeledContent("ID", value: item.package).textSelection(.enabled)
                LabeledContent("Versione", value: item.version)
                LabeledContent("Architettura", value: item.architecture)
                LabeledContent("Categoria", value: item.category)
                if let size = item.size {
                    LabeledContent("Dimensione", value: size.formatted(.byteCount(style: .file)))
                }
            }
            if !item.depends.isEmpty {
                Section("Dipendenze dichiarate") { Text(item.depends).textSelection(.enabled) }
            }
            Section {
                if let hash = item.sha256 {
                    Text(hash).font(.caption.monospaced()).textSelection(.enabled)
                    if let job {
                        ProgressView("Controllo in corso…")
                        Button("Annulla", role: .cancel) { job.cancel() }
                    } else {
                        Button("Verifica file DEB", systemImage: "checkmark.shield") { picking = true }
                    }
                    if !message.isEmpty { Text(message) }
                } else { Text("Impronta SHA-256 assente nell’indice.") }
            } header: {
                Text("Confronto locale")
            } footer: {
                Text("Una corrispondenza conferma soltanto che il file coincide con l’indice. L’origine non è autenticata.")
            }
        }
        .navigationTitle("Dettagli")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { job?.cancel() }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.data]) { result in
            message = ""
            job = Task { @MainActor in
                defer { job = nil }
                do {
                    let url = try result.get()
                    try await store.verify(url, item: item)
                    try Task.checkCancellation()
                    Feedback.success.play()
                    message = url.lastPathComponent + " · Impronta corrispondente."
                } catch is CancellationError {} catch { Feedback.warning.play(); message = error.localizedDescription }
            }
        }
    }
}
