import SwiftUI

struct ContentView: View {
    @State private var ledger: LedgerKind = .daily
    @State private var showAddSheet = false
    @State private var showCameraSheet = false
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var recurringStore = RecurringStore()

    private var summary: LedgerSummary { SampleSummary.summary(for: ledger) }
    private var entries: [LedgerEntry] { SampleData.entries.filter { $0.ledger == ledger } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("帳本", selection: $ledger) {
                        ForEach(LedgerKind.allCases) { kind in
                            Text(kind.rawValue).tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)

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

                    NavigationLink {
                        RecurringExpensesView(store: recurringStore)
                    } label: {
                        HStack {
                            Label("固定開銷", systemImage: "calendar.badge.clock")
                            Spacer()
                            Text("每月約 NT$ \(formattedAmount(recurringStore.monthlyTotalTWD))")
                                .foregroundStyle(.secondary)
                            Image(systemName: "chevron.right")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 12)
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("最近明細（範例資料）").font(.headline)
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

                    Text("最小驗證版 v0.3.2：資料為本機範例，尚未連後端")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding()
            }
            .navigationTitle("記帳程式")
            .sheet(isPresented: $showAddSheet) {
                AddEntryView(ledger: ledger)
            }
            .sheet(isPresented: $showCameraSheet) {
                CameraEntryView(ledger: ledger)
            }
            .onAppear { consumePendingAction(); recurringStore.generateDueEntries() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { consumePendingAction() }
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
    }

    private func categoryLabel(_ entry: LedgerEntry) -> String {
        let group = CategoryGroups.group(for: entry.category, isIncome: entry.isIncome)
        return group == entry.category ? entry.category : "\(group)・\(entry.category)"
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
