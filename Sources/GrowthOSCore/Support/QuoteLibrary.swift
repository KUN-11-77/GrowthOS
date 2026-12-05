import Foundation

public struct DailyQuote: Identifiable, Hashable, Sendable {
    public var id: String
    public var text: String
    public var original: String?
    public var author: String
    public var role: String
    public var source: String
}

/// 本地策展的每日一句。只收录可归因的公开表述；不编造出处，也不使用匿名“名人名言”。
/// 引用为翻译/节选，用于每日阅读提示，不构成原作者的完整观点。
public enum QuoteLibrary {
    public static let all: [DailyQuote] = [
        DailyQuote(id: "jobs-work", text: "你的工作将占据人生很大一部分。唯一真正满足的方式，是做你相信伟大的工作；而做伟大工作的唯一方式，是热爱你所做的事。", original: "Your work is going to fill a large part of your life, and the only way to be truly satisfied is to do what you believe is great work. And the only way to do great work is to love what you do.", author: "史蒂夫·乔布斯", role: "Apple 联合创始人", source: "斯坦福大学毕业典礼演讲，2005"),
        DailyQuote(id: "jobs-hungry", text: "保持饥饿，保持愚蠢。", original: "Stay hungry, stay foolish.", author: "史蒂夫·乔布斯", role: "Apple 联合创始人", source: "斯坦福演讲，引用《全球概览》"),
        DailyQuote(id: "jobs-show", text: "人们不知道自己想要什么，直到你展示给他们看。", original: "People don't know what they want until you show it to them.", author: "史蒂夫·乔布斯", role: "Apple 联合创始人", source: "BusinessWeek 访谈，1998"),
        DailyQuote(id: "jobs-no", text: "创新来自对一千件事说不。", original: "Innovation is saying no to a thousand things.", author: "史蒂夫·乔布斯", role: "Apple 联合创始人", source: "WWDC 开发者大会，1997"),
        DailyQuote(id: "bezos-vision", text: "我们执着于愿景，对细节保持灵活。", original: "We are stubborn on vision. We are flexible on details.", author: "杰夫·贝索斯", role: "Amazon 创始人", source: "Amazon 股东信"),
        DailyQuote(id: "buffett-price", text: "价格是你付出的，价值是你得到的。", original: "Price is what you pay. Value is what you get.", author: "沃伦·巴菲特", role: "Berkshire Hathaway 董事长", source: "Berkshire Hathaway 股东信"),
        DailyQuote(id: "buffett-fear", text: "在别人贪婪时恐惧，在别人恐惧时贪婪。", original: "Be fearful when others are greedy, and greedy when others are fearful.", author: "沃伦·巴菲特", role: "Berkshire Hathaway 董事长", source: "Berkshire Hathaway 股东信，1986"),
        DailyQuote(id: "munger-invert", text: "反过来想，总是反过来想。", original: "Invert, always invert.", author: "查理·芒格", role: "Berkshire Hathaway 副董事长", source: "《穷查理宝典》，引用雅可比"),
        DailyQuote(id: "munger-stupid", text: "长期优势来自持续地不犯傻，而不是试图非常聪明。", original: "It is remarkable how much long-term advantage people like us have gotten by trying to be consistently not stupid, instead of trying to be very intelligent.", author: "查理·芒格", role: "Berkshire Hathaway 副董事长", source: "《穷查理宝典》"),
        DailyQuote(id: "munger-smarter", text: "每天起床时，努力让自己比昨天更聪明一点。", original: "Spend each day trying to be a little wiser than you were when you woke up.", author: "查理·芒格", role: "Berkshire Hathaway 副董事长", source: "《穷查理宝典》"),
        DailyQuote(id: "drucker-effectiveness", text: "效率是把事情做对；效能是做对的事情。", original: "Efficiency is doing things right; effectiveness is doing the right things.", author: "彼得·德鲁克", role: "管理学家", source: "《卓有成效的管理者》"),
        DailyQuote(id: "grove-paranoid", text: "只有偏执狂才能生存。", original: "Only the paranoid survive.", author: "安迪·格鲁夫", role: "Intel 前 CEO", source: "《只有偏执狂才能生存》"),
        DailyQuote(id: "marks-prepare", text: "你无法预测，但可以准备。", original: "You can't predict. You can prepare.", author: "霍华德·马克斯", role: "Oaktree 联合创始人", source: "Oaktree 投资备忘录"),
        DailyQuote(id: "dalio-pain", text: "痛苦 + 反思 = 进步。", original: "Pain + Reflection = Progress.", author: "瑞·达利欧", role: "Bridgewater 创始人", source: "《原则》"),
        DailyQuote(id: "dalio-reality", text: "拥抱现实，应对现实。", original: "Embrace reality and deal with it.", author: "瑞·达利欧", role: "Bridgewater 创始人", source: "《原则》"),
        DailyQuote(id: "naval-games", text: "和长期的人，玩长期的游戏。", original: "Play long-term games with long-term people.", author: "纳瓦尔·拉维坎特", role: "AngelList 创始人", source: "《纳瓦尔宝典》"),
        DailyQuote(id: "naval-knowledge", text: "特定知识是你无法通过培训获得的知识。", original: "Specific knowledge is knowledge you cannot be trained for.", author: "纳瓦尔·拉维坎特", role: "AngelList 创始人", source: "《纳瓦尔宝典》"),
        DailyQuote(id: "naval-wealth", text: "财富是你睡觉时也能为你赚钱的资产。", original: "Wealth is assets that earn while you sleep.", author: "纳瓦尔·拉维坎特", role: "AngelList 创始人", source: "《纳瓦尔宝典》"),
        DailyQuote(id: "pg-ideas", text: "获得创业点子的方法，不是努力去想创业点子。", original: "The way to get startup ideas is not to try to think of startup ideas.", author: "保罗·格雷厄姆", role: "Y Combinator 联合创始人", source: "文章《How to Get Startup Ideas》"),
        DailyQuote(id: "pg-scale", text: "做那些无法规模化的事。", original: "Do things that don't scale.", author: "保罗·格雷厄姆", role: "Y Combinator 联合创始人", source: "文章《Do Things that Don't Scale》"),
        DailyQuote(id: "gates-customers", text: "你最不满意的客户，是你最大的学习来源。", original: "Your most unhappy customers are your greatest source of learning.", author: "比尔·盖茨", role: "Microsoft 联合创始人", source: "《Business @ the Speed of Thought》"),
        DailyQuote(id: "musk-important", text: "当一件事足够重要，即使胜算不大，你也要去做。", original: "When something is important enough, you do it even if the odds are not in your favor.", author: "埃隆·马斯克", role: "Tesla / SpaceX", source: "公开访谈"),
        DailyQuote(id: "thiel-competition", text: "竞争是失败者的游戏。", original: "Competition is for losers.", author: "彼得·蒂尔", role: "PayPal 联合创始人", source: "《从0到1》"),
        DailyQuote(id: "hoffman-embarrassed", text: "如果你不为第一版产品感到尴尬，说明你发布得太晚了。", original: "If you're not embarrassed by the first version of your product, you've launched too late.", author: "里德·霍夫曼", role: "LinkedIn 联合创始人", source: "公开访谈"),
        DailyQuote(id: "clear-systems", text: "你不会升到目标的高度，只会落到系统的水平。", original: "You do not rise to the level of your goals. You fall to the level of your systems.", author: "詹姆斯·克利尔", role: "《掌控习惯》作者", source: "《Atomic Habits》"),
        DailyQuote(id: "newport-clarity", text: "对重要之事清晰，才会对不重要之事清晰。", original: "Clarity about what matters provides clarity about what does not.", author: "卡尔·纽波特", role: "乔治城大学教授", source: "《Deep Work》"),
        DailyQuote(id: "kahneman-important", text: "没有任何事情像你正在想它时那么重要。", original: "Nothing in life is as important as you think it is, while you are thinking about it.", author: "丹尼尔·卡尼曼", role: "心理学家", source: "《思考，快与慢》"),
        DailyQuote(id: "feynman-fool", text: "第一原则是：你不能欺骗自己，而你是最容易被欺骗的人。", original: "The first principle is that you must not fool yourself—and you are the easiest person to fool.", author: "理查德·费曼", role: "物理学家", source: "Caltech 毕业典礼演讲，1974"),
        DailyQuote(id: "andreessen-software", text: "软件正在吞噬世界。", original: "Software is eating the world.", author: "马克·安德森", role: "a16z 联合创始人", source: "《华尔街日报》，2011"),
        DailyQuote(id: "collins-good", text: "优秀是伟大的敌人。", original: "Good is the enemy of great.", author: "吉姆·柯林斯", role: "管理作家", source: "《Good to Great》"),
        DailyQuote(id: "ferriss-focus", text: "专注是决定哪些事不做。", original: "Focus is a matter of deciding what things you're not going to do.", author: "蒂姆·费里斯", role: "《每周工作4小时》作者", source: "《The 4-Hour Workweek》"),
    ]

    public static func quote(for date: Date = Date(), offset: Int = 0, calendar: Calendar = .current) -> DailyQuote {
        guard !all.isEmpty else {
            return DailyQuote(id: "empty", text: "", original: nil, author: "", role: "", source: "")
        }
        let day = calendar.ordinality(of: .day, in: .era, for: date) ?? 0
        let index = ((day + offset) % all.count + all.count) % all.count
        return all[index]
    }
}
