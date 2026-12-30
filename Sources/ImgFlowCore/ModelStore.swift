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
    public let isVideoModel: Bool
    public let sizeBytes: Int64
    public let cachePath: URL?
    public let sharesCacheWithOtherVariant: Bool

    public var formattedSize: String {
        guard sizeBytes > 0 else { return "Not downloaded" }
        return ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }
}

public struct CacheScanSummary: Sendable {
    public let models: [CachedModelStatus]
    public let totalCacheBytes: Int64
    public let freeDiskBytes: Int64?
}

public struct ModelStore: Sendable {
    private static let keychainService = "com.kplumlee.imgflowstudio.hf-token"
    private static let keychainAccount = "huggingface"

    public init() {}

    public static func defaultCacheDirectory() -> URL {
        let external = URL(fileURLWithPath: "/Volumes/4TB/Models/huggingface", isDirectory: true)
        if FileManager.default.fileExists(atPath: external.path) {
            return external
        }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("ImgFlow Studio/Models", isDirectory: true)
    }

    /// Single-pass cache scan that sizes each HF hub directory once and returns models, total size, and free space.
    public func scanCache(in cacheRoot: URL) -> CacheScanSummary {
        let hubDir = cacheRoot.appendingPathComponent("hub", isDirectory: true)
        let entries = (try? FileManager.default.contentsOfDirectory(
            at: hubDir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )) ?? []

        // Compute each hub directory's size once.
        var dirSizes: [URL: Int64] = [:]
        var totalBytes: Int64 = 0
        for entry in entries {
            let sz = directorySize(entry)
            dirSizes[entry] = sz
            totalBytes += sz
        }

        func bestMatch(for tokens: [String], excluding: [String] = []) -> (url: URL?, totalBytes: Int64) {
            let matched = entries.filter { dir in
                let lower = dir.lastPathComponent.lowercased()
                let hitsToken = tokens.contains { lower.contains($0.lowercased()) }
                let hitsExcl = excluding.contains { lower.contains($0.lowercased()) }
                return hitsToken && !hitsExcl
            }
            let sum = matched.reduce(Int64(0)) { $0 + (dirSizes[$1] ?? 0) }
            let largest = matched.max { (dirSizes[$0] ?? 0) < (dirSizes[$1] ?? 0) }
            return (largest, sum)
        }

        var results: [CachedModelStatus] = []

        for model in GenerationModel.allCases {
            let exclude = model == .qwenImage21 ? ["turbo"] : []
            let match = bestMatch(for: model.cacheMatchTokens, excluding: exclude)
            results.append(CachedModelStatus(
                id: "gen:\(model.rawValue)",
                modelKey: model.rawValue,
                name: model.displayName,
                subtitle: model.summary,
                categoryTag: model.categoryTag,
                recommendedMinRAMGB: model.recommendedMinRAMGB,
                isInstalled: match.totalBytes > 100_000_000,
                isVideoModel: false,
                sizeBytes: match.totalBytes,
                cachePath: match.totalBytes > 100_000_000 ? match.url : nil,
                sharesCacheWithOtherVariant: false
            ))
        }

        // SeedVR2-7B and SeedVR2-3B share `models--numz--SeedVR2_comfyUI`. Check exact regular filenames (not commit SHA dirs).
        let seedDir = entries.first { $0.lastPathComponent.lowercased().contains("seedvr2_comfyui") }
        let has7B = seedDir.map { containsRegularFile(matching: "seedvr2_ema_7b", in: $0) } ?? false
        let has3B = seedDir.map { containsRegularFile(matching: "seedvr2_ema_3b", in: $0) } ?? false
        let seedSize = seedDir.flatMap { dirSizes[$0] } ?? 0

        for up in UpscalerModel.allCases {
            let variantPresent = (up == .seedvr2_7b ? has7B : has3B) && seedSize > 100_000_000
            results.append(CachedModelStatus(
                id: "up:\(up.rawValue)",
                modelKey: up.rawValue,
                name: up.displayName,
                subtitle: "Diffusion super-resolution & fine-texture restoration upscaler.",
                categoryTag: "Upscaler",
                recommendedMinRAMGB: up.recommendedMinRAMGB,
                isInstalled: variantPresent,
                isVideoModel: false,
                sizeBytes: variantPresent ? seedSize : 0,
                cachePath: variantPresent ? seedDir : nil,
                sharesCacheWithOtherVariant: variantPresent && has7B && has3B
            ))
        }

        for inp in InpaintModel.allCases {
            let match = bestMatch(for: inp.cacheMatchTokens)
            results.append(CachedModelStatus(
                id: "inp:\(inp.rawValue)",
                modelKey: inp.rawValue,
                name: inp.displayName,
                subtitle: inp.summary,
                categoryTag: "Inpaint",
                recommendedMinRAMGB: inp.recommendedMinRAMGB,
                isInstalled: match.totalBytes > 100_000_000,
                isVideoModel: false,
                sizeBytes: match.totalBytes,
                cachePath: match.totalBytes > 100_000_000 ? match.url : nil,
                sharesCacheWithOtherVariant: false
            ))
        }

        for vid in VideoModel.allCases {
            let match = bestMatch(for: vid.cacheMatchTokens)
            results.append(CachedModelStatus(
                id: "vid:\(vid.rawValue)",
                modelKey: vid.rawValue,
                name: vid.displayName,
                subtitle: vid.summary,
                categoryTag: "Video · \(vid.categoryTag)",
                recommendedMinRAMGB: vid.recommendedMinRAMGB,
                isInstalled: match.totalBytes > 100_000_000,
                isVideoModel: true,
                sizeBytes: match.totalBytes,
                cachePath: match.totalBytes > 100_000_000 ? match.url : nil,
                sharesCacheWithOtherVariant: false
            ))
        }

        return CacheScanSummary(
            models: results,
            totalCacheBytes: totalBytes,
            freeDiskBytes: freeDiskSpaceBytes(at: cacheRoot)
        )
    }

    public func scanInstalledModels(in cacheRoot: URL) -> [CachedModelStatus] {
        scanCache(in: cacheRoot).models
    }

    /// Safely deletes a cached model directory inside `cacheRoot/hub` after resolving symlinks.
    public func deleteCachedModel(at modelDir: URL, inside cacheRoot: URL) throws {
        let canonicalRoot = cacheRoot.appendingPathComponent("hub", isDirectory: true)
            .resolvingSymlinksInPath().standardizedFileURL.path
        let canonicalTarget = modelDir.resolvingSymlinksInPath().standardizedFileURL.path
        guard canonicalTarget.hasPrefix(canonicalRoot + "/"), canonicalTarget != canonicalRoot else {
            throw NSError(domain: "ImgFlowModelStore", code: 1, userInfo: [NSLocalizedDescriptionKey: "Refused to delete path outside Hugging Face hub cache."])
        }
        try FileManager.default.removeItem(at: modelDir)
    }

    public func freeDiskSpaceBytes(at url: URL) -> Int64? {
        let vals = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return vals?.volumeAvailableCapacityForImportantUsage
    }

    private func containsRegularFile(matching substring: String, in url: URL) -> Bool {
        let fm = FileManager.default
        let snapshots = url.appendingPathComponent("snapshots", isDirectory: true)
        guard let enumerator = fm.enumerator(
            at: snapshots,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return false }
        let needle = substring.lowercased()
        for case let fileURL as URL in enumerator {
            let isDir = (try? fileURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if !isDir && fileURL.lastPathComponent.lowercased().contains(needle) {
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
