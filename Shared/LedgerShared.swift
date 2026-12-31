import Foundation
import AppIntents

enum LedgerKind: String, CaseIterable, Identifiable {
    case daily = "生活費用"
    case stock = "投資理財"
    var id: String { rawValue }
}

enum LedgerAction: String {
    case photo
    case add
}

/// 小工具真按鈕：點了開 App 並直達對應畫面。
/// openAppWhenRun = true 時 perform 在 App 程序執行，
/// 寫入 UserDefaults 後 ContentView 讀取 pendingAction 開表單。
struct OpenLedgerIntent: AppIntent {
    static var title: LocalizedStringResource = "開啟記帳"
    static var openAppWhenRun: Bool = true

    @Parameter(title: "動作")
    var action: String

    @Parameter(title: "帳本")
    var ledger: String

    init() {
        self.action = LedgerAction.add.rawValue
        self.ledger = LedgerKind.daily.rawValue
    }

    init(action: LedgerAction, ledger: LedgerKind) {
        self.action = action.rawValue
        self.ledger = ledger.rawValue
    }

    func perform() async throws -> some IntentResult {
        let defaults = UserDefaults.standard
        defaults.set(action, forKey: "pendingAction")
        defaults.set(ledger, forKey: "pendingLedger")
        defaults.set(Date().timeIntervalSince1970, forKey: "pendingActionAt")
        NotificationCenter.default.post(name: .ledgerPendingAction, object: nil)
        return .result()
    }
}

extension Notification.Name {
    static let ledgerPendingAction = Notification.Name("ledgerPendingAction")
}

struct LedgerSummary {
    var monthIncome: Int
    var monthExpense: Int
    var monthIncomeCount: Int
    var monthExpenseCount: Int
    var todayExpense: Int
    var weekExpense: Int
}

enum SampleSummary {
    // 本機範例數字（與網頁版 2026 年 12 月顯示一致，僅供版面驗證）
    // TODO: 後端 API 定案後改由 APIClient 抓真實資料，不要把範例當真實帳目。
    static func summary(for ledger: LedgerKind) -> LedgerSummary {
        switch ledger {
        case .daily:
            return LedgerSummary(monthIncome: 81_132, monthExpense: 117_735,
                                 monthIncomeCount: 2, monthExpenseCount: 55,
                                 todayExpense: 0, weekExpense: 7_626)
        case .stock:
            return LedgerSummary(monthIncome: 22_181, monthExpense: 0,
                                 monthIncomeCount: 2, monthExpenseCount: 0,
                                 todayExpense: 0, weekExpense: 0)
        }
    }
}

func formattedAmount(_ value: Int) -> String {
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
}
