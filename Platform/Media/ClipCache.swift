import Foundation
import Observation
import CryptoKit
import MandarinCore

enum ClipCacheError: Error, LocalizedError {
    case noMedia
    case badURL
    case hashMismatch
    case network
    case fileSystem

    var errorDescription: String? {
        switch self {
        case .noMedia: return "This clip has no media file. Text cards always work offline."
        case .badURL: return "The download link is not valid."
        case .hashMismatch: return "The download was damaged or changed. Please try again."
        case .network: return "Could not download the clip. Check your connection."
        case .fileSystem: return "Could not save the clip on this device."
        }
    }
}

/// Downloaded clip media, capped with least-recently-used eviction.
@MainActor
@Observable
final class ClipCache {
    private(set) var storedClipIDs: Set<String> = []
    private(set) var lastError: String?
    var cacheLimitBytes: Int64 {
        didSet { UserDefaults.standard.set(cacheLimitBytes, forKey: Self.limitKey) }
    }

    private static let limitKey = "mandarinloop.cache.limit.v1"
    private let root: URL
    private let contentBaseURL: URL?
    private let fileManager = FileManager.default

    init(contentBaseURL: URL?) {
        self.contentBaseURL = contentBaseURL
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        self.root = base.appendingPathComponent("MandarinLoop/Media", isDirectory: true)
        try? fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        let stored = (UserDefaults.standard.object(forKey: Self.limitKey) as? NSNumber)?.int64Value
        self.cacheLimitBytes = stored ?? 1_073_741_824
        refreshStored()
    }

    func localURL(for clip: Clip) -> URL? {
        let url = fileURL(for: clip.id)
        return fileManager.fileExists(atPath: url.path) ? url : nil
    }

    func isDownloaded(_ clip: Clip) -> Bool {
        localURL(for: clip) != nil
    }

    func download(_ clip: Clip) async throws -> URL {
        guard clip.media.kind == .video else { throw ClipCacheError.noMedia }
        guard let mediaURL = resolvedMediaURL(clip) else { throw ClipCacheError.badURL }
        do {
            let (temporary, response) = try await URLSession.shared.download(from: mediaURL)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw ClipCacheError.network
            }
            if let expected = clip.media.sha256, !expected.isEmpty {
                let data = try Data(contentsOf: temporary)
                guard Self.sha256(data) == expected.lowercased() else {
                    try? fileManager.removeItem(at: temporary)
                    throw ClipCacheError.hashMismatch
                }
            }
            let destination = fileURL(for: clip.id)
            try? fileManager.removeItem(at: destination)
            do {
                try fileManager.moveItem(at: temporary, to: destination)
            } catch {
                throw ClipCacheError.fileSystem
            }
            refreshStored()
            evictIfNeeded()
            return destination
        } catch let error as ClipCacheError {
            throw error
        } catch {
            throw ClipCacheError.network
        }
    }

    func delete(_ clipID: String) {
        try? fileManager.removeItem(at: fileURL(for: clipID))
        refreshStored()
    }

    func clear() {
        if let contents = try? fileManager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
            for url in contents {
                try? fileManager.removeItem(at: url)
            }
        }
        refreshStored()
    }

    func totalBytes() -> Int64 {
        guard let contents = try? fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.fileSizeKey]
        ) else { return 0 }
        var total: Int64 = 0
        for url in contents {
            let values = try? url.resourceValues(forKeys: [.fileSizeKey])
            total += Int64(values?.fileSize ?? 0)
        }
        return total
    }

    private func evictIfNeeded() {
        guard cacheLimitBytes > 0, totalBytes() > cacheLimitBytes else { return }
        let contents = (try? fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey]
        )) ?? []
        let ordered = contents.sorted { lhs, rhs in
            let left = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            let right = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            return left < right
        }
        for url in ordered {
            guard totalBytes() > cacheLimitBytes else { break }
            try? fileManager.removeItem(at: url)
        }
        refreshStored()
    }

    private func refreshStored() {
        let contents = (try? fileManager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        storedClipIDs = Set(contents.map { $0.deletingPathExtension().lastPathComponent })
    }

    private func fileURL(for clipID: String) -> URL {
        root.appendingPathComponent("\(clipID).mp4")
    }

    private func resolvedMediaURL(_ clip: Clip) -> URL? {
        guard let raw = clip.media.url, !raw.isEmpty else { return nil }
        if let absolute = URL(string: raw), absolute.scheme != nil {
            return absolute.scheme == "https" ? absolute : nil
        }
        return contentBaseURL?.appendingPathComponent(raw)
    }

    private static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
