import Foundation
import CryptoKit
import Darwin

struct StudioError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

enum DeskPanel: String, Identifiable, CaseIterable {
    case library = "Library", compare = "Compare", tools = "Editing", calendar = "Planner", insights = "Insights", newsroom = "Newsroom"
    var id: String { rawValue }
}

struct DeskData: Codable, Sendable {
    var history: [String:[ArticleDraft]] = [:]
    var trash: [ArticleDraft] = []
    var profiles: [String:String] = [:]
    var metrics: [String:Int] = [:]
    var shortcuts: [String:String] = [:]
    var exchangeFolder: String?
    var savedStories: [NewsWireItem]?
    var seenSnapshots: Set<String>?
    var autoUpdates = false

}

final class LibraryStore: @unchecked Sendable {
    let dir: URL
    var main: URL { dir.appendingPathComponent("studio-state.json") }
    var backup: URL { dir.appendingPathComponent("previous.json") }
    private let fd: Int32
    private let queue = DispatchQueue(label: "org.quillpress.library")
    init(_ dir: URL) throws {
        self.dir = dir
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        fd = open(dir.appendingPathComponent(".lock").path, O_EXLOCK | O_NONBLOCK | O_CREAT | O_RDWR, 0o600)
        guard fd >= 0 else { throw StudioError("Cannot lock this library. Close the other Studio edition or check folder permissions, then reopen.") }
    }
    deinit { if fd >= 0 { close(fd) } }
    func load() throws -> PersistedStudioState? {
        guard FileManager.default.fileExists(atPath: main.path) else {
            if FileManager.default.fileExists(atPath: backup.path) { throw StudioError("Library missing. Restore the previous copy.") }
            return nil
        }
        return try JSONDecoder().decode(PersistedStudioState.self, from: Data(contentsOf: main))
    }
    func recover() throws {
        try queue.sync {
            let data = try Data(contentsOf: backup)
            _ = try JSONDecoder().decode(PersistedStudioState.self, from: data)
            if FileManager.default.fileExists(atPath: main.path) {
                try FileManager.default.copyItem(at: main, to: dir.appendingPathComponent("recovery-\(UUID()).json"))
            }
            try data.write(to: main, options: .atomic)
        }
    }
    func write(_ state: PersistedStudioState) -> String? { queue.sync { commit(state) } }
    func enqueue(_ state: PersistedStudioState, completion: @escaping @Sendable (String?) -> Void) {
        queue.async { completion(self.commit(state)) }
    }
    private func commit(_ state: PersistedStudioState) -> String? {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let bytes = try encoder.encode(state)
            if FileManager.default.fileExists(atPath: main.path) {
                let previous = try Data(contentsOf: main, options: .mappedIfSafe)
                if previous == bytes { return nil }
                try previous.write(to: backup, options: .atomic)
            }
            try bytes.write(to: main, options: .atomic)
            return nil
        } catch { return "Save failed. " + error.localizedDescription }
    }
}

extension ArticleDraft {
    var fingerprint: String {
        var fields = [tagIDs?.description ?? "",authorID?.description ?? "",title, slug, excerpt, htmlBody, keyTakeaways, spotlightFact, metaDescription, categoryIds.description,
                      featuredImageLocalPath ?? "", featuredImageAlt, String(featuredMediaId ?? 0), remoteFeaturedImageURL ?? "",
                      endSummary, String(includeEndSummary)]
        // Preserve all 1.2 sync fingerprints unless a new field is used.
        if let credit = imageCredit, !credit.isEmpty { fields.append("credit:" + credit) }
        if clearRemoteCover == true { fields.append("remove-cover") }
        return Data(SHA256.hash(data: (try? JSONEncoder().encode(fields)) ?? Data())).base64EncodedString()
    }
    var changed: Bool { syncedHash != fingerprint }
    mutating func disconnect() {
        authorID = nil; tagIDs = nil; remoteRevision = nil; remoteWPId = nil; publishedURL = nil; syncedHash = nil
        scheduledDate = nil; status = .localDraft; remoteModified = nil
        queued = nil; outcomeUnknown = nil
    }
    func bound(to site: UUID) throws -> ArticleDraft {
        guard siteId == site || (siteId == nil && remoteWPId == nil) else {
            throw StudioError("Destination mismatch. Copy this story to the other blog first.")
        }
        var copy = self
        copy.siteId = site
        return copy
    }
    func adoptingLocalIdentity(_ local: ArticleDraft) -> ArticleDraft {
        var next = self
        next.id = local.id; next.assignment = local.assignment; next.notes = local.notes
        next.stage = local.stage; next.queued = local.queued
        next.sourceURL = local.sourceURL; next.sourceName = local.sourceName
        return next
    }
}

extension AppState {
    func checkpoint(_ draft: ArticleDraft, force: Bool = false) {
        if !force, let last = lastCheckpoint[draft.id], Date().timeIntervalSince(last) < 45 { return }
        let key = draft.id.uuidString
        var items = desk.history[key] ?? []
        if items.first == draft { return }
        items.insert(draft, at: 0)
        desk.history[key] = Array(items.prefix(20))
        lastCheckpoint[draft.id] = Date()
    }
    func openStory(_ story: ArticleDraft) {
        resetWorkspace()
        if let site = story.siteId, sites.contains(where: { $0.id == site }) { activeSiteId = site }
        selectedSection = [.published,.privatePost].contains(story.status) ? .published : story.status == .scheduled ? .scheduled : .drafts
        selectedDraftId = story.id
        triggerEditorRevision += 1
        deskPanel = nil
    }
    func restoreTrash(_ story: ArticleDraft) {
        guard draft(for: story.id) == nil else { return }
        desk.trash.removeAll { $0.id == story.id }
        drafts.insert(story, at: 0)
        openStory(story)
        saveStateImmediately()
    }
    func recoverLibrary() {
        do {
            guard let store else { return }
            try store.recover()
            if let saved = try store.load() { loadState(saved); blocked = nil; refreshCredentialCache() }
        } catch { blocked = error.localizedDescription }
    }
}

extension LibraryStore {
    // The v1.0 library has no desk section. Keep a separate rollback copy outside
    // the rotating save history. Never activate a seat or rewrite media on upgrade.
    func loadForUpgrade(saveSecret: (String, String) throws -> Void = { value, account in
        try KeychainHelper.requireSave(value, account: account)
    }) throws -> PersistedStudioState? {
        guard let state = try load() else { return nil }
        let bytes = try Data(contentsOf: main)
        guard let raw = try JSONSerialization.jsonObject(with: bytes) as? [String:Any],
              raw["desk"] == nil else { return state }
        let fm = FileManager.default
        let digest = SHA256.hash(data:bytes).map { String(format:"%02x",$0) }.joined()
        let snapshot = dir.appendingPathComponent("before-1.2-" + digest)
        let copy = snapshot.appendingPathComponent(main.lastPathComponent)
        if !fm.fileExists(atPath:snapshot.path) {
            let temp = dir.appendingPathComponent(".upgrade-" + UUID().uuidString)
            try fm.createDirectory(at:temp,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
            defer { try? fm.removeItem(at:temp) }
            for file in try fm.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil,options:.skipsHiddenFiles)
                where !file.lastPathComponent.hasPrefix("before-1.2-") {
                try fm.copyItem(at:file,to:temp.appendingPathComponent(file.lastPathComponent))
            }
            try fm.moveItem(at:temp,to:snapshot)
        }
        guard try Data(contentsOf:copy) == bytes, try Data(contentsOf:main) == bytes else {
            throw StudioError("Backup verification failed. Quit older QuillPress versions and check the library before retrying.")
        }
        if let providers = raw["oauthSettingsByProvider"] as? [String:[String:Any]] {
            for (provider,settings) in providers {
                if let value = settings["clientSecret"] as? String, !value.isEmpty {
                    try saveSecret(value,"oauth.secret." + provider)
                }
            }
        }
        return state
    }
}
