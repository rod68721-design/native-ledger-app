import WidgetKit
import SwiftUI

struct LedgerEntryTimeline: TimelineEntry {
    let date: Date
    let ledger: LedgerKind
    let summary: LedgerSummary
}

struct LedgerProvider: TimelineProvider {
    func placeholder(in context: Context) -> LedgerEntryTimeline {
        LedgerEntryTimeline(date: .now, ledger: .daily, summary: SampleSummary.summary(for: .daily))
    }

    func getSnapshot(in context: Context, completion: @escaping (LedgerEntryTimeline) -> Void) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LedgerEntryTimeline>) -> Void) {
        // TODO: 後端定案後改抓 API 真實摘要；目前範例數字。
        let entry = LedgerEntryTimeline(date: .now, ledger: .daily,
                                        summary: SampleSummary.summary(for: .daily))
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: .now) ?? .now
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

struct LedgerWidgetView: View {
    var entry: LedgerEntryTimeline
    @Environment(\.widgetFamily) var family

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("記帳程式 · \(entry.ledger.rawValue)").font(.caption).bold()
                Spacer()
                Text("v0.2").font(.caption2).foregroundStyle(.secondary)
            }

            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("本月收入 \(entry.summary.monthIncomeCount)筆")
                        .font(.caption2).foregroundStyle(.green)
                    Text(formattedAmount(entry.summary.monthIncome))
                        .font(.system(size: 28, weight: .bold)).foregroundStyle(.green)
                        .minimumScaleFactor(0.6).lineLimit(1)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("本月支出 \(entry.summary.monthExpenseCount)筆")
                        .font(.caption2).foregroundStyle(.red)
                    Text(formattedAmount(entry.summary.monthExpense))
                        .font(.system(size: 28, weight: .bold)).foregroundStyle(.red)
                        .minimumScaleFactor(0.6).lineLimit(1)
                }
            }

            if family == .systemLarge {
                HStack(spacing: 8) {
                    statCell(value: entry.summary.todayExpense, label: "今日支出")
                    statCell(value: entry.summary.weekExpense, label: "本週支出")
                    statCell(value: entry.summary.monthExpense, label: "本月支出")
                }
            }

            // 互動小工具真按鈕（AppIntent）：分別直達拍照／記一筆畫面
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
        .containerBackground(.background, for: .widget)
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
        .configurationDisplayName("記帳程式")
        .description("本月收支與拍照記帳")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

@main
struct LedgerWidgetBundle: WidgetBundle {
    var body: some Widget {
        LedgerWidget()
    }
}
