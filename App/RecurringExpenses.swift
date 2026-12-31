import Foundation
import SwiftUI

/// 固定開銷（與網頁版 v19 同步）
/// 本機範例階段：資料存 UserDefaults，尚未連後端 API。
/// 到期自動產生該月支出，同月只一筆（以 recurringId + 年月防重複），
/// 刪掉自動產生的紀錄不重生（generation 紀錄保留）。
struct RecurringExpense: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var amount: Double
    var currency: String          // TWD / CNY / JPY
    var dueDay: Int              // 每月扣款日 1...31（月底自動夾限）
    var category: String
    var member: String
    var ledgerRaw: String        // LedgerKind rawValue
    var enabled: Bool
    var startYearMonth: String   // "2027-01" 起自動產生

    var ledger: LedgerKind { LedgerKind(rawValue: ledgerRaw) ?? .daily }

    var amountText: String {
        let symbol: String
        switch currency {
        case "CNY": symbol = "¥"
        case "JPY": symbol = "¥"
        default: symbol = "NT$"
        }
        return "\(symbol) \(formattedAmount(Int(amount.rounded())))"
    }

    /// 下次扣款日（含今天）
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

struct GeneratedRecurringEntry: Identifiable, Codable {
    var id: UUID
    var recurringId: UUID
    var yearMonth: String        // "2027-01"
    var title: String
    var category: String
    var amount: Double
    var currency: String
    var date: Date
    var ledgerRaw: String
}

@MainActor
final class RecurringStore: ObservableObject {
    @Published var items: [RecurringExpense] = []
    @Published var generated: [GeneratedRecurringEntry] = []

    private let itemsKey = "recurringExpenses.v1"
    private let generatedKey = "recurringGenerated.v1"
    private let seededKey = "recurringSeeded.v1"
    private let seededManagementFeeKey = "recurringSeededManagementFee.v1"

    /// 範例匯率（僅供每月合計估算，後端接上後改扣款當天匯率）
    static let sampleCNYRate = 4.96
    static let sampleJPYRate = 0.205

    init() {
        load()
        if !UserDefaults.standard.bool(forKey: seededKey) {
            items = Self.defaults
            UserDefaults.standard.set(true, forKey: seededKey)
            save()
        }
        // 既有安裝補建淡水管理費（只補一次，刪掉不重建）
        if !UserDefaults.standard.bool(forKey: seededManagementFeeKey) {
            if !items.contains(where: { $0.name == "淡水管理費" }),
               let fee = Self.defaults.first(where: { $0.name == "淡水管理費" }) {
                items.append(fee)
            }
            UserDefaults.standard.set(true, forKey: seededManagementFeeKey)
            save()
        }
        generateDueEntries()
    }

    static var defaults: [RecurringExpense] {
        [
            RecurringExpense(id: UUID(), name: "房貸", amount: 50_180, currency: "TWD",
                             dueDay: 15, category: "居家", member: "自己",
                             ledgerRaw: LedgerKind.daily.rawValue, enabled: true,
                             startYearMonth: "2027-01"),
            RecurringExpense(id: UUID(), name: "老婆生活費", amount: 20_000, currency: "TWD",
                             dueDay: 5, category: "老婆生活費", member: "老婆",
                             ledgerRaw: LedgerKind.daily.rawValue, enabled: true,
                             startYearMonth: "2027-01"),
            RecurringExpense(id: UUID(), name: "老婆生活費（人民幣）", amount: 1_000, currency: "CNY",
                             dueDay: 5, category: "老婆生活費", member: "老婆",
                             ledgerRaw: LedgerKind.daily.rawValue, enabled: true,
                             startYearMonth: "2027-01"),
            RecurringExpense(id: UUID(), name: "淡水管理費", amount: 3_144, currency: "TWD",
                             dueDay: 25, category: "居家", member: "自己",
                             ledgerRaw: LedgerKind.daily.rawValue, enabled: true,
                             startYearMonth: "2027-01"),
        ]
    }

    var enabledItems: [RecurringExpense] { items.filter(\.enabled) }

    /// 每月合計估算（台幣，人民幣/日幣以範例匯率換算）
    var monthlyTotalTWD: Int {
        Int(enabledItems.reduce(0) { sum, item in
            switch item.currency {
            case "CNY": return sum + item.amount * Self.sampleCNYRate
            case "JPY": return sum + item.amount * Self.sampleJPYRate
            default: return sum + item.amount
            }
        }.rounded())
    }

    func upsert(_ item: RecurringExpense) {
        if let idx = items.firstIndex(where: { $0.id == item.id }) {
            items[idx] = item
        } else {
            items.append(item)
        }
        save()
        generateDueEntries()
    }

    func delete(_ item: RecurringExpense) {
        items.removeAll { $0.id == item.id }
        save()
    }

    func setEnabled(_ item: RecurringExpense, _ enabled: Bool) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[idx].enabled = enabled
        save()
        if enabled { generateDueEntries() }
    }

    /// 到期自動產生本月支出（同月只一筆，刪掉不重生）
    func generateDueEntries(today: Date = .now) {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month, .day], from: today)
        guard let year = comps.year, let month = comps.month, let day = comps.day else { return }
        let ym = String(format: "%04d-%02d", year, month)
        var changed = false
        for item in items where item.enabled {
            guard ym >= item.startYearMonth else { continue }
            let days = cal.range(of: .day, in: .month, for: today)?.count ?? 28
            guard day >= min(item.dueDay, days) else { continue }
            let exists = generated.contains { $0.recurringId == item.id && $0.yearMonth == ym }
            guard !exists else { continue }
            var dc = DateComponents()
            dc.year = year; dc.month = month; dc.day = min(item.dueDay, days)
            generated.append(GeneratedRecurringEntry(
                id: UUID(), recurringId: item.id, yearMonth: ym,
                title: item.name, category: item.category,
                amount: item.amount, currency: item.currency,
                date: cal.date(from: dc) ?? today, ledgerRaw: item.ledgerRaw))
            changed = true
        }
        if changed { save() }
    }

    private func load() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: itemsKey),
           let decoded = try? JSONDecoder().decode([RecurringExpense].self, from: data) {
            items = decoded
        }
        if let data = defaults.data(forKey: generatedKey),
           let decoded = try? JSONDecoder().decode([GeneratedRecurringEntry].self, from: data) {
            generated = decoded
        }
    }

    private func save() {
        let defaults = UserDefaults.standard
        if let data = try? JSONEncoder().encode(items) {
            defaults.set(data, forKey: itemsKey)
        }
        if let data = try? JSONEncoder().encode(generated) {
            defaults.set(data, forKey: generatedKey)
        }
    }
}

struct RecurringExpensesView: View {
    @ObservedObject var store: RecurringStore
    @State private var editing: RecurringExpense?
    @State private var showAdd = false

    var body: some View {
        List {
            Section {
                HStack {
                    Text("每月合計約")
                    Spacer()
                    Text("NT$ \(formattedAmount(store.monthlyTotalTWD))")
                        .font(.headline).foregroundStyle(.red)
                }
                Text("啟用 \(store.enabledItems.count) 筆・到期自動記帳（人民幣以範例匯率估算）")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("固定開銷") {
                ForEach(store.items) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                            Text("每月 \(item.dueDay) 日・\(item.category)・\(item.member)・下次 \(dueText(item))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(item.amountText)
                            .foregroundStyle(item.enabled ? .red : .secondary)
                        Toggle("", isOn: Binding(
                            get: { item.enabled },
                            set: { store.setEnabled(item, $0) }))
                            .labelsHidden()
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { editing = item }
                }
                .onDelete { offsets in
                    offsets.map { store.items[$0] }.forEach(store.delete)
                }
            }

            if !store.generated.isEmpty {
                Section("已自動產生") {
                    ForEach(store.generated.sorted { $0.date > $1.date }) { entry in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.title)
                                Text("\(entry.yearMonth)・固定開銷")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("-\(formattedAmount(Int(entry.amount.rounded()))) \(entry.currency)")
                                .foregroundStyle(.red)
                        }
                    }
                }
            }
        }
        .navigationTitle("固定開銷")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showAdd) {
            RecurringEditView(store: store, item: nil)
        }
        .sheet(item: $editing) { item in
            RecurringEditView(store: store, item: item)
        }
        .onAppear { store.generateDueEntries() }
    }

    private func dueText(_ item: RecurringExpense) -> String {
        let f = DateFormatter()
        f.dateFormat = "M/d"
        return f.string(from: item.nextDueDate())
    }
}

struct RecurringEditView: View {
    @ObservedObject var store: RecurringStore
    var item: RecurringExpense?

    @State private var name = ""
    @State private var amount = ""
    @State private var currency = "TWD"
    @State private var dueDay = 1
    @State private var category = "其他"
    @State private var member = "自己"
    @State private var ledger: LedgerKind = .daily
    @State private var enabled = true
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                TextField("名稱", text: $name)
                HStack {
                    TextField("金額", text: $amount).keyboardType(.decimalPad)
                    Picker("幣別", selection: $currency) {
                        Text("台幣").tag("TWD")
                        Text("人民幣").tag("CNY")
                        Text("日幣").tag("JPY")
                    }
                    .labelsHidden()
                }
                Stepper("每月 \(dueDay) 日扣款", value: $dueDay, in: 1...31)
                TextField("分類", text: $category)
                TextField("花給誰", text: $member)
                Picker("帳本", selection: $ledger) {
                    ForEach(LedgerKind.allCases) { kind in
                        Text(kind.rawValue).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                Toggle("啟用", isOn: $enabled)
            }
            .navigationTitle(item == nil ? "新增固定開銷" : "編輯固定開銷")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") { save() }
                        .disabled(name.isEmpty || Double(amount) == nil)
                }
            }
            .onAppear {
                if let item {
                    name = item.name
                    amount = String(format: "%g", item.amount)
                    currency = item.currency
                    dueDay = item.dueDay
                    category = item.category
                    member = item.member
                    ledger = item.ledger
                    enabled = item.enabled
                }
            }
        }
    }

    private func save() {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month], from: .now)
        let ym = String(format: "%04d-%02d", comps.year ?? 2027, comps.month ?? 1)
        store.upsert(RecurringExpense(
            id: item?.id ?? UUID(), name: name,
            amount: Double(amount) ?? 0, currency: currency,
            dueDay: dueDay, category: category, member: member,
            ledgerRaw: ledger.rawValue, enabled: enabled,
            startYearMonth: item?.startYearMonth ?? ym))
        dismiss()
    }
}
