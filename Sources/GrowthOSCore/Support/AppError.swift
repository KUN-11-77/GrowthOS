import Foundation

/// 领域错误：UI 将其转为可操作提示，不暴露原始 SQL 或堆栈。
public enum DomainError: Error, LocalizedError, Equatable {
    case validation(String)
    case conflict(String)
    case notFound(String)
    case storage(String)
    case permission(String)
    case network(String)

    public var code: String {
        switch self {
        case .validation: return "VALIDATION"
        case .conflict: return "CONFLICT"
        case .notFound: return "NOT_FOUND"
        case .storage: return "STORAGE"
        case .permission: return "PERMISSION"
        case .network: return "NETWORK"
        }
    }

    public var errorDescription: String? {
        switch self {
        case .validation(let m), .conflict(let m), .notFound(let m),
             .storage(let m), .permission(let m), .network(let m):
            return m
        }
    }

    public var recoverySuggestion: String? {
        switch self {
        case .validation: return "请检查输入后重试。"
        case .conflict: return "数据已被其他窗口修改，请刷新后重试。"
        case .notFound: return "对象可能已被删除，可在回收站中恢复。"
        case .storage: return "请检查磁盘空间与资料库权限。"
        case .permission: return "请在系统设置中授予所需权限。"
        case .network: return "当前网络不可用，本地功能不受影响。"
        }
    }
}

public enum AppLog {
    public static func error(_ code: String, _ message: String) {
        // 蓝图要求：本地日志脱敏，只记录错误码与操作 ID，不写正文。
        NSLog("[GrowthOS][%@] %@", code, message)
    }
}
