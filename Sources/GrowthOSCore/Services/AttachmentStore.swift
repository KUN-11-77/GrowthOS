import Foundation
import CryptoKit

public struct AttachmentRecord: Identifiable, Hashable, Sendable {
    public var id: String
    public var sha256: String
    public var relativePath: String
    public var mime: String
    public var byteCount: Int
}

/// 附件按内容哈希去重；先写临时文件并 fsync，再在数据库事务中引用；失败清理孤儿文件。
public final class AttachmentStore {
    private let env: AppEnvironment
    private let pool: DatabasePool

    public init(env: AppEnvironment, pool: DatabasePool) {
        self.env = env
        self.pool = pool
    }

    public func save(data: Data, mime: String) throws -> AttachmentRecord {
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        if let existing = try find(sha256: hash) { return existing }

        let prefix = String(hash.prefix(2))
        let dir = env.attachmentsURL.appendingPathComponent(prefix, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let finalURL = dir.appendingPathComponent(hash)
        let relative = "attachments/\(prefix)/\(hash)"

        if !FileManager.default.fileExists(atPath: finalURL.path) {
            let temp = env.tempURL.appendingPathComponent("\(hash).upload")
            try? FileManager.default.removeItem(at: temp)
            try data.write(to: temp, options: [.atomic])
            let handle = try FileHandle(forWritingTo: temp)
            try handle.synchronize()
            try handle.close()
            try FileManager.default.moveItem(at: temp, to: finalURL)
        }

        let id = UUIDv7.generate()
        let now = DateUtils.nowMillis()
        try pool.write { db in
            try db.run(
                "INSERT INTO attachments(id, created_at, updated_at, sha256, relative_path, mime, byte_count) VALUES (?,?,?,?,?,?,?);",
                [.text(id), .int(now), .int(now), .text(hash), .text(relative), .text(mime), .int(Int64(data.count))]
            )
        }
        return AttachmentRecord(id: id, sha256: hash, relativePath: relative, mime: mime, byteCount: data.count)
    }

    public func find(sha256: String) throws -> AttachmentRecord? {
        let rows = try pool.read { db in
            try db.query("SELECT id, sha256, relative_path, mime, byte_count FROM attachments WHERE sha256 = ?;", [.text(sha256)])
        }
        guard let row = rows.first else { return nil }
        return AttachmentRecord(
            id: try row.requiredText("id"),
            sha256: try row.requiredText("sha256"),
            relativePath: try row.requiredText("relative_path"),
            mime: try row.requiredText("mime"),
            byteCount: Int(row.intOr("byte_count"))
        )
    }

    public func fileURL(for attachment: AttachmentRecord) -> URL {
        env.root.appendingPathComponent(attachment.relativePath)
    }

    public func attachment(id: String) -> AttachmentRecord? {
        (try? pool.read { db in
            try db.query("SELECT id, sha256, relative_path, mime, byte_count FROM attachments WHERE id = ?;", [.text(id)]).first
        }).flatMap { row in
            AttachmentRecord(id: row.text("id") ?? "", sha256: row.text("sha256") ?? "",
                             relativePath: row.text("relative_path") ?? "", mime: row.text("mime") ?? "",
                             byteCount: Int(row.intOr("byte_count")))
        }
    }

    public func fileURL(id: String) -> URL? {
        guard let record = attachment(id: id) else { return nil }
        return fileURL(for: record)
    }

    /// 清理数据库未引用的孤儿附件（备份/恢复演练和定期维护使用）。
    @discardableResult
    public func cleanupOrphans() throws -> Int {
        let referenced = try pool.read { db -> Set<String> in
            let rows = try db.query("SELECT relative_path FROM attachments;")
            return Set(rows.compactMap { $0.text("relative_path") })
        }
        var removed = 0
        let enumerator = FileManager.default.enumerator(at: env.attachmentsURL, includingPropertiesForKeys: [.isRegularFileKey])
        while let url = enumerator?.nextObject() as? URL {
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
            let relative = "attachments/" + url.pathComponents.drop(while: { $0 != "attachments" }).dropFirst().joined(separator: "/")
            if !referenced.contains(relative) {
                try? FileManager.default.removeItem(at: url)
                removed += 1
            }
        }
        return removed
    }
}
