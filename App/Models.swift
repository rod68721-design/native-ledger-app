import Foundation

struct LedgerEntry: Identifiable {
    let id = UUID()
    var ledger: LedgerKind
    var isIncome: Bool
    var title: String
    var category: String
    var amountTWD: Int
    var date: Date
}

/// 大分類歸類（與網頁版一致）：細分類 -> 大分類。
/// 人情（紅包/白包）與稅務（稅金）分開，不合併為「人情稅務」。
enum CategoryGroups {
    static let expense: [(name: String, categories: [String])] = [
        ("飲食", ["飲食", "餐飲"]),
        ("交通汽機車", ["汽機車", "交通"]),
        ("居家生活", ["居家", "水電瓦斯", "日常用品", "電話網路", "通訊"]),
        ("購物", ["購物", "採購", "好市多"]),
        ("家庭", ["老婆生活費", "學費", "教育", "滑步車費用"]),
        ("旅遊娛樂", ["旅遊", "娛樂", "比賽報名費", "住宿", "機票"]),
        ("醫療保險", ["醫療保健", "保險"]),
        ("人情", ["紅包", "白包"]),
        ("稅務", ["稅金"]),
        ("個人護理", ["美容美髮"]),
        ("其他", ["其他"]),
    ]

    static let income: [(name: String, categories: [String])] = [
        ("薪資獎金", ["薪資", "獎金"]),
        ("房租", ["無錫房租"]),
        ("投資", ["股票ETF投資", "股票/ETF投資", "投資"]),
        ("其他收入", ["退稅", "保險理賠", "老媽補助", "回饋金", "政府補貼", "報帳入帳", "其他收入"]),
    ]

    static func group(for category: String, isIncome: Bool) -> String {
        let groups = isIncome ? income : expense
        for group in groups where group.categories.contains(category) {
            return group.name
        }
        return isIncome ? "其他收入" : "其他"
    }
}

enum SampleData {
    // 本機範例，僅供最小驗證版版面與流程測試。
    // TODO: 後端 API 定案後改抓真實資料（網頁版現有 2,916 筆尚未接上）。
    static let entries: [LedgerEntry] = [
        LedgerEntry(ledger: .daily, isIncome: false, title: "午餐（美團）", category: "飲食", amountTWD: 98, date: .now),
        LedgerEntry(ledger: .daily, isIncome: false, title: "晚餐", category: "飲食", amountTWD: 108, date: .now),
        LedgerEntry(ledger: .daily, isIncome: true, title: "無錫房租收入", category: "無錫房租", amountTWD: 5_440, date: .now),
        LedgerEntry(ledger: .stock, isIncome: true, title: "正2", category: "投資", amountTWD: 5_615, date: .now),
        LedgerEntry(ledger: .stock, isIncome: true, title: "反一", category: "投資", amountTWD: 16_566, date: .now),
    ]
}
