import Foundation
import CryptoKit

public struct SnapshotResult: Sendable {
    public var url: URL
    public var manifest: SnapshotManifest
}

public final class BackupService {
    private let env: AppEnvironment
    private let pool: DatabasePool
    private let settings: SettingsService

    public init(env: AppEnvironment, pool: DatabasePool, settings: SettingsService) {
        self.env = env
        self.pool = pool
        self.settings = settings
    }

    private var timestamp: String {
        DateUtils.format(Date(), format: "yyyyMMdd-HHmmss")
    }

    public func createSnapshot(destination: URL? = nil) throws -> SnapshotResult {
        let dir = destination ?? env.backupsURL.appendingPathComponent("GrowthOS-\(timestamp)-\(UUIDv7.generate().prefix(6))", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dbURL = dir.appendingPathComponent("growthos.sqlite")
        do {
            try pool.read { db in try db.backup(to: dbURL.path) }
            try copyAttachments(to: dir.appendingPathComponent("attachments", isDirectory: true))

            var files: [SnapshotManifest.FileDigest] = []
            let dbDigest = try Self.digest(of: dbURL)
            files.append(dbDigest)
            let attachmentFiles = try Self.files(in: dir.appendingPathComponent("attachments", isDirectory: true))
            for file in attachmentFiles {
                files.append(try Self.digest(of: file, relativeTo: dir))
            }
            let schemaVersion = try pool.read { db in try db.schemaVersion() }
            let manifest = SnapshotManifest(schemaVersion: schemaVersion, createdAt: Date(), files: files, appVersion: AppEnvironment.appVersion)
            try Self.writeManifest(manifest, to: dir.appendingPathComponent("manifest.json"))
            try pruneOldSnapshots(keep: max(1, settings.int("backup_retention") ?? 14))
            return SnapshotResult(url: dir, manifest: manifest)
        } catch {
            try? FileManager.default.removeItem(at: dir)
            throw error
        }
    }

    public func verify(snapshot: URL) throws -> SnapshotManifest {
        let manifestURL = snapshot.appendingPathComponent("manifest.json")
        guard let data = try? Data(contentsOf: manifestURL) else {
            throw DomainError.validation("快照缺少 manifest.json")
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let manifest = try? decoder.decode(SnapshotManifest.self, from: data) else {
            throw DomainError.validation("manifest.json 无法解析")
        }
        guard manifest.schemaVersion <= Migrator.latestVersion else {
            throw DomainError.validation("快照来自更新版本（schema \(manifest.schemaVersion)），请升级应用后再恢复")
        }
        for file in manifest.files {
            let url = snapshot.appendingPathComponent(file.path)
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw DomainError.validation("快照缺少文件：\(file.path)")
            }
            let digest = try Self.digest(of: url)
            guard digest.sha256 == file.sha256 else {
                throw DomainError.validation("文件哈希不匹配：\(file.path)")
            }
        }
        let dbURL = snapshot.appendingPathComponent("growthos.sqlite")
        let tempDB = try Database(path: dbURL.path)
        defer { tempDB.close() }
        let integrity = try tempDB.integrityCheck()
        guard integrity == "ok" else { throw DomainError.validation("快照数据库完整性检查失败：\(integrity)") }
        guard try tempDB.foreignKeyViolations() == 0 else { throw DomainError.validation("快照存在外键损坏") }
        return manifest
    }

    /// 先验证，再把当前资料库移入 pre-restore 目录，原子替换后重新打开。
    public func restore(snapshot: URL) throws {
        let manifest = try verify(snapshot: snapshot)
        let preRestore = env.backupsURL.appendingPathComponent("pre-restore-\(timestamp)", isDirectory: true)
        try FileManager.default.createDirectory(at: preRestore, withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: env.databaseURL.path) {
            try FileManager.default.copyItem(at: env.databaseURL, to: preRestore.appendingPathComponent("growthos.sqlite"))
        }

        pool.closeDatabase()
        do {
            let sourceDB = snapshot.appendingPathComponent("growthos.sqlite")
            for suffix in ["", "-wal", "-shm"] {
                let url = URL(fileURLWithPath: env.databaseURL.path + suffix)
                try? FileManager.default.removeItem(at: url)
            }
            try FileManager.default.copyItem(at: sourceDB, to: env.databaseURL)

            let snapshotAttachments = snapshot.appendingPathComponent("attachments", isDirectory: true)
            if FileManager.default.fileExists(atPath: snapshotAttachments.path) {
                if FileManager.default.fileExists(atPath: env.attachmentsURL.path) {
                    try? FileManager.default.removeItem(at: env.attachmentsURL)
                }
                try FileManager.default.createDirectory(at: env.attachmentsURL, withIntermediateDirectories: true)
                for file in try Self.files(in: snapshotAttachments) {
                    let relative = file.path.replacingOccurrences(of: snapshotAttachments.path + "/", with: "")
                    let target = env.attachmentsURL.appendingPathComponent(relative)
                    try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try FileManager.default.copyItem(at: file, to: target)
                }
            }
            try pool.reopenDatabase()
            guard try pool.read({ db in try db.schemaVersion() }) == manifest.schemaVersion else {
                throw DomainError.storage("恢复后 schema 版本不一致")
            }
            guard try pool.read({ db in try db.integrityCheck() }) == "ok" else {
                throw DomainError.storage("恢复后完整性检查失败")
            }
        } catch {
            // 回滚到 pre-restore 副本
            try? FileManager.default.removeItem(at: env.databaseURL)
            try? FileManager.default.copyItem(at: preRestore.appendingPathComponent("growthos.sqlite"), to: env.databaseURL)
            try? pool.reopenDatabase()
            throw DomainError.storage("恢复失败，已回滚：\((error as? LocalizedError)?.errorDescription ?? "\(error)")")
        }
    }

    public func snapshots() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: env.backupsURL, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("GrowthOS-") }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    private func pruneOldSnapshots(keep: Int) throws {
        let list = snapshots()
        guard list.count > keep else { return }
        for url in list.dropFirst(keep) {
            try? FileManager.default.removeItem(at: url)
        }
    }

    private func copyAttachments(to destination: URL) throws {
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        guard let enumerator = FileManager.default.enumerator(at: env.attachmentsURL, includingPropertiesForKeys: [.isRegularFileKey]) else { return }
        while let file = enumerator.nextObject() as? URL {
            guard (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
            let relative = file.path.replacingOccurrences(of: env.attachmentsURL.path + "/", with: "")
            let target = destination.appendingPathComponent(relative)
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: target.path) {
                try FileManager.default.copyItem(at: file, to: target)
            }
        }
    }

    public static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while autoreleasepool(invoking: {
            let data = try? handle.read(upToCount: 1024 * 1024)
            guard let data, !data.isEmpty else { return false }
            hasher.update(data: data)
            return true
        }) {}
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func digest(of url: URL, relativeTo base: URL? = nil) throws -> SnapshotManifest.FileDigest {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attrs?[.size] as? NSNumber)?.intValue ?? 0
        let path = base.map { url.path.replacingOccurrences(of: $0.path + "/", with: "") } ?? url.lastPathComponent
        return SnapshotManifest.FileDigest(path: path, sha256: try sha256(of: url), bytes: size)
    }

    static func files(in directory: URL) throws -> [URL] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        guard let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: [.isRegularFileKey]) else { return [] }
        var result: [URL] = []
        while let file = enumerator.nextObject() as? URL {
            if (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true { result.append(file) }
        }
        return result
    }

    static func writeManifest(_ manifest: SnapshotManifest, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(manifest).write(to: url)
    }
}
