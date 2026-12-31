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
