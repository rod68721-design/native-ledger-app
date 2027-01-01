import Foundation
import SwiftUI
import UserNotifications

/// 繳費提醒 store（與網頁版 v22 同步）
/// 本機範例階段：存 UserDefaults，尚未連後端 API。
/// 種子 7 筆首次開啟種入一次，刪掉不重生（與固定開銷同機制）。
struct PaymentCompletion: Identifiable, Codable {
    var id: UUID
    var reminderId: UUID
    var name: String
    var dueDate: Date
    var completedAt: Date
}

@MainActor
final class PaymentStore: ObservableObject {
    @Published var reminders: [PaymentReminder] = []
    @Published var completions: [PaymentCompletion] = []

    private let itemsKey = "paymentReminders.v1"
    private let completionsKey = "paymentCompletions.v1"
    private let seededKey = "paymentRemindersSeeded.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: itemsKey),
           let decoded = try? JSONDecoder().decode([PaymentReminder].self, from: data) {
            reminders = decoded
        }
        if let data = UserDefaults.standard.data(forKey: completionsKey),
           let decoded = try? JSONDecoder().decode([PaymentCompletion].self, from: data) {
            completions = decoded
        }
        if !UserDefaults.standard.bool(forKey: seededKey) {
            if reminders.isEmpty {
                reminders = PaymentSeeds.reminders
            }
            UserDefaults.standard.set(true, forKey: seededKey)
            save()
        }
    }

    var activeReminders: [PaymentReminder] {
        reminders.filter(\.active).sorted { $0.dueDate < $1.dueDate }
    }

    /// 最近一筆（繳費提醒＋固定開銷合併判斷提醒條/分頁小標用）
    func nearestPayment(recurring: RecurringStore) -> UpcomingPayment? {
        combinedUpcoming(recurring: recurring).first
    }

    /// 繳費提醒＋固定開銷同一份清單，依日期排序
    func combinedUpcoming(recurring: RecurringStore) -> [UpcomingPayment] {
        var rows: [UpcomingPayment] = activeReminders.map {
            UpcomingPayment(id: "reminder-\($0.id.uuidString)", name: $0.name,
                            dueDate: $0.dueDate, isFixed: false, amountText: nil,
                            subtitle: $0.subtitle)
        }
        // 固定開銷：同名同日合併金額顯示（老婆生活費 NT$＋¥）
        let enabled = recurring.enabledItems
        var grouped: [String: [RecurringExpense]] = [:]
        for item in enabled {
            let baseName = item.name.replacingOccurrences(of: "（人民幣）", with: "")
            grouped["\(baseName)-\(item.dueDay)", default: []].append(item)
        }
        for (_, items) in grouped {
            guard let first = items.first else { continue }
            let baseName = first.name.replacingOccurrences(of: "（人民幣）", with: "")
            let amount = items.sorted { ($0.currency == "TWD" ? 0 : 1) < ($1.currency == "TWD" ? 0 : 1) }
                .map { $0.amountText.replacingOccurrences(of: " ", with: "") }
                .joined(separator: "+")
            rows.append(UpcomingPayment(
                id: "fixed-\(first.id.uuidString)", name: baseName,
                dueDate: first.nextDueDate(), isFixed: true, amountText: amount,
                subtitle: "固定開銷・自動記帳"))
        }
        return rows.sorted { $0.dueDate < $1.dueDate }
    }

    func upsert(_ reminder: PaymentReminder) {
        if let idx = reminders.firstIndex(where: { $0.id == reminder.id }) {
            reminders[idx] = reminder
        } else {
            reminders.append(reminder)
        }
        save()
        PaymentNotifications.reschedule(reminders: activeReminders)
    }

    func delete(_ reminder: PaymentReminder) {
        reminders.removeAll { $0.id == reminder.id }
        save()
        PaymentNotifications.reschedule(reminders: activeReminders)
    }

    /// 標記已繳：保留已繳紀錄、不產生帳目；週期性自動排下一期（月/雙月）；一次性的停用。
    func markPaid(_ reminder: PaymentReminder) {
        guard let idx = reminders.firstIndex(where: { $0.id == reminder.id }) else { return }
        completions.insert(PaymentCompletion(id: UUID(), reminderId: reminder.id,
                                             name: reminder.name, dueDate: reminder.dueDate,
                                             completedAt: .now), at: 0)
        let step = reminder.recurrence.monthsToAdvance
        if step > 0,
           let next = Calendar.current.date(byAdding: .month, value: step, to: reminder.dueDate) {
            reminders[idx].dueDate = next
        } else {
            reminders[idx].active = false
        }
        save()
        PaymentNotifications.reschedule(reminders: activeReminders)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(reminders) {
            UserDefaults.standard.set(data, forKey: itemsKey)
        }
        if let data = try? JSONEncoder().encode(completions) {
            UserDefaults.standard.set(data, forKey: completionsKey)
        }
    }
}

/// 本機通知：剩 3/2/1 天 09:00、截止當天 09/12/15/18/21。
/// 固定開銷不發繳費通知（自動記帳）。未實機驗證。
enum PaymentNotifications {
    private static let prefix = "payment-"

    static func requestAndReschedule(reminders: [PaymentReminder]) {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .badge, .sound]) { granted, _ in
            guard granted else { return }
            reschedule(reminders: reminders)
        }
    }

    static func reschedule(reminders: [PaymentReminder]) {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { requests in
            let oldIds = requests.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: oldIds)

            let cal = Calendar.current
            var planned: [(Date, String, String)] = []  // (觸發時間, id, 內文)
            for reminder in reminders {
                let dueDay = cal.startOfDay(for: reminder.dueDate)
                for daysBefore in Array(stride(from: max(reminder.remindDaysBefore, 3), through: 1, by: -1)) {
                    guard let day = cal.date(byAdding: .day, value: -daysBefore, to: dueDay),
                          let fire = cal.date(bySettingHour: 9, minute: 0, second: 0, of: day)
                    else { continue }
                    planned.append((fire, "\(prefix)\(reminder.id.uuidString)-d\(daysBefore)",
                                    "\(reminder.name) 剩 \(daysBefore) 天截止"))
                }
                for hour in [9, 12, 15, 18, 21] {
                    guard let fire = cal.date(bySettingHour: hour, minute: 0, second: 0, of: dueDay)
                    else { continue }
                    planned.append((fire, "\(prefix)\(reminder.id.uuidString)-h\(hour)",
                                    "\(reminder.name) 今天截止"))
                }
            }
            // 只排未來時間，總量壓在 iOS 上限（64）以內，依時間取最近 60 則
            let upcoming = planned.filter { $0.0 > .now }
                .sorted { $0.0 < $1.0 }
                .prefix(60)
            for (fire, identifier, body) in upcoming {
                let content = UNMutableNotificationContent()
                content.title = "繳費提醒"
                content.body = body
                content.sound = .default
                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                center.add(UNNotificationRequest(identifier: identifier,
                                                 content: content, trigger: trigger))
            }
        }
    }
}

/// 繳費分頁：繳費提醒＋固定開銷同一份清單依日期排序
struct PaymentListView: View {
    @ObservedObject var paymentStore: PaymentStore
    @ObservedObject var recurringStore: RecurringStore
    @State private var editingReminder: PaymentReminder?
    @State private var showAddReminder = false
    @State private var showAddFixed = false

    var body: some View {
        List {
            Section {
                Text("固定開銷顯示金額並自動記帳；繳費提醒只提醒日期、不顯示金額。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("即將繳費") {
                ForEach(paymentStore.combinedUpcoming(recurring: recurringStore)) { row in
                    paymentRow(row)
                }
            }
            if !paymentStore.completions.isEmpty {
                Section("已繳紀錄") {
                    ForEach(paymentStore.completions) { done in
                        HStack {
                            Text(done.name)
                            Spacer()
                            Text("\(dateBadge(done.dueDate)) 到期・已繳")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section {
                NavigationLink {
                    RecurringExpensesView(store: recurringStore)
                } label: {
                    Label("固定開銷管理（每月約 NT$ \(formattedAmount(recurringStore.monthlyTotalTWD))）",
                          systemImage: "calendar.badge.clock")
                }
            }
        }
        .navigationTitle("繳費")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button { showAddReminder = true } label: {
                        Label("新增繳費提醒", systemImage: "bell")
                    }
                    Button { showAddFixed = true } label: {
                        Label("新增固定開銷", systemImage: "calendar.badge.clock")
                    }
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(isPresented: $showAddReminder) {
            PaymentEditView(store: paymentStore, reminder: nil)
        }
        .sheet(isPresented: $showAddFixed) {
            RecurringEditView(store: recurringStore, item: nil)
        }
        .sheet(item: $editingReminder) { reminder in
            PaymentEditView(store: paymentStore, reminder: reminder)
        }
    }

    @ViewBuilder
    private func paymentRow(_ row: UpcomingPayment) -> some View {
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text(dateBadge(row.dueDate))
                    .font(.subheadline.bold())
                Text(weekdayText(row.dueDate))
                    .font(.caption2)
            }
            .foregroundStyle(.white)
            .frame(width: 52)
            .padding(.vertical, 6)
            .background(badgeColor(daysLeft: row.daysLeft))
            .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 2) {
                Text(row.name)
                Text(row.subtitle)
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text(row.daysText)
                    .font(.subheadline.bold())
                    .foregroundStyle(daysColor(daysLeft: row.daysLeft))
                if let amount = row.amountText {
                    Text(amount).font(.caption).foregroundStyle(.secondary)
                } else if let reminder = reminder(for: row) {
                    Button("標記已繳") {
                        paymentStore.markPaid(reminder)
                    }
                    .font(.caption.bold())
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if let reminder = reminder(for: row) {
                editingReminder = reminder
            }
        }
        .swipeActions(edge: .trailing) {
            if let reminder = reminder(for: row) {
                Button(role: .destructive) {
                    paymentStore.delete(reminder)
                } label: {
                    Label("刪除", systemImage: "trash")
                }
            }
        }
    }

    private func reminder(for row: UpcomingPayment) -> PaymentReminder? {
        guard row.id.hasPrefix("reminder-") else { return nil }
        let uuid = String(row.id.dropFirst("reminder-".count))
        return paymentStore.reminders.first { $0.id.uuidString == uuid }
    }

    private func badgeColor(daysLeft: Int) -> Color {
        if daysLeft < 0 { return Color(red: 0.45, green: 0.05, blue: 0.05) }  // 逾期深紅
        if daysLeft == 0 { return .red }                                       // 當天紅
        if daysLeft <= 3 { return .orange }                                    // 剩3天內橘
        return .teal
    }

    private func daysColor(daysLeft: Int) -> Color {
        if daysLeft < 0 { return Color(red: 0.45, green: 0.05, blue: 0.05) }
        if daysLeft == 0 { return .red }
        if daysLeft <= 3 { return .orange }
        return .primary
    }

    private func dateBadge(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "M/d"
        return f.string(from: date)
    }

    private func weekdayText(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_TW")
        f.dateFormat = "EEE"
        return f.string(from: date)
    }
}

struct PaymentEditView: View {
    @ObservedObject var store: PaymentStore
    var reminder: PaymentReminder?

    @State private var name = ""
    @State private var dueDate = Date.now
    @State private var recurrence: PaymentRecurrence = .monthly
    @State private var remindDaysBefore = 3
    @State private var category = "utility"
    @State private var note = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                TextField("名稱", text: $name)
                DatePicker("到期日", selection: $dueDate, displayedComponents: .date)
                Picker("週期", selection: $recurrence) {
                    ForEach(PaymentRecurrence.allCases) { item in
                        Text(item.label).tag(item)
                    }
                }
                Stepper("提前 \(remindDaysBefore) 天提醒", value: $remindDaysBefore, in: 0...14)
                Picker("分類", selection: $category) {
                    Text("水電瓦斯").tag("utility")
                    Text("電信").tag("telecom")
                    Text("信用卡").tag("credit_card")
                    Text("其他").tag("other")
                }
                TextField("備註", text: $note)
                Text("只提醒日期，不顯示金額。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .navigationTitle(reminder == nil ? "新增繳費提醒" : "編輯繳費提醒")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") { save() }
                        .disabled(name.isEmpty)
                }
            }
            .onAppear {
                if let reminder {
                    name = reminder.name
                    dueDate = reminder.dueDate
                    recurrence = reminder.recurrence
                    remindDaysBefore = reminder.remindDaysBefore
                    category = reminder.category
                    note = reminder.note
                }
            }
        }
    }

    private func save() {
        store.upsert(PaymentReminder(
            id: reminder?.id ?? UUID(), name: name,
            dueDate: Calendar.current.startOfDay(for: dueDate),
            recurrence: recurrence, remindDaysBefore: remindDaysBefore,
            category: category, note: note, active: true))
        dismiss()
    }
}
