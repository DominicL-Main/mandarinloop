import Foundation
import CryptoKit
import MandarinCore

enum ContentNetError: Error, LocalizedError {
    case invalidBaseURL
    case invalidManifest
    case unsupportedURL
    case network
    case hashMismatch
    case sizeMismatch
    case fileSystem

    var errorDescription: String? {
        switch self {
        case .invalidBaseURL: return "The content host must be an HTTPS URL."
        case .invalidManifest: return "The content manifest could not be read."
        case .unsupportedURL: return "The pack link is not HTTPS."
        case .network: return "Could not reach the content host. The bundled lessons still work."
        case .hashMismatch: return "The downloaded pack was damaged or changed. It was rejected."
        case .sizeMismatch: return "The downloaded pack has the wrong size. It was rejected."
        case .fileSystem: return "Could not store the downloaded pack."
        }
    }
}

/// Reads the optional static-host manifest. A failure here never blocks the
/// bundled seed: callers keep using ContentStore's local content.
final class ManifestClient {
    let baseURL: URL

    init?(baseURLString: String) {
        let trimmed = baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              url.scheme?.lowercased() == "https",
              url.host != nil else { return nil }
        self.baseURL = url
    }

    func fetchManifest() async throws -> ContentManifest {
        var request = URLRequest(url: baseURL.appendingPathComponent("manifest.json"))
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ContentNetError.network
        }
        guard let manifest = try? JSONDecoder().decode(ContentManifest.self, from: data),
              manifest.schema >= 1,
              !manifest.packs.isEmpty else {
            throw ContentNetError.invalidManifest
        }
        return manifest
    }

    func resolvedURL(for relative: String) throws -> URL {
        if let absolute = URL(string: relative), absolute.scheme != nil {
            guard absolute.scheme?.lowercased() == "https" else { throw ContentNetError.unsupportedURL }
            return absolute
        }
        var root = baseURL.absoluteString
        while root.hasSuffix("/") { root.removeLast() }
        var path = relative
        while path.hasPrefix("/") { path.removeFirst() }
        guard let url = URL(string: root + "/" + path), url.scheme?.lowercased() == "https" else {
            throw ContentNetError.unsupportedURL
        }
        return url
    }

    func downloadPack(_ pack: ManifestPack) async throws -> Data {
        let url = try resolvedURL(for: pack.url)
        var request = URLRequest(url: url)
        request.timeoutInterval = 60
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ContentNetError.network
        }
        if !pack.sha256.isEmpty {
            guard Self.sha256(data) == pack.sha256.lowercased() else { throw ContentNetError.hashMismatch }
        }
        if pack.bytes > 0, data.count != pack.bytes {
            throw ContentNetError.sizeMismatch
        }
        return data
    }

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

/// Downloads a pack with a simple byte-range resume. Partial bytes are kept in
/// the app's cache; a damaged final file is deleted and rejected.
final class PackDownloader {
    private let directory: URL
    private let fileManager = FileManager.default

    init(directory: URL? = nil) {
        let base = directory
            ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.directory = base.appendingPathComponent("MandarinLoop/Packs", isDirectory: true)
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
    }

    func download(_ pack: ManifestPack, baseURL: URL) async throws -> URL {
        let url: URL
        if let absolute = URL(string: pack.url), absolute.scheme != nil {
            guard absolute.scheme?.lowercased() == "https" else { throw ContentNetError.unsupportedURL }
            url = absolute
        } else {
            var root = baseURL.absoluteString
            while root.hasSuffix("/") { root.removeLast() }
            var path = pack.url
            while path.hasPrefix("/") { path.removeFirst() }
            guard let resolved = URL(string: root + "/" + path) else { throw ContentNetError.unsupportedURL }
            url = resolved
        }

        let destination = directory.appendingPathComponent("\(pack.id)-\(pack.version).json.gz")
        let partial = destination.appendingPathExtension("partial")
        var existing = (try? Data(contentsOf: partial)) ?? Data()

        var request = URLRequest(url: url)
        request.timeoutInterval = 60
        if !existing.isEmpty {
            request.setValue("bytes=\(existing.count)-", forHTTPHeaderField: "Range")
        }
        let (temporary, response) = try await URLSession.shared.download(for: request)
        guard let http = response as? HTTPURLResponse else { throw ContentNetError.network }
        let incoming = try Data(contentsOf: temporary)
        if http.statusCode == 206 {
            existing.append(incoming)
        } else if (200..<300).contains(http.statusCode) {
            existing = incoming
        } else if http.statusCode == 416, !existing.isEmpty {
            // The partial is already complete; verify below.
        } else {
            throw ContentNetError.network
        }

        do {
            try existing.write(to: partial, options: .atomic)
        } catch {
            throw ContentNetError.fileSystem
        }
        if !pack.sha256.isEmpty, ManifestClient.sha256(existing) != pack.sha256.lowercased() {
            try? fileManager.removeItem(at: partial)
            throw ContentNetError.hashMismatch
        }
        if pack.bytes > 0, existing.count != pack.bytes {
            throw ContentNetError.sizeMismatch
        }
        do {
            try? fileManager.removeItem(at: destination)
            try fileManager.moveItem(at: partial, to: destination)
            return destination
        } catch {
            throw ContentNetError.fileSystem
        }
    }

    func downloadMedia(_ media: ManifestMedia, baseURL: URL, filename: String) async throws -> URL {
        var request = URLRequest(url: try resolved(media.url, baseURL: baseURL))
        request.timeoutInterval = 120
        let (temporary, response) = try await URLSession.shared.download(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ContentNetError.network
        }
        let data = try Data(contentsOf: temporary)
        guard ManifestClient.sha256(data) == media.sha256.lowercased() else {
            throw ContentNetError.hashMismatch
        }
        let destination = directory.appendingPathComponent(filename)
        do {
            try? fileManager.removeItem(at: destination)
            try fileManager.moveItem(at: temporary, to: destination)
            return destination
        } catch {
            throw ContentNetError.fileSystem
        }
    }

    private func resolved(_ path: String, baseURL: URL) throws -> URL {
        if let absolute = URL(string: path), absolute.scheme != nil {
            guard absolute.scheme?.lowercased() == "https" else { throw ContentNetError.unsupportedURL }
            return absolute
        }
        var root = baseURL.absoluteString
        while root.hasSuffix("/") { root.removeLast() }
        var clean = path
        while clean.hasPrefix("/") { clean.removeFirst() }
        guard let url = URL(string: root + "/" + clean) else { throw ContentNetError.unsupportedURL }
        return url
    }
}
