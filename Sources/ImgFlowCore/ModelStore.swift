import Foundation
import Security

public struct CachedModelStatus: Identifiable, Sendable {
    public let id: String
    public let modelKey: String
    public let name: String
    public let subtitle: String
    public let categoryTag: String
    public let recommendedMinRAMGB: Int
    public let isInstalled: Bool
    public let sizeBytes: Int64
    public let cachePath: URL?

    public var formattedSize: String {
        guard sizeBytes > 0 else { return "Not downloaded" }
        return ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }
}

public struct ModelStore: Sendable {
    private static let keychainService = "com.kplumlee.imgflowstudio.hf-token"
    private static let keychainAccount = "huggingface"

    public init() {}

    /// Picks the best default HF model cache directory on this Mac:
    /// 1. `/Volumes/4TB/Models/huggingface` if mounted and present
    /// 2. `~/Library/Application Support/ImgFlow Studio/Models` (self-contained default for shared Macs)
    public static func defaultCacheDirectory() -> URL {
        let external = URL(fileURLWithPath: "/Volumes/4TB/Models/huggingface", isDirectory: true)
        if FileManager.default.fileExists(atPath: external.path) {
            return external
        }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("ImgFlow Studio/Models", isDirectory: true)
    }

    public func scanInstalledModels(in cacheRoot: URL) -> [CachedModelStatus] {
        let hubDir = cacheRoot.appendingPathComponent("hub", isDirectory: true)
        let entries = (try? FileManager.default.contentsOfDirectory(
            at: hubDir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )) ?? []

        var results: [CachedModelStatus] = []

        for model in GenerationModel.allCases {
            let match = entries.first { dir in
                let lower = dir.lastPathComponent.lowercased()
                return model.cacheMatchTokens.contains { lower.contains($0.lowercased()) }
            }
            let bytes = match.map { directorySize($0) } ?? 0
            results.append(CachedModelStatus(
                id: "gen:\(model.rawValue)",
                modelKey: model.rawValue,
                name: model.displayName,
                subtitle: model.summary,
                categoryTag: model.categoryTag,
                recommendedMinRAMGB: model.recommendedMinRAMGB,
                isInstalled: bytes > 100_000_000,
                sizeBytes: bytes,
                cachePath: match
            ))
        }

        for up in UpscalerModel.allCases {
            let match = entries.first { dir in
                let lower = dir.lastPathComponent.lowercased()
                return up.cacheMatchTokens.contains { lower.contains($0.lowercased()) }
            }
            let (isPresent, bytes): (Bool, Int64)
            if let match {
                let marker = up == .seedvr2_7b ? "7b" : "3b"
                let hasVariant = containsFilenameToken(marker, in: match)
                if hasVariant {
                    let sz = directorySize(match)
                    isPresent = sz > 100_000_000
                    bytes = sz
                } else {
                    isPresent = false
                    bytes = 0
                }
            } else {
                isPresent = false
                bytes = 0
            }
            results.append(CachedModelStatus(
                id: "up:\(up.rawValue)",
                modelKey: up.rawValue,
                name: up.displayName,
                subtitle: "Diffusion super-resolution & fine-texture restoration upscaler.",
                categoryTag: "Upscaler",
                recommendedMinRAMGB: up.recommendedMinRAMGB,
                isInstalled: isPresent,
                sizeBytes: bytes,
                cachePath: isPresent ? match : nil
            ))
        }

        return results
    }

    /// Safely deletes a cached model directory inside `cacheRoot/hub` to reclaim disk space.
    public func deleteCachedModel(at modelDir: URL, inside cacheRoot: URL) throws {
        let canonicalRoot = cacheRoot.appendingPathComponent("hub", isDirectory: true).standardizedFileURL.path
        let canonicalTarget = modelDir.standardizedFileURL.path
        guard canonicalTarget.hasPrefix(canonicalRoot + "/"), canonicalTarget != canonicalRoot else {
            throw NSError(domain: "ImgFlowModelStore", code: 1, userInfo: [NSLocalizedDescriptionKey: "Refused to delete path outside Hugging Face hub cache."])
        }
        try FileManager.default.removeItem(at: modelDir)
    }

    public func totalCacheSize(in cacheRoot: URL) -> Int64 {
        directorySize(cacheRoot)
    }

    public func freeDiskSpaceBytes(at url: URL) -> Int64? {
        let vals = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return vals?.volumeAvailableCapacityForImportantUsage
    }

    private func containsFilenameToken(_ token: String, in url: URL) -> Bool {
        let fm = FileManager.default
        let snapshots = url.appendingPathComponent("snapshots", isDirectory: true)
        guard let enumerator = fm.enumerator(at: snapshots, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return false
        }
        let needle = token.lowercased()
        for case let fileURL as URL in enumerator {
            if fileURL.lastPathComponent.lowercased().contains(needle) {
                return true
            }
        }
        return false
    }

    private func directorySize(_ url: URL) -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey],
            options: []
        ) else { return 0 }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let vals = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey]),
                  vals.isRegularFile == true,
                  vals.isSymbolicLink != true,
                  let sz = vals.fileSize else { continue }
            total += Int64(sz)
        }
        return total
    }

    // MARK: - Hugging Face Token (Keychain)

    public func loadHFToken() -> String? {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: Self.keychainService,
            kSecAttrAccount: Self.keychainAccount,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func saveHFToken(_ token: String) throws {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: Self.keychainService,
            kSecAttrAccount: Self.keychainAccount
        ]
        SecItemDelete(query as CFDictionary)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else { return }
        var attrs = query
        attrs[kSecValueData] = data
        let status = SecItemAdd(attrs as CFDictionary, nil)
        if status != errSecSuccess {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }
}
