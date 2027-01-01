import WidgetKit
import SwiftUI

struct LedgerEntryTimeline: TimelineEntry {
    let date: Date
    let ledger: LedgerKind
    let summary: LedgerSummary
    let payments: [UpcomingPayment]
}

struct LedgerProvider: TimelineProvider {
    func placeholder(in context: Context) -> LedgerEntryTimeline {
        LedgerEntryTimeline(date: .now, ledger: .daily,
                            summary: SampleSummary.summary(for: .daily),
                            payments: PaymentSeeds.upcomingForWidget(limit: 10))
    }

    func getSnapshot(in context: Context, completion: @escaping (LedgerEntryTimeline) -> Void) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LedgerEntryTimeline>) -> Void) {
        // TODO: 後端定案後改抓 API 真實摘要；目前範例數字＋繳費種子倒數。
        let entry = LedgerEntryTimeline(date: .now, ledger: .daily,
                                        summary: SampleSummary.summary(for: .daily),
                                        payments: PaymentSeeds.upcomingForWidget(limit: 10))
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: .now) ?? .now
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

struct LedgerWidgetView: View {
    var entry: LedgerEntryTimeline
    @Environment(\.widgetFamily) var family

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallView
            case .systemMedium:
                mediumView
            default:
                largeView
            }
        }
        .containerBackground(.background, for: .widget)
    }

    // MARK: - 大型：收支大字＋三格＋繳費表格（一周內）＋真按鈕

    private var largeView: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            summaryRow(fontSize: 28)
            HStack(spacing: 8) {
                statCell(value: entry.summary.todayExpense, label: "今日支出")
                statCell(value: entry.summary.weekExpense, label: "本週支出")
                statCell(value: entry.summary.monthExpense, label: "本月支出")
            }
            paymentTable(limit: 5)
            actionButtons
        }
    }

    // MARK: - 中型：左收支右繳費表格（一周內2筆）

    private var mediumView: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("本月收入").font(.caption2).foregroundStyle(.green)
                        Text(formattedAmount(entry.summary.monthIncome))
                            .font(.system(size: 22, weight: .bold)).foregroundStyle(.green)
                            .minimumScaleFactor(0.6).lineLimit(1)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text("本月支出").font(.caption2).foregroundStyle(.red)
                        Text(formattedAmount(entry.summary.monthExpense))
                            .font(.system(size: 22, weight: .bold)).foregroundStyle(.red)
                            .minimumScaleFactor(0.6).lineLimit(1)
                    }
                }
                paymentTable(limit: 2, compact: true)
            }
        }
    }

    // MARK: - 小型：最近1筆繳費倒數

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("即將繳費").font(.caption).bold()
            if let payment = weekPayments.first {
                Text(payment.name)
                    .font(.headline)
                    .lineLimit(2)
                Text(payment.daysText)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(daysColor(daysLeft: payment.daysLeft))
                    .minimumScaleFactor(0.7).lineLimit(1)
                Text("\(dateBadge(payment.dueDate)) \(weekdayText(payment.dueDate))截止")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text("本週無繳費")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Text("記帳程式 v0.3.3").font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - 共用

    private var header: some View {
        HStack {
            Text("記帳・繳費提醒 · \(entry.ledger.rawValue)").font(.caption).bold()
            Spacer()
            Text("v0.3.3").font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func summaryRow(fontSize: CGFloat) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("本月收入 \(entry.summary.monthIncomeCount)筆")
                    .font(.caption2).foregroundStyle(.green)
                Text(formattedAmount(entry.summary.monthIncome))
                    .font(.system(size: fontSize, weight: .bold)).foregroundStyle(.green)
                    .minimumScaleFactor(0.6).lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("本月支出 \(entry.summary.monthExpenseCount)筆")
                    .font(.caption2).foregroundStyle(.red)
                Text(formattedAmount(entry.summary.monthExpense))
                    .font(.system(size: fontSize, weight: .bold)).foregroundStyle(.red)
                    .minimumScaleFactor(0.6).lineLimit(1)
            }
        }
    }

    /// 一周內（含當天/逾期）的繳費項目
    private var weekPayments: [UpcomingPayment] {
        entry.payments.filter { $0.daysLeft <= 7 }
    }

    /// 繳費表格：表頭「日期｜事項｜提醒」，每列只寫日期、事項、剩幾天，不重複副字
    private func paymentTable(limit: Int, compact: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("日期").frame(width: compact ? 40 : 52, alignment: .leading)
                Text("事項").frame(maxWidth: .infinity, alignment: .leading)
                Text("提醒").frame(width: compact ? 52 : 64, alignment: .trailing)
            }
            .font(.caption2.bold())
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            Divider()
            if weekPayments.isEmpty {
                Text("本週無繳費")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8).padding(.vertical, 6)
            } else {
                ForEach(Array(weekPayments.prefix(limit))) { payment in
                    paymentRow(payment, compact: compact)
                    if payment.id != weekPayments.prefix(limit).last?.id {
                        Divider().padding(.leading, 8)
                    }
                }
            }
        }
        .background(Color.secondary.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func paymentRow(_ payment: UpcomingPayment, compact: Bool) -> some View {
        HStack(spacing: 8) {
            Text("\(dateBadge(payment.dueDate)) \(weekdayText(payment.dueDate))")
                .font(compact ? .caption : .subheadline)
                .frame(width: compact ? 40 : 52, alignment: .leading)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(payment.name)
                .font(compact ? .caption.bold() : .subheadline.bold())
                .frame(maxWidth: .infinity, alignment: .leading)
                .lineLimit(1)
            Text(payment.daysText)
                .font(compact ? .caption.bold() : .subheadline.bold())
                .foregroundStyle(daysColor(daysLeft: payment.daysLeft))
                .frame(width: compact ? 52 : 64, alignment: .trailing)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, compact ? 5 : 6)
    }

    /// 互動小工具真按鈕（AppIntent）：分別直達拍照／記一筆畫面
    private var actionButtons: some View {
        HStack(spacing: 8) {
            Button(intent: OpenLedgerIntent(action: .photo, ledger: entry.ledger)) {
                Label("拍照記帳", systemImage: "camera.fill")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                    .background(Color.orange).foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)

            Button(intent: OpenLedgerIntent(action: .add, ledger: entry.ledger)) {
                Label("記一筆", systemImage: "plus")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                    .background(Color.green).foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
        }
    }

    private func badgeColor(daysLeft: Int) -> Color {
        if daysLeft < 0 { return Color(red: 0.45, green: 0.05, blue: 0.05) }
        if daysLeft == 0 { return .red }
        if daysLeft <= 3 { return .orange }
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

    private func statCell(value: Int, label: String) -> some View {
        VStack(spacing: 2) {
            Text(formattedAmount(value))
                .font(.system(size: 18, weight: .bold)).foregroundStyle(.red)
                .minimumScaleFactor(0.6).lineLimit(1)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color.secondary.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

struct LedgerWidget: Widget {
    let kind = "LedgerWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: LedgerProvider()) { entry in
            LedgerWidgetView(entry: entry)
        }
        .configurationDisplayName("記帳・繳費提醒")
        .description("本月收支、即將繳費與拍照記帳")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct LedgerWidgetBundle: WidgetBundle {
    var body: some Widget {
        LedgerWidget()
    }
}
