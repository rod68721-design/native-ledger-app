# 記帳程式（原生 iOS 最小驗證版）

SwiftUI 原生 App + WidgetKit 互動小工具。目的：驗證「小工具真按鈕」整條鏈
（拍照記帳／記一筆分別直達對應畫面），這是網頁空間小工具做不到的。

## 現況（v0.1.0）

- 生活費用／投資理財切換、本月收入支出大字、今日／本週／本月三格
- 小工具（中／大）含拍照記帳、記一筆兩個真按鈕（AppIntent，開 App 直達畫面）
- 拍照畫面：真機開相機、無相機退相簿選圖
- **資料是本機範例，尚未連後端**；網頁版現有 2,916 筆還沒接上（API 介面已預留，見 `App/APIClient.swift` 的 TODO）

## 編譯（免費，不用 Mac）

GitHub Actions 用 macOS 機器編譯未簽名 IPA：

1. 推送到 `main` 或在 Actions 頁手動 Run workflow
2. 編譯約 10 分鐘，完成後在該次 run 的 Artifacts 下載 `LedgerApp-unsigned-ipa`
3. 解壓得到 `LedgerApp-unsigned.ipa`（未簽名，不能直接點開安裝，要用下面方式簽名）

私有 repo 注意：macOS 分鐘以 10 倍扣免費額度，偶爾編譯夠用；公開 repo 則不限。

## 安裝到 iPhone（免費 Apple ID 簽名）

用自己的 Apple ID 免費簽名，不用 Apple 開發者帳號（US$99/年）。
**密碼只在你手機／電腦的工具裡輸入，不要給任何人。**

### 方式一：SideStore（推薦，之後手機上續簽）

1. 電腦（Windows/Mac）依 SideStore 官網說明做第一次配對安裝（需電腦一次）
2. iPhone 開 SideStore → My Apps → ＋ → 選下載好的 `LedgerApp-unsigned.ipa`
3. 用自己的 Apple ID 登入簽名，App 出現在主畫面
4. 設定 → 一般 → VPN 與裝置管理 → 信任自己的 Apple ID
5. 長按主畫面 → 加入小工具 → 記帳程式（中或大）

### 方式二：AltStore

1. 家裡常開的 Windows/Mac 裝 AltServer，iPhone 裝 AltStore（第一次需電腦＋同 Wi-Fi）
2. AltStore → My Apps → ＋ → 選 IPA，用自己的 Apple ID 簽名安裝
3. 之後手機與電腦同 Wi-Fi 時 AltServer 會自動續簽

## 7 天續簽（免費簽名限制）

- 免費 Apple ID 簽名 **7 天到期**，到期 App 打不開（資料還在，不要刪 App）
- SideStore：開 SideStore 按 Refresh All 續簽（手機上完成，不用電腦）
- AltStore：與裝 AltServer 的電腦同 Wi-Fi 時自動續簽，或手動 Refresh All
- 付費開發者帳號才有一年效期，目前不用買

## App ID 額度（免費帳號）

- 同時最多 3 個側載 App（SideStore/AltStore 本身佔 1 個）
- 每 7 天最多 10 個 App ID；本 App 本體 1 個＋小工具 extension 1 個，共用 2 個，夠用
- 若出現 App ID 不足，等舊的 7 天過期後再裝

## 專案結構

- `project.yml`：XcodeGen 專案定義（免手寫 pbxproj）
- `App/`：SwiftUI App（主畫面、記一筆、拍照、API 介面預留）
- `Widget/`：WidgetKit 互動小工具
- `Shared/`：App 與小工具共用（AppIntent、帳本定義、範例摘要）
- `.github/workflows/build-ios.yml`：雲端編譯未簽名 IPA

本機有 Mac 時：`brew install xcodegen && xcodegen generate` 後用 Xcode 開
`LedgerApp.xcodeproj`。
