import Foundation

public struct AppEnvironment: Sendable {
    public var root: URL

    public var databaseURL: URL { root.appendingPathComponent("growthos.sqlite") }
    public var attachmentsURL: URL { root.appendingPathComponent("attachments", isDirectory: true) }
    public var exportsURL: URL { root.appendingPathComponent("exports", isDirectory: true) }
    public var backupsURL: URL { root.appendingPathComponent("backups", isDirectory: true) }
    public var tempURL: URL { root.appendingPathComponent("tmp", isDirectory: true) }

    public static let appVersion = "0.2.0"

    public static func defaultRoot() -> URL {
        if let custom = UserDefaults.standard.string(forKey: "GrowthOSDataRoot"), !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return support.appendingPathComponent("GrowthOS", isDirectory: true)
    }

    public init(root: URL? = nil) throws {
        self.root = root ?? AppEnvironment.defaultRoot()
        for dir in [self.root, attachmentsURL, exportsURL, backupsURL, tempURL] {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }
}
