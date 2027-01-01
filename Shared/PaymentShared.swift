import Foundation

/// 繳費提醒（與網頁版 v22 同步併入記帳程式）
/// 只提醒日期、不顯示金額；固定開銷才顯示金額並自動記帳。
/// 本機範例階段：App 存 UserDefaults，Widget 用種子＋固定開銷預設計算倒數。
/// TODO: 後端 API / App Group 接上後，App 與 Widget 改讀同一份真實資料。
enum PaymentRecurrence: String, Codable, CaseIterable, Identifiable {
    case monthly
    case bimonthly
    case once

    var id: String { rawValue }

    var label: String {
        switch self {
        case .monthly: return "每月"
        case .bimonthly: return "雙月"
        case .once: return "一次"
        }
    }

    var monthsToAdvance: Int {
        switch self {
        case .monthly: return 1
        case .bimonthly: return 2
        case .once: return 0
        }
    }
}

struct PaymentReminder: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var dueDate: Date
    var recurrence: PaymentRecurrence
    var remindDaysBefore: Int
    var category: String   // utility / telecom / credit_card / other
    var note: String
    var active: Bool

    var categoryLabel: String {
        switch category {
        case "utility": return "水電瓦斯"
        case "telecom": return "電信"
        case "credit_card": return "信用卡"
        default: return "其他"
        }
    }

    var subtitle: String {
        "繳費提醒・\(recurrence.label)・提前\(remindDaysBefore)天"
    }
}

/// 固定開銷的輕量預設（Widget 倒數用，與 App RecurringStore.defaults 同步維護）
struct FixedExpenseDefault {
    var name: String
    var amount: Double
    var currency: String
    var dueDay: Int

    var amountText: String {
        let symbol = currency == "TWD" ? "NT$" : "¥"
        return "\(symbol)\(formattedAmount(Int(amount.rounded())))"
    }

    func nextDueDate(from today: Date = .now) -> Date {
        let cal = Calendar.current
        for offset in 0...1 {
            guard let month = cal.date(byAdding: .month, value: offset, to: today) else { continue }
            let comps = cal.dateComponents([.year, .month], from: month)
            let days = cal.range(of: .day, in: .month, for: month)?.count ?? 28
            var dc = DateComponents()
            dc.year = comps.year; dc.month = comps.month
            dc.day = min(dueDay, days)
            if let date = cal.date(from: dc),
               cal.startOfDay(for: date) >= cal.startOfDay(for: today) {
                return date
            }
        }
        return today
    }
}

/// 繳費清單一列（繳費提醒或固定開銷），App 與 Widget 共用排序/倒數邏輯
struct UpcomingPayment: Identifiable {
    var id: String
    var name: String
    var dueDate: Date
    var isFixed: Bool
    var amountText: String?   // 固定開銷才有；繳費提醒 nil（只提醒日期）
    var subtitle: String

    var daysLeft: Int {
        let cal = Calendar.current
        return cal.dateComponents([.day],
                                  from: cal.startOfDay(for: .now),
                                  to: cal.startOfDay(for: dueDate)).day ?? 0
    }

    var daysText: String {
        if daysLeft < 0 { return "逾期 \(-daysLeft) 天" }
        if daysLeft == 0 { return "今天截止" }
        return "剩 \(daysLeft) 天"
    }
}

enum PaymentSeeds {
    static func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var dc = DateComponents()
        dc.year = year; dc.month = month; dc.day = day
        return Calendar.current.date(from: dc) ?? .now
    }

    /// 內建種子繳費提醒 7 筆（首次開啟種入一次，刪掉不重生）
    static var reminders: [PaymentReminder] {
        let cardNote = "截止日遇假日順延不提前，每月依帳單確認實際截止日。"
        return [
            PaymentReminder(id: UUID(), name: "淡水瓦斯費", dueDate: date(2027, 1, 4),
                            recurrence: .bimonthly, remindDaysBefore: 3,
                            category: "utility", note: "每 2 個月繳一次。", active: true),
            PaymentReminder(id: UUID(), name: "電費", dueDate: date(2027, 1, 6),
                            recurrence: .bimonthly, remindDaysBefore: 3,
                            category: "utility", note: "電費雙月一次。", active: true),
            PaymentReminder(id: UUID(), name: "電話費", dueDate: date(2027, 1, 11),
                            recurrence: .monthly, remindDaysBefore: 3,
                            category: "telecom", note: "每月一次，遇假日順延不提前。", active: true),
            PaymentReminder(id: UUID(), name: "水費", dueDate: date(2027, 1, 21),
                            recurrence: .bimonthly, remindDaysBefore: 7,
                            category: "utility", note: "推估日期，實際以帳單為準。", active: true),
            PaymentReminder(id: UUID(), name: "中國信託信用卡", dueDate: date(2027, 1, 23),
                            recurrence: .monthly, remindDaysBefore: 3,
                            category: "credit_card", note: cardNote, active: true),
            PaymentReminder(id: UUID(), name: "聯邦吉鶴卡", dueDate: date(2027, 1, 24),
                            recurrence: .monthly, remindDaysBefore: 3,
                            category: "credit_card", note: cardNote, active: true),
            PaymentReminder(id: UUID(), name: "星展 eco 永續卡", dueDate: date(2027, 2, 4),
                            recurrence: .monthly, remindDaysBefore: 3,
                            category: "credit_card", note: cardNote, active: true),
        ]
    }

    /// 固定開銷預設（與 App RecurringStore.defaults 一致；老婆生活費台幣＋人民幣合併顯示）
    static var fixedDefaults: [FixedExpenseDefault] {
        [
            FixedExpenseDefault(name: "老婆生活費", amount: 20_000, currency: "TWD", dueDay: 5),
            FixedExpenseDefault(name: "房貸", amount: 50_180, currency: "TWD", dueDay: 15),
            FixedExpenseDefault(name: "淡水管理費", amount: 3_144, currency: "TWD", dueDay: 25),
        ]
    }

    /// Widget 用：種子提醒（過期自動依週期推到下一個未來日期）＋固定開銷預設，依日期排序
    static func upcomingForWidget(limit: Int) -> [UpcomingPayment] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        var rows: [UpcomingPayment] = reminders.map { reminder in
            var due = cal.startOfDay(for: reminder.dueDate)
            let step = reminder.recurrence.monthsToAdvance
            while due < today, step > 0,
                  let next = cal.date(byAdding: .month, value: step, to: due) {
                due = next
            }
            return UpcomingPayment(id: "seed-\(reminder.name)", name: reminder.name,
                                   dueDate: due, isFixed: false, amountText: nil,
                                   subtitle: reminder.subtitle)
        }
        rows += fixedDefaults.map { fixed in
            let amount = fixed.name == "老婆生活費" ? "NT$20,000+¥1,000" : fixed.amountText
            return UpcomingPayment(id: "fixed-\(fixed.name)", name: fixed.name,
                                   dueDate: fixed.nextDueDate(), isFixed: true,
                                   amountText: amount,
                                   subtitle: "固定開銷・自動記帳")
        }
        return Array(rows.sorted { $0.dueDate < $1.dueDate }.prefix(limit))
    }
}
