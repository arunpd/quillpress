import AppKit
import CryptoKit

/// Only user-selected stories are shared. Append-only snapshots never overwrite another writer's changes.
struct Exchange: Sendable {
    struct Entry: Identifiable, Sendable {
        var id: String { url.lastPathComponent }
        let url: URL
        let saved: Date
        let story: SharedStory
    }
    let folder: URL
    func send(_ draft: ArticleDraft) throws -> String {
        let url = folder.appendingPathComponent("\(draft.id)-\(UUID()).qpstory")
        try JSONEncoder().encode(SharedStory(draft)).write(to: url, options: .atomic)
        return url.lastPathComponent
    }
    func read(excluding seen: Set<String>) throws -> [Entry] {
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey,.isRegularFileKey,.isSymbolicLinkKey], options: .skipsHiddenFiles)
        var entries: [Entry] = []
        for file in files where file.pathExtension == "qpstory" && !seen.contains(file.lastPathComponent) {
            let info = try file.resourceValues(forKeys: [.contentModificationDateKey,.isRegularFileKey,.isSymbolicLinkKey])
            guard info.isRegularFile == true, info.isSymbolicLink != true else { continue }
            let document = try JSONDecoder().decode(SharedStory.self, from: Data(contentsOf:file))
            entries.append(Entry(url:file, saved:info.contentModificationDate ?? .distantPast,story:document))
        }
        return entries.sorted { $0.saved > $1.saved }
    }
}

extension AppState {
    func chooseExchange() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false
        panel.message = "Choose a private synced folder. Its members can read the stories you send."
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        desk.exchangeFolder = folder.path
        saveStateImmediately()
        refreshExchange()
    }
    func refreshExchange() {
        guard paidTools, let path = desk.exchangeFolder else { return }
        let seen = desk.seenSnapshots ?? []
        Task {
            do {
                let entries = try await Task.detached(priority:.utility) {
                    try Exchange(folder:URL(fileURLWithPath:path)).read(excluding:seen)
                }.value
                if desk.exchangeFolder == path { inbox = entries.filter { desk.seenSnapshots?.contains($0.id) != true } }
            } catch { errorToast = error.localizedDescription }
        }
    }
    func share(_ draft:ArticleDraft) {
        guard paidTools, let path = desk.exchangeFolder else { return }
        do {
            let name = try Exchange(folder: URL(fileURLWithPath:path)).send(draft)
            acknowledge(name)
            showToast("Snapshot saved to shared folder")
        } catch { errorToast = error.localizedDescription }
    }
    func acknowledge(_ name:String) {
        if desk.seenSnapshots == nil { desk.seenSnapshots = [] }
        desk.seenSnapshots?.insert(name)
        inbox.removeAll { $0.id == name }
        saveStateImmediately()
    }
    func review(_ payload:SharedStory) {
        var next = payload.story(site:activeSite?.id)
        if let existing = draft(for:payload.id) {
            next.id = existing.id
            compareWith(next,base:existing)
        } else {
            if !desk.trash.contains(where:{ $0.id == payload.id }) { next.id = payload.id }
            addStory(next)
        }
    }
}

actor UploadCache {
    static let shared = UploadCache()
    struct Entry {
        let id: Int
        let source: String
        let time = Date()
    }
    private var entries: [String: Entry] = [:]
    func get(_ key:String) -> Entry? {
        guard let item = entries[key], item.time.timeIntervalSinceNow > -1800 else { return nil }
        return item
    }
    func put(_ key:String,id:Int,source:String) {
        entries = entries.filter { $0.value.time.timeIntervalSinceNow > -1800 }
        entries[key] = Entry(id:id,source:source)
    }
}
