import AppKit
import Foundation

/// OTA update metadata served by `https://wpoid.com/api/updates` (backed by Cloudflare R2 `updates.json`).
public struct AppUpdateInfo: Codable, Sendable, Equatable {
    public let ok: Bool?
    public let edition: String
    public let currentVersion: String
    public let latestVersion: String
    public let build: Int
    public let updateAvailable: Bool
    public let releasedAt: String?
    public let minOS: String?
    public let filename: String
    public let downloadUrl: String
    public let releaseNotesUrl: String
    public let notes: String
}

public enum UpdateServiceError: LocalizedError {
    case invalidEndpoint
    case missingProLicense
    case unauthorizedDownload(String)
    case downloadFailed(String)
    case invalidResponse

    public var errorDescription: String? {
        switch self {
        case .invalidEndpoint:
            return "Invalid update endpoint URL."
        case .missingProLicense:
            return "Enter your QuillPress Pro license key in Preferences → Pro License first to download Pro updates directly."
        case .unauthorizedDownload(let message):
            return message.isEmpty
                ? "License key could not be verified. Double-check your key from your Dodo Payments receipt."
                : message
        case .downloadFailed(let message):
            return "Could not download installer: \(message)"
        case .invalidResponse:
            return "Received an unexpected response from the update server."
        }
    }
}

private struct WorkerErrorBody: Decodable {
    let error: String?
}

/// Native macOS OTA update checker and authenticated Cloudflare R2 Pro installer downloader.
public enum UpdateService {
    private static let updatesEndpoint = "https://wpoid.com/api/updates"
    private static let proDownloadEndpoint = "https://wpoid.com/api/download-pro"
    private static let lastAutoCheckDefaultsKey = "quillpress.ota.lastAutoCheckTimestamp"

    public static var currentAppVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "1.0.0"
    }

    public static var shouldRunAutomaticCheck: Bool {
        let last = UserDefaults.standard.double(forKey: lastAutoCheckDefaultsKey)
        let twelveHours: TimeInterval = 12 * 60 * 60
        return Date().timeIntervalSince1970 - last >= twelveHours
    }

    public static func recordAutomaticCheckNow() {
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastAutoCheckDefaultsKey)
    }

    public static func checkForUpdates(edition: StudioEdition) async throws -> AppUpdateInfo {
        var comps = URLComponents(string: updatesEndpoint)
        comps?.queryItems = [
            URLQueryItem(name: "edition", value: edition == .pro ? "pro" : "core"),
            URLQueryItem(name: "current", value: currentAppVersion)
        ]
        guard let url = comps?.url else { throw UpdateServiceError.invalidEndpoint }

        var req = URLRequest(url: url)
        req.timeoutInterval = 15
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("QuillPress/\(currentAppVersion) (macOS)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw UpdateServiceError.invalidResponse
        }
        return try JSONDecoder().decode(AppUpdateInfo.self, from: data)
    }

    /// Downloads the verified `.dmg` into `~/Downloads/` and mounts/opens it via Finder.
    public static func downloadAndOpenInstaller(
        for info: AppUpdateInfo,
        edition: StudioEdition
    ) async throws -> URL {
        let targetURL: URL
        if edition == .pro {
            let savedKey = KeychainHelper.read(account: "quillpress.pro.license.key")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let savedInstance = KeychainHelper.read(account: "quillpress.pro.license.instanceId")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !savedKey.isEmpty else {
                throw UpdateServiceError.missingProLicense
            }
            guard let endpoint = URL(string: proDownloadEndpoint) else { throw UpdateServiceError.invalidEndpoint }
            return try await streamInstallerToDownloads(from: endpoint, preferredFilename: "QuillPress-Pro.dmg", key: savedKey, instance: savedInstance)
        } else {
            guard let built = URL(string: info.downloadUrl), built.scheme == "https", built.host == "github.com", built.path.hasPrefix("/arunpd/quillpress/releases/") else {
                throw UpdateServiceError.invalidEndpoint
            }
            targetURL = built
        }

        let filename = info.filename.isEmpty
            ? (edition == .pro ? "QuillPress-Pro-\(info.latestVersion).dmg" : "QuillPress-\(info.latestVersion).dmg")
            : info.filename
        return try await streamInstallerToDownloads(from: targetURL, preferredFilename: filename)
    }

    /// Extracts a clean Dodo license key even if the user accidentally copied extra email lines, spaces, or invisible Unicode chars.
    public static func sanitizeLicenseKey(_ raw: String) -> String {
        let stripped = raw
            .replacingOccurrences(of: "\u{200B}", with: "")
            .replacingOccurrences(of: "\u{200C}", with: "")
            .replacingOccurrences(of: "\u{200D}", with: "")
            .replacingOccurrences(of: "\u{FEFF}", with: "")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Prefer an exact UUID license key if present anywhere in pasted email text
        if let regex = try? NSRegularExpression(pattern: #"[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}"#),
           let match = regex.firstMatch(in: stripped, range: NSRange(stripped.startIndex..<stripped.endIndex, in: stripped)),
           let range = Range(match.range, in: stripped) {
            return String(stripped[range])
        }

        // Otherwise take the first non-empty token/line (handles custom key formats cleanly)
        if let firstLine = stripped.components(separatedBy: .newlines).first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
            let token = firstLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if let firstWord = token.split(whereSeparator: \.isWhitespace).first {
                return String(firstWord)
            }
            return token
        }
        return stripped
    }

    /// One-click Community Core → QuillPress Pro license handoff.
    /// Validates the Dodo Payments license key via `wpoid.com/api/download-pro`, saves the key into shared Keychain,
    /// downloads `QuillPress-Pro.dmg` to `~/Downloads/`, and opens the DMG installer automatically.
    public static func validateLicenseAndDownloadProDMG(licenseKey rawKey: String) async throws -> URL {
        let cleaned = sanitizeLicenseKey(rawKey)
        guard !cleaned.isEmpty else {
            throw UpdateServiceError.unauthorizedDownload("Please paste your Dodo Payments license key first.")
        }

        guard let url = URL(string: proDownloadEndpoint) else { throw UpdateServiceError.invalidEndpoint }
        let downloaded = try await streamInstallerToDownloads(from: url, preferredFilename: "QuillPress-Pro.dmg", key: cleaned)

        // Pre-populate shared Keychain so QuillPress Pro opens with the user's key ready to activate in 1 click
        if KeychainHelper.read(account:"quillpress.pro.license.instanceId").isEmpty &&
            KeychainHelper.read(account:"quillpress.pro.license.key").isEmpty {
            try KeychainHelper.requireSave(cleaned, account: "quillpress.pro.license.key")
        }
        return downloaded
    }

    private static func streamInstallerToDownloads(from url: URL, preferredFilename: String, key: String? = nil, instance: String = "") async throws -> URL {
        var req = URLRequest(url: url)
        if let key {
            req.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
            if !instance.isEmpty { req.setValue(instance, forHTTPHeaderField: "X-License-Instance") }
        }
        req.timeoutInterval = 120
        req.setValue("QuillPress/\(currentAppVersion) (macOS)", forHTTPHeaderField: "User-Agent")

        let (tempURL, response) = try await URLSession.shared.download(for: req)
        guard let http = response as? HTTPURLResponse else {
            try? FileManager.default.removeItem(at: tempURL)
            throw UpdateServiceError.invalidResponse
        }

        guard (200...299).contains(http.statusCode) else {
            let errData = (try? Data(contentsOf: tempURL)) ?? Data()
            try? FileManager.default.removeItem(at: tempURL)
            let msg = (try? JSONDecoder().decode(WorkerErrorBody.self, from: errData))?.error ?? ""
            if http.statusCode == 401 || http.statusCode == 403 {
                throw UpdateServiceError.unauthorizedDownload(msg)
            }
            throw UpdateServiceError.downloadFailed(msg.isEmpty ? "HTTP \(http.statusCode)" : msg)
        }

        let downloadsDir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let name = key == nil ? "QuillPress" : "QuillPress-Pro"
        let destination = downloadsDir.appendingPathComponent("\(name)-\(UUID().uuidString).dmg")
        try FileManager.default.moveItem(at: tempURL, to: destination)
        let verifier = Process()
        verifier.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        verifier.arguments = ["--verify", "--strict", "-R=anchor apple generic and certificate leaf[subject.OU] = \"NMZF4L6Z9S\"", destination.path]
        try verifier.run()
        verifier.waitUntilExit()
        guard verifier.terminationStatus == 0 else {
            try? FileManager.default.removeItem(at: destination)
            throw UpdateServiceError.downloadFailed("Unexpected installer signature.")
        }
        let finalDestination = destination
        _ = await MainActor.run {
            NSWorkspace.shared.open(finalDestination)
        }
        return finalDestination
    }
}
