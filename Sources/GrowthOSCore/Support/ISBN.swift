import Foundation

public enum ISBN {
    /// 去掉连字符、空格，返回 13 位数字；非 13 位或校验位错误返回 nil。
    public static func normalize(_ raw: String) -> String? {
        let digits = raw.filter { $0.isNumber }
        guard digits.count == 13 else { return nil }
        return digits
    }

    public static func isValid(_ raw: String) -> Bool {
        guard let digits = normalize(raw), digits.count == 13 else { return false }
        var sum = 0
        for (index, ch) in digits.enumerated() {
            guard let d = ch.wholeNumberValue else { return false }
            sum += index % 2 == 0 ? d : d * 3
        }
        return sum % 10 == 0
    }

    /// 生成一个合法的 ISBN-13 校验位（测试与种子数据使用）。
    public static func completCheckDigit(_ first12: String) -> String? {
        let digits = first12.filter { $0.isNumber }
        guard digits.count == 12 else { return nil }
        var sum = 0
        for (index, ch) in digits.enumerated() {
            guard let d = ch.wholeNumberValue else { return nil }
            sum += index % 2 == 0 ? d : d * 3
        }
        let check = (10 - sum % 10) % 10
        return digits + String(check)
    }

    /// 不做不可靠的分组猜测，保留 13 位规范数字；需要分组时由展示层按出版方规则处理。
    public static func format(_ isbn13: String) -> String {
        normalize(isbn13) ?? isbn13
    }
}

public enum TextNormalizer {
    /// 书籍去重与搜索使用的规范化标题：大小写折叠、去标点、压缩空白。
    public static func normalize(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "zh_Hans_CN"))
        let alnum = CharacterSet.alphanumerics
        let scalars = folded.unicodeScalars.map { scalar -> String in
            let v = scalar.value
            let isCJK = (0x3400...0x4DBF).contains(v) || (0x4E00...0x9FFF).contains(v) || (0xF900...0xFAFF).contains(v)
            return (alnum.contains(scalar) || isCJK) ? String(scalar) : " "
        }
        return String(scalars.joined()).split(separator: " ").joined(separator: " ").lowercased()
    }

    /// 去掉常见追踪参数，保留原 URL 其余部分。
    public static func canonicalURL(_ raw: String) -> String {
        guard var comps = URLComponents(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)) else { return raw }
        let tracking: Set<String> = ["utm_source", "utm_medium", "utm_campaign", "utm_term", "utm_content", "spm", "ref", "fbclid", "gclid", "mc_cid", "mc_eid"]
        comps.queryItems = comps.queryItems?.filter { !tracking.contains($0.name.lowercased()) }
        comps.fragment = nil
        if comps.queryItems?.isEmpty == true { comps.queryItems = nil }
        var s = comps.string ?? raw
        if s.hasSuffix("?") { s.removeLast() }
        return s
    }
}
