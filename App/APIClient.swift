import Foundation

/// 後端 API 介面預留。後端尚未定案，目前全部回範例資料。
/// TODO: 定案後實作 URLSession 版本：
/// - 驗證方式（token 不可寫死在程式碼，登入後存 Keychain）
/// - GET 本月摘要（兩帳本）、GET 明細、POST 新增（含照片上傳與 OCR）
/// - 與網頁版記帳程式 2,916 筆資料同步，判重規則沿用既有定案
protocol LedgerAPIClient {
    func summary(for ledger: LedgerKind) async throws -> LedgerSummary
    func entries(for ledger: LedgerKind) async throws -> [LedgerEntry]
}

struct SampleAPIClient: LedgerAPIClient {
    func summary(for ledger: LedgerKind) async throws -> LedgerSummary {
        SampleSummary.summary(for: ledger)
    }

    func entries(for ledger: LedgerKind) async throws -> [LedgerEntry] {
        SampleData.entries.filter { $0.ledger == ledger }
    }
}
