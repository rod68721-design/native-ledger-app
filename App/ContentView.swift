import SwiftUI

enum AppTab: Hashable {
    case calendar
    case detail
    case category
    case payment
    case more
}

struct ContentView: View {
    @State private var ledger: LedgerKind = .daily
    @State private var tab: AppTab = .calendar
    @State private var showAddSheet = false
    @State private var showCameraSheet = false
    @State private var selectedDay: Int? = nil
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var recurringStore = RecurringStore()
    @StateObject private var paymentStore = PaymentStore()

    private var summary: LedgerSummary { SampleSummary.summary(for: ledger) }
    private var entries: [LedgerEntry] { SampleData.entries.filter { $0.ledger == ledger } }

    /// 繳費分頁小標：最近一筆剩 ≤3 天才掛
    private var paymentBadge: String? {
        guard let nearest = paymentStore.nearestPayment(recurring: recurringStore),
              nearest.daysLeft <= 3 else { return nil }
        if nearest.daysLeft < 0 { return "逾期" }
        if nearest.daysLeft == 0 { return "今天" }
        return "\(nearest.daysLeft)天"
    }

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { calendarTab }
                .tabItem { Label("月曆", systemImage: "calendar") }
                .tag(AppTab.calendar)

            NavigationStack { detailTab }
                .tabItem { Label("明細", systemImage: "list.bullet") }
                .tag(AppTab.detail)

            NavigationStack { categoryTab }
                .tabItem { Label("分類", systemImage: "chart.pie") }
                .tag(AppTab.category)

            NavigationStack {
                PaymentListView(paymentStore: paymentStore, recurringStore: recurringStore)
            }
            .tabItem { Label("繳費", systemImage: "creditcard") }
            .badge(paymentBadge)
            .tag(AppTab.payment)

            NavigationStack { moreTab }
                .tabItem { Label("更多", systemImage: "ellipsis.circle") }
                .tag(AppTab.more)
        }
        .sheet(isPresented: $showAddSheet) {
            AddEntryView(ledger: ledger)
        }
        .sheet(isPresented: $showCameraSheet) {
            CameraEntryView(ledger: ledger)
        }
        .onAppear {
            consumePendingAction()
            recurringStore.generateDueEntries()
            PaymentNotifications.requestAndReschedule(reminders: paymentStore.activeReminders)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                consumePendingAction()
                recurringStore.generateDueEntries()
                PaymentNotifications.reschedule(reminders: paymentStore.activeReminders)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .ledgerPendingAction)) { _ in
            consumePendingAction()
        }
        .onOpenURL { url in
            // 備援通道：ledgerapp://photo 或 ledgerapp://add
            switch url.host {
            case "photo": showCameraSheet = true
            case "add": showAddSheet = true
            default: break
            }
        }
    }

    // MARK: - 月曆（首頁）

    private var calendarTab: some View {
        ScrollView {
            VStack(spacing: 16) {
                ledgerPicker

                if let nearest = paymentStore.nearestPayment(recurring: recurringStore),
                   nearest.daysLeft <= 3 {
                    Button {
                        tab = .payment
                    } label: {
                        HStack {
                            Image(systemName: "exclamationmark.circle.fill")
                            Text("即將繳費：\(nearest.name) \(dateText(nearest.dueDate))，\(nearest.daysText)")
                                .font(.subheadline.bold())
                                .multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.orange.opacity(0.18))
                        .foregroundStyle(Color.orange)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }

                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("本月收入 \(summary.monthIncomeCount)筆")
                            .font(.subheadline).foregroundStyle(.green)
                        Text(formattedAmount(summary.monthIncome))
                            .font(.system(size: 40, weight: .bold)).foregroundStyle(.green)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("本月支出 \(summary.monthExpenseCount)筆")
                            .font(.subheadline).foregroundStyle(.red)
                        Text(formattedAmount(summary.monthExpense))
                            .font(.system(size: 40, weight: .bold)).foregroundStyle(.red)
                    }
                }

                HStack(spacing: 12) {
                    statCell(value: summary.todayExpense, label: "今日支出")
                    statCell(value: summary.weekExpense, label: "本週支出")
                    statCell(value: summary.monthExpense, label: "本月支出")
                }

                if ledger == .daily { monthCalendar }

                actionButtons

                entryList(title: "最近明細（範例資料）")

                Text("試看版 v0.4.1：資料為本機範例，尚未連後端")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
        }
        .navigationTitle("記帳程式")
    }


    // MARK: - 本月月曆（繳費/固定到期日標籤，生活費用才顯示）

    private var monthCalendar: some View {
        let cal = Calendar.current
        let now = Date.now
        let comps = cal.dateComponents([.year, .month], from: now)
        let first = cal.date(from: comps) ?? now
        let dayCount = cal.range(of: .day, in: .month, for: now)?.count ?? 30
        let lead = cal.component(.weekday, from: first) - 1
        let cells: [Int?] = Array(repeating: nil, count: lead) + Array(1...dayCount)
        return VStack(alignment: .leading, spacing: 8) {
            Text("\(comps.year ?? 0)年\(comps.month ?? 0)月")
                .font(.headline)
            HStack(spacing: 0) {
                ForEach(["日", "一", "二", "三", "四", "五", "六"], id: \.self) { w in
                    Text(w).font(.caption2.bold()).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                    if let day {
                        calendarCell(day: day, year: comps.year ?? 0, month: comps.month ?? 0)
                    } else {
                        Color.clear.frame(height: 52)
                    }
                }
            }
            HStack(spacing: 14) {
                Label("繳費", systemImage: "circle.fill").foregroundStyle(.orange)
                Label("固定開銷", systemImage: "circle.fill").foregroundStyle(.blue)
            }
            .font(.caption2)
            if let selectedDay {
                let items = calendarItems(day: selectedDay, year: comps.year ?? 0, month: comps.month ?? 0)
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(comps.month ?? 0)/\(selectedDay) 事項").font(.subheadline.bold())
                    if items.isEmpty {
                        Text("無繳費/固定事項").font(.caption).foregroundStyle(.secondary)
                    } else {
                        ForEach(items, id: \.self) { Text($0).font(.caption) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func calendarCell(day: Int, year: Int, month: Int) -> some View {
        let items = calendarItems(day: day, year: year, month: month)
        let today = Calendar.current.component(.day, from: .now)
        return Button { selectedDay = day } label: {
            VStack(spacing: 2) {
                Text("\(day)")
                    .font(.caption.bold())
                    .foregroundStyle(day == today ? Color.white : Color.primary)
                    .frame(width: 20, height: 20)
                    .background(day == today ? Color.red : Color.clear)
                    .clipShape(Circle())
                ForEach(Array(items.prefix(2)), id: \.self) { item in
                    Text(shortName(item))
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(item.hasPrefix("固定") ? Color.blue : Color.orange)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                if items.count > 2 {
                    Text("+\(items.count - 2)").font(.system(size: 9)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .frame(height: 52)
            .frame(maxWidth: .infinity)
            .background(selectedDay == day ? Color.secondary.opacity(0.15) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    private func shortName(_ item: String) -> String {
        item.replacingOccurrences(of: "繳費 ", with: "")
            .replacingOccurrences(of: "固定 ", with: "")
            .replacingOccurrences(of: "淡水", with: "")
            .replacingOccurrences(of: "中國信託信用卡", with: "中信卡")
            .replacingOccurrences(of: "聯邦吉鶴卡", with: "吉鶴卡")
    }

    /// 該日繳費（橘）/固定（藍）事項完整文字
    private func calendarItems(day: Int, year: Int, month: Int) -> [String] {
        let cal = Calendar.current
        var dc = DateComponents(); dc.year = year; dc.month = month; dc.day = day
        guard let target = cal.date(from: dc) else { return [] }
        var result: [String] = []
        for reminder in paymentStore.activeReminders {
            var due = cal.startOfDay(for: reminder.dueDate)
            let step = reminder.recurrence.monthsToAdvance
            if step > 0 {
                while due < target, let next = cal.date(byAdding: .month, value: step, to: due) { due = next }
                while due > target, let prev = cal.date(byAdding: .month, value: -step, to: due) { due = prev }
            }
            if cal.isDate(due, inSameDayAs: target) {
                result.append("繳費 \(reminder.name)（\(reminder.recurrence.label)）")
            }
        }
        var seen = Set<String>()
        for item in recurringStore.enabledItems where item.ledger == .daily {
            let days = cal.range(of: .day, in: .month, for: target)?.count ?? 28
            guard day == min(item.dueDay, days) else { continue }
            let base = item.name.replacingOccurrences(of: "（人民幣）", with: "")
            if seen.insert(base).inserted {
                result.append("固定 \(base) 固定開銷・自動記帳")
            }
        }
        return result
    }

    // MARK: - 明細

    private var detailTab: some View {
        ScrollView {
            VStack(spacing: 16) {
                ledgerPicker
                actionButtons
                entryList(title: "明細（範例資料）")
            }
            .padding()
        }
        .navigationTitle("明細")
    }

    // MARK: - 分類

    private var categoryTab: some View {
        List {
            Section("支出大分類") {
                ForEach(CategoryGroups.expense, id: \.name) { group in
                    HStack {
                        Text(group.name)
                        Spacer()
                        Text(group.categories.joined(separator: "、"))
                            .font(.caption).foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                    }
                }
            }
            Section("收入大分類") {
                ForEach(CategoryGroups.income, id: \.name) { group in
                    HStack {
                        Text(group.name)
                        Spacer()
                        Text(group.categories.joined(separator: "、"))
                            .font(.caption).foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                    }
                }
            }
            Section {
                Text("人情（紅包／白包）獨立大類；稅金歸居家生活。分類金額待後端 API 接上後顯示真實統計。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("分類")
    }

    // MARK: - 更多

    private var moreTab: some View {
        List {
            Section {
                NavigationLink {
                    RecurringExpensesView(store: recurringStore)
                } label: {
                    Label("固定開銷（每月約 NT$ \(formattedAmount(recurringStore.monthlyTotalTWD))）",
                          systemImage: "calendar.badge.clock")
                }
                Button {
                    tab = .payment
                } label: {
                    Label("繳費提醒", systemImage: "creditcard")
                }
            }
            Section("關於") {
                Text("記帳程式 v0.4.1（build 8）試看版")
                Text("資料為本機範例，尚未連後端帳本；繳費提醒與固定開銷為本機種子資料。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("更多")
    }

    // MARK: - 共用元件

    private var ledgerPicker: some View {
        Picker("帳本", selection: $ledger) {
            ForEach(LedgerKind.allCases) { kind in
                Text(kind.rawValue).tag(kind)
            }
        }
        .pickerStyle(.segmented)
    }

    private var actionButtons: some View {
        HStack(spacing: 12) {
            Button {
                showCameraSheet = true
            } label: {
                Label("拍照記帳", systemImage: "camera.fill")
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent).tint(.orange)

            Button {
                showAddSheet = true
            } label: {
                Label("記一筆", systemImage: "plus")
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent).tint(.green)
        }
    }

    private func entryList(title: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            ForEach(entries) { entry in
                HStack {
                    VStack(alignment: .leading) {
                        Text(entry.title)
                        Text(categoryLabel(entry)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(entry.isIncome ? "+" : "-")\(formattedAmount(entry.amountTWD))")
                        .foregroundStyle(entry.isIncome ? .green : .red)
                }
                Divider()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func categoryLabel(_ entry: LedgerEntry) -> String {
        let group = CategoryGroups.group(for: entry.category, isIncome: entry.isIncome)
        return group == entry.category ? entry.category : "\(group)・\(entry.category)"
    }

    private func dateText(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "M/d"
        return f.string(from: date)
    }

    private func statCell(value: Int, label: String) -> some View {
        VStack(spacing: 4) {
            Text(formattedAmount(value))
                .font(.system(size: 24, weight: .bold)).foregroundStyle(.red)
                .minimumScaleFactor(0.6).lineLimit(1)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Color.secondary.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    /// 小工具按鈕（AppIntent）寫入的待處理動作，讀完即清，避免重開。
    private func consumePendingAction() {
        let defaults = UserDefaults.standard
        guard let action = defaults.string(forKey: "pendingAction") else { return }
        let at = defaults.double(forKey: "pendingActionAt")
        defaults.removeObject(forKey: "pendingAction")
        defaults.removeObject(forKey: "pendingActionAt")
        // 超過 60 秒的舊動作不執行（避免隔天開 App 自己跳表單）
        guard Date().timeIntervalSince1970 - at < 60 else { return }
        if let raw = defaults.string(forKey: "pendingLedger"),
           let kind = LedgerKind(rawValue: raw) {
            ledger = kind
        }
        defaults.removeObject(forKey: "pendingLedger")
        switch LedgerAction(rawValue: action) {
        case .photo: showCameraSheet = true
        case .add: showAddSheet = true
        case .none: break
        }
    }
}
