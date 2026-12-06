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
        DailyQuote(id: "feynman-create", text: "我无法创造的东西，我就无法理解。", original: "What I cannot create, I do not understand.", author: "理查德·费曼", role: "物理学家", source: "Caltech 黑板，1988"),
        DailyQuote(id: "dijkstra-simplicity", text: "简洁是可靠性的前提。", original: "Simplicity is prerequisite for reliability.", author: "艾兹格·迪杰斯特拉", role: "计算机科学家", source: "EWD 498，1975"),
        DailyQuote(id: "knuth-optimization", text: "过早优化是万恶之源。", original: "Premature optimization is the root of all evil.", author: "唐纳德·克努特", role: "计算机科学家", source: "《计算机程序设计艺术》"),
        DailyQuote(id: "hamming-insight", text: "计算的目的在于洞察，而不是数字。", original: "The purpose of computing is insight, not numbers.", author: "理查德·汉明", role: "数学家、计算机科学家", source: "Numerical Methods for Scientists and Engineers"),
        DailyQuote(id: "kay-future", text: "预测未来最好的方式，是把它发明出来。", original: "The best way to predict the future is to invent it.", author: "艾伦·凯", role: "计算机科学家", source: "1971 年公开演讲"),
        DailyQuote(id: "brooks-manpower", text: "向已经延期的软件项目增加人力，只会让它更晚。", original: "Adding manpower to a late software project makes it later.", author: "弗雷德里克·布鲁克斯", role: "软件工程先驱", source: "《人月神话》"),
        DailyQuote(id: "curie-understood", text: "生活中没有什么可怕的东西，只有需要理解的东西。", original: "Nothing in life is to be feared, it is only to be understood.", author: "玛丽·居里", role: "物理学家、化学家", source: "公开演讲"),
        DailyQuote(id: "sagan-known", text: "某处有某种不可思议的事物，正等待着被知晓。", original: "Somewhere, something incredible is waiting to be known.", author: "卡尔·萨根", role: "天文学家", source: "常被引用的公开表述"),
        DailyQuote(id: "turing-distance", text: "我们只能看到前方很短的距离，但能看到那里有许多事要做。", original: "We can only see a short distance ahead, but we can see plenty there that needs to be done.", author: "艾伦·图灵", role: "计算机科学先驱", source: "《计算机器与智能》，1950"),
        DailyQuote(id: "newton-shoulders", text: "如果说我看得更远，那是因为我站在巨人的肩膀上。", original: "If I have seen further it is by standing on the shoulders of giants.", author: "艾萨克·牛顿", role: "物理学家、数学家", source: "致胡克的信，1675"),
        DailyQuote(id: "poincare-facts", text: "科学由事实建立，就像房屋由石头建立；但事实的堆积并不等于科学。", original: "Science is built up with facts, as a house is with stones. But a collection of facts is no more a science than a heap of stones is a house.", author: "亨利·庞加莱", role: "数学家", source: "《科学与假设》"),
        DailyQuote(id: "russell-goodlife", text: "美好的生活由爱激励，由知识引导。", original: "The good life is one inspired by love and guided by knowledge.", author: "伯特兰·罗素", role: "哲学家", source: "《我所相信的》"),
        DailyQuote(id: "whitehead-civilization", text: "文明的进步，来自我们无需思考就能完成的操作数量的增加。", original: "Civilization advances by extending the number of important operations which we can perform without thinking about them.", author: "阿尔弗雷德·诺斯·怀特海", role: "哲学家、数学家", source: "《数学导论》"),
        DailyQuote(id: "popper-problem", text: "全部生活就是解决问题。", original: "All life is problem solving.", author: "卡尔·波普尔", role: "科学哲学家", source: "《全部生活就是解决问题》"),
        DailyQuote(id: "medawar-soluble", text: "研究是可解之事的艺术。", original: "Research is the art of the soluble.", author: "彼得·梅达沃", role: "生物学家、诺贝尔奖得主", source: "《可解之事的艺术》"),
        DailyQuote(id: "kuhn-questions", text: "你得到的答案，取决于你提出的问题。", original: "The answers you get depend on the questions you ask.", author: "托马斯·库恩", role: "科学史家", source: "《科学革命的结构》"),
        DailyQuote(id: "deming-data", text: "我们相信上帝，除此之外，请把数据拿出来。", original: "In God we trust; all others must bring data.", author: "W. 爱德华兹·戴明", role: "质量管理学家", source: "常被引用的公开表述"),
        DailyQuote(id: "meadows-system", text: "系统是相互连接、共同作用的一组事物。", original: "A system is a set of things—people, cells, molecules, or whatever—interconnected in such a way that they produce their own pattern of behavior over time.", author: "德内拉·梅多斯", role: "系统思想家", source: "《系统之美》"),
        DailyQuote(id: "ackoff-design", text: "预测未来最好的方式，是设计未来。", original: "The best way to predict the future is to design it.", author: "罗素·艾可夫", role: "系统科学家", source: "公开演讲"),
        DailyQuote(id: "simon-design", text: "凡是设计行动方案的人，都在做设计。", original: "Everyone designs who devises courses of action aimed at changing existing situations into preferred ones.", author: "赫伯特·西蒙", role: "经济学家、人工智能先驱", source: "《人工科学》"),
        DailyQuote(id: "weinberg-quality", text: "如果建筑工人像程序员那样造房子，第一只啄木鸟就会毁掉文明。", original: "If builders built buildings the way programmers wrote programs, then the first woodpecker that came along would destroy civilization.", author: "杰拉尔德·温伯格", role: "软件工程作家", source: "常被引用的公开表述"),
        DailyQuote(id: "aurelius-mind", text: "你能控制自己的心，而不是外部事件。", original: "You have power over your mind—not outside events. Realize this, and you will find strength.", author: "马可·奥勒留", role: "罗马皇帝、斯多葛哲学家", source: "《沉思录》"),
        DailyQuote(id: "seneca-imagination", text: "我们在想象中承受的痛苦，多于现实中。", original: "We suffer more often in imagination than in reality.", author: "塞内卡", role: "斯多葛哲学家", source: "《致卢西利乌斯的信》"),
        DailyQuote(id: "epictetus-judgment", text: "困扰我们的不是事情本身，而是我们对事情的判断。", original: "People are disturbed not by things, but by the views which they take of them.", author: "爱比克泰德", role: "斯多葛哲学家", source: "《手册》"),
        DailyQuote(id: "nietzsche-why", text: "一个人知道自己为什么而活，就可以忍受任何一种生活。", original: "He who has a why to live can bear almost any how.", author: "弗里德里希·尼采", role: "哲学家", source: "《偶像的黄昏》"),
        DailyQuote(id: "frankl-change", text: "当我们无法改变处境时，就被挑战去改变自己。", original: "When we are no longer able to change a situation, we are challenged to change ourselves.", author: "维克多·弗兰克尔", role: "精神病学家", source: "《活出生命的意义》"),
        DailyQuote(id: "camus-winter", text: "在隆冬，我终于知道，我身上有一个不可战胜的夏天。", original: "In the depth of winter, I finally learned that within me there lay an invincible summer.", author: "阿尔贝·加缪", role: "作家、哲学家", source: "《夏天》"),
        DailyQuote(id: "rilke-patience", text: "对你心中所有未解之事保持耐心，试着去爱这些问题本身。", original: "Be patient toward all that is unsolved in your heart and try to love the questions themselves.", author: "赖内·马利亚·里尔克", role: "诗人", source: "《给青年诗人的信》"),
        DailyQuote(id: "laozi-step", text: "千里之行，始于足下。", original: nil, author: "老子", role: "哲学家", source: "《道德经》"),
        DailyQuote(id: "confucius-think", text: "学而不思则罔，思而不学则殆。", original: nil, author: "孔子", role: "思想家、教育家", source: "《论语》"),
        DailyQuote(id: "zhuangzi-limit", text: "吾生也有涯，而知也无涯。", original: nil, author: "庄子", role: "哲学家", source: "《庄子·养生主》"),
        DailyQuote(id: "wangyangming-unity", text: "知是行之始，行是知之成。", original: nil, author: "王阳明", role: "思想家", source: "《传习录》"),
        DailyQuote(id: "luxun-road", text: "其实地上本没有路，走的人多了，也便成了路。", original: nil, author: "鲁迅", role: "作家", source: "《故乡》"),
        DailyQuote(id: "hushi-hypothesis", text: "大胆假设，小心求证。", original: nil, author: "胡适", role: "学者", source: "《治学的方法与材料》"),
        DailyQuote(id: "kafka-axe", text: "一本书必须是一把斧头，劈开我们内心冰封的海。", original: "A book must be the axe for the frozen sea within us.", author: "弗朗茨·卡夫卡", role: "作家", source: "致奥斯卡·波拉克的信，1904"),
        DailyQuote(id: "orwell-nose", text: "看清眼前的事物，需要持续的斗争。", original: "To see what is in front of one's nose needs a constant struggle.", author: "乔治·奥威尔", role: "作家", source: "《政治与英语》"),
        DailyQuote(id: "borges-library", text: "我一直想象，天堂应该是图书馆的模样。", original: "I have always imagined that Paradise will be a kind of library.", author: "豪尔赫·路易斯·博尔赫斯", role: "作家", source: "《关于书籍的演讲》"),
        DailyQuote(id: "proust-voyage", text: "真正的发现之旅，不在于寻找新的风景，而在于拥有新的眼睛。", original: "The real voyage of discovery consists not in seeking new landscapes, but in having new eyes.", author: "马塞尔·普鲁斯特", role: "作家", source: "《追忆似水年华》"),
        DailyQuote(id: "tolstoy-change", text: "每个人都想改变世界，却没有人想先改变自己。", original: "Everyone thinks of changing the world, but no one thinks of changing himself.", author: "列夫·托尔斯泰", role: "作家", source: "常被引用的公开表述"),
        DailyQuote(id: "dostoevsky-pain", text: "痛苦与磨难，对广阔的意识而言，总是不可避免的。", original: "Pain and suffering are always inevitable for a large intelligence and a deep heart.", author: "费奥多尔·陀思妥耶夫斯基", role: "作家", source: "《罪与罚》"),
        DailyQuote(id: "woolf-room", text: "一个女人如果要写小说，必须有钱和一间自己的房间。", original: "A woman must have money and a room of her own if she is to write fiction.", author: "弗吉尼亚·伍尔夫", role: "作家", source: "《一间自己的房间》"),
        DailyQuote(id: "mandela-impossible", text: "在事情完成之前，它看起来总是 impossible。", original: "It always seems impossible until it's done.", author: "纳尔逊·曼德拉", role: "南非前总统", source: "常被引用的公开表述"),
        DailyQuote(id: "chimamanda-story", text: "单一故事会制造刻板印象，而刻板印象的问题不在于它们不真实，而在于它们不完整。", original: "The single story creates stereotypes, and the problem with stereotypes is not that they are untrue, but that they are incomplete.", author: "奇玛曼达·恩戈兹·阿迪契", role: "作家", source: "TED 演讲《单一故事的危险》"),
        DailyQuote(id: "kobe-details", text: "细节决定一切。", original: "Details are everything.", author: "科比·布莱恩特", role: "篮球运动员", source: "公开采访"),
        DailyQuote(id: "jordan-missed", text: "我投失了九千多次球，输掉了近三百场比赛，二十六次被委以最后一投却失败。我一生中反复失败，这正是我成功的原因。", original: "I've missed more than 9,000 shots in my career. I've lost almost 300 games. Twenty-six times I've been trusted to take the game-winning shot and missed. I've failed over and over and over again in my life. And that is why I succeed.", author: "迈克尔·乔丹", role: "篮球运动员", source: "Nike 广告，1997"),
        DailyQuote(id: "wooden-quick", text: "要快，但不要慌。", original: "Be quick, but don't hurry.", author: "约翰·伍登", role: "篮球教练", source: "常被引用的执教原则"),
        DailyQuote(id: "munger-read", text: "在我的一生中，我认识的聪明人没有一个不是每天阅读的。", original: "In my whole life, I have known no wise people who didn't read all the time—none, zero.", author: "查理·芒格", role: "Berkshire Hathaway 副董事长", source: "《穷查理宝典》"),
        DailyQuote(id: "grove-output", text: "管理者的产出，就是他所在组织的产出。", original: "The output of a manager is the output of his or her organizational unit.", author: "安迪·格鲁夫", role: "Intel 前 CEO", source: "《高产出管理》"),
        DailyQuote(id: "horowitz-hard", text: "艰难之事之所以艰难，是因为没有简单的答案。", original: "The hard thing about hard things is that there is no formula for dealing with them.", author: "本·霍洛维茨", role: "a16z 联合创始人", source: "《创业维艰》"),
        DailyQuote(id: "porter-different", text: "竞争战略的核心，是做到与众不同。", original: "Competitive strategy is about being different. It means deliberately choosing a different set of activities to deliver a unique mix of value.", author: "迈克尔·波特", role: "管理学家", source: "《什么是战略》"),
        DailyQuote(id: "berlin-hedgehog", text: "狐狸知道很多事，刺猬知道一件大事。", original: "The fox knows many things, but the hedgehog knows one big thing.", author: "以赛亚·伯林", role: "哲学家", source: "《刺猬与狐狸》"),
        DailyQuote(id: "taleb-fire", text: "风会熄灭蜡烛，却能让火越烧越旺。", original: "The wind extinguishes a candle and energizes a fire.", author: "纳西姆·尼古拉斯·塔勒布", role: "风险思想家", source: "《反脆弱》"),
        DailyQuote(id: "clear-vote", text: "每一个行动，都是为你想要成为的那种人投一票。", original: "Every action you take is a vote for the type of person you wish to become.", author: "詹姆斯·克利尔", role: "《掌控习惯》作者", source: "《Atomic Habits》"),
        DailyQuote(id: "newport-rare", text: "深度工作的能力正变得越来越稀有，同时也变得越来越有价值。", original: "The ability to perform deep work is becoming increasingly rare at exactly the same time it is becoming increasingly valuable.", author: "卡尔·纽波特", role: "乔治城大学教授", source: "《Deep Work》"),
        DailyQuote(id: "ng-electricity", text: "人工智能是新的电力。", original: "AI is the new electricity.", author: "吴恩达", role: "人工智能研究者", source: "斯坦福公开演讲，2017"),
        DailyQuote(id: "jobs-simple", text: "简单可能比复杂更难：你必须努力理清思路，才能让事情变得简单。", original: "Simple can be harder than complex: You have to work hard to get your thinking clean to make it simple.", author: "史蒂夫·乔布斯", role: "Apple 联合创始人", source: "BusinessWeek 访谈，1998"),
        DailyQuote(id: "einstein-imagination", text: "想象力比知识更重要。知识有限，而想象力拥抱整个世界。", original: "Imagination is more important than knowledge. Knowledge is limited. Imagination encircles the world.", author: "阿尔伯特·爱因斯坦", role: "物理学家", source: "1929 年访谈"),
        DailyQuote(id: "feynman-interest", text: "努力研究你最感兴趣的东西，不要担心其他事。", original: "Study hard what interests you the most in the most undisciplined, irreverent and original manner possible.", author: "理查德·费曼", role: "物理学家", source: "致学生的信"),
        DailyQuote(id: "thiel-once", text: "商业中的每一个时刻，都只发生一次。", original: "Every moment in business happens only once.", author: "彼得·蒂尔", role: "PayPal 联合创始人", source: "《从0到1》"),
        DailyQuote(id: "pg-want", text: "做出人们想要的东西。", original: "Make something people want.", author: "保罗·格雷厄姆", role: "Y Combinator 联合创始人", source: "YC 座右铭"),
        DailyQuote(id: "naval-mind", text: "用头脑赚钱，而不是用时间。", original: "Earn with your mind, not your time.", author: "纳瓦尔·拉维坎特", role: "AngelList 创始人", source: "《纳瓦尔宝典》"),
        DailyQuote(id: "seneca-time", text: "不是我们拥有的时间太短，而是我们浪费了太多。", original: "It is not that we have a short time to live, but that we waste a lot of it.", author: "塞内卡", role: "斯多葛哲学家", source: "《论生命之短暂》"),
        DailyQuote(id: "einstein-question", text: "最重要的事情，是不要停止提问。好奇心自有其存在的理由。", original: "The important thing is not to stop questioning. Curiosity has its own reason for existing.", author: "阿尔伯特·爱因斯坦", role: "物理学家", source: "1955 年访谈"),
        DailyQuote(id: "laozi-know", text: "知人者智，自知者明。", original: nil, author: "老子", role: "哲学家", source: "《道德经》"),
        DailyQuote(id: "confucius-joy", text: "知之者不如好之者，好之者不如乐之者。", original: nil, author: "孔子", role: "思想家、教育家", source: "《论语》"),
        DailyQuote(id: "confucius-tools", text: "工欲善其事，必先利其器。", original: nil, author: "孔子", role: "思想家、教育家", source: "《论语·卫灵公》"),
        DailyQuote(id: "feynman-pleasure", text: "发现事物的乐趣，是驱使我前进的动力。", original: "The pleasure of finding things out is the driving force behind all my work.", author: "理查德·费曼", role: "物理学家", source: "《发现的乐趣》"),
        DailyQuote(id: "curie-beauty", text: "我属于那些认为科学具有伟大之美的人。", original: "I am among those who think that science has great beauty.", author: "玛丽·居里", role: "物理学家、化学家", source: "《放射性研究》"),
        DailyQuote(id: "hamming-important", text: "如果你不研究重要的问题，就不太可能做出重要的工作。", original: "If you do not work on an important problem, it's unlikely you'll do important work.", author: "理查德·汉明", role: "数学家、计算机科学家", source: "《你和你的研究》，1986"),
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
