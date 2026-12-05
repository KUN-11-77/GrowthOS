import Foundation

/// UUIDv7（RFC 9562）：48 位毫秒时间戳 + 版本 7 + 单调计数器 + 随机位。
/// 同毫秒内通过 12 位计数器保证唯一与大致有序；计数器回绕时等待下一毫秒。
public enum UUIDv7 {
    private static let lock = NSLock()
    private static var lastMillis: Int64 = 0
    private static var counter: UInt16 = 0

    public static func generate(now: Date = Date()) -> String {
        lock.lock()
        defer { lock.unlock() }

        var millis = Int64((now.timeIntervalSince1970 * 1000).rounded(.down))
        if millis <= lastMillis {
            counter &+= 1
            if counter == 0 {
                // 计数器回绕：推进到下一毫秒，保持唯一。
                millis = lastMillis + 1
                counter = 0
            }
            millis = max(millis, lastMillis)
        } else {
            counter = 0
        }
        lastMillis = millis

        var bytes = [UInt8](repeating: 0, count: 16)
        for i in 0..<6 {
            bytes[i] = UInt8((millis >> (8 * (5 - i))) & 0xFF)
        }
        // 版本 7
        bytes[6] = 0x70 | UInt8((counter >> 8) & 0x0F)
        bytes[7] = UInt8(counter & 0xFF)
        // 变体 10xx
        bytes[8] = 0x80 | UInt8(UInt8.random(in: 0...63))
        for i in 9..<16 {
            bytes[i] = UInt8.random(in: 0...255)
        }

        let hex = bytes.map { String(format: "%02x", $0) }.joined()
        let p = hex.index(hex.startIndex, offsetBy: 8)
        let q = hex.index(p, offsetBy: 4)
        let r = hex.index(q, offsetBy: 4)
        let s = hex.index(r, offsetBy: 4)
        return "\(hex[hex.startIndex..<p])-\(hex[p..<q])-\(hex[q..<r])-\(hex[r..<s])-\(hex[s...])"
    }

    /// 从 UUIDv7 中读回毫秒时间戳（用于排序校验与测试）。
    public static func timestampMillis(of uuid: String) -> Int64? {
        let hex = uuid.replacingOccurrences(of: "-", with: "")
        guard hex.count == 32, let value = UInt64(hex.prefix(12), radix: 16) else { return nil }
        return Int64(value)
    }
}
