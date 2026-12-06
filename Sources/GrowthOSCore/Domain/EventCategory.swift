import Foundation

public enum EventCategory: String, Codable, CaseIterable, Sendable {
    case work, research, course, study, health, personal, social, errand, other

    public var label: String {
        switch self {
        case .work: return "工作"
        case .research: return "科研"
        case .course: return "课程"
        case .study: return "学习"
        case .health: return "健康"
        case .personal: return "个人"
        case .social: return "社交"
        case .errand: return "事务"
        case .other: return "其他"
        }
    }

    /// 本地规则识别：快速、离线、可被用户覆盖。
    public static func infer(_ text: String) -> EventCategory {
        let value = text.lowercased()
        let rules: [(EventCategory, [String])] = [
            (.health, ["训练", "健身", "跑步", "游泳", "瑜伽", "运动", "体检", "医院", "看病", "康复", "睡眠", "workout", "gym", "run", "yoga", "doctor", "health"]),
            (.research, ["科研", "实验", "论文", "研究", "文献", "课题", "组会", "research", "paper", "lab", "experiment"]),
            (.course, ["课程", "上课", "课堂", "网球", "体育课", "实验课"]),
            (.study, ["学习", "讲座", "阅读", "读书", "考试", "复习", "作业", "补课", "study", "class", "lecture", "read", "exam", "research", "lab", "paper"]),
            (.work, ["会议", "开会", "项目", "工作", "汇报", "面试", "客户", "评审", "截止", "meeting", "work", "project", "interview", "client", "deadline", "review"]),
            (.social, ["聚会", "朋友", "生日", "婚礼", "聚餐", "约会", "社交", "论坛", "party", "friend", "birthday", "dinner", "wedding", "social"]),
            (.errand, ["买菜", "购物", "快递", "银行", "账单", "缴费", "办证", "搬家", "errand", "grocery", "bank", "bill", "shopping"]),
            (.personal, ["写作", "复盘", "冥想", "休息", "家庭", "个人", "旅行", "信仰", "write", "journal", "meditate", "family", "personal", "travel"]),
        ]
        for (category, keywords) in rules where keywords.contains(where: { value.contains($0) }) {
            return category
        }
        return .other
    }
}
