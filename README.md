# Kitaeka iOS

個人用 iOS 健身 App：每月設定目標與限制，AI 產生以一週為循環的月課表，到健身房依序完成訓練。完整規格見 `SPEC.md`（以它為準），版面參考 `docs/ui/`。

## 進度

依 `SPEC.md` §13.1 一次做一步。

| 步驟 | 內容 | 狀態 |
|---|---|---|
| 0 | 讀 yomika-ios、確認環境、實作計畫 | 完成 |
| 1 | 專案骨架、四個 Tab、語意色、外觀切換 | 完成 |
| 2 | Models、SwiftData、示範 seed | 完成 |
| 3 | 時間／熱量／驗證純函式與測試 | 完成 |
| 4 | Today、訓練流程、組數紀錄、計時（mock） | 完成 |
| 5 | 多地點、器材、備用替換 | 完成 |
| 6 | 紀錄、月曆、匯出匯入 | 完成 |
| 7 | OpenAI 金鑰、Keychain、連線測試 | 完成（2026-11-28 實機連線成功） |
| 8 | 解析限制、確認條件、生成、驗證、啟用 | 完成（2026-11-28 實機生成並啟用 12 月課表） |
| 9 | 今日縮短、回饋、統計完善 | 完成 |
| — | 首次啟動流程（SPEC §3） | 完成 |
| 10 | 60 筆動作、檢核、圖片、缺圖清單、影片 | 完成（圖片 10 個動作有圖，其餘先用 placeholder；影片先不放） |

## 環境

- Xcode 27.2，iOS 26.0 以上，Swift 6，僅 iPhone、僅直向。
- 無第三方套件。
- 測試機：iPhone 13（iOS 26.5）、iPhone 17（iOS 27.2.1）。不使用模擬器。
- 簽章：免費 Personal Team，bundle id `com.alvin.kitaeka`。Team ID 不進 Git：建立 `Config/Signing.local.xcconfig`，內容一行 `DEVELOPMENT_TEAM = <你的 Team ID>`（Xcode → Settings → Accounts 可查）。免費簽章 7 天到期，到期重新安裝即可，覆蓋安裝不會清掉資料。

## 建置與安裝

用 Xcode 打開 `Kitaeka.xcodeproj`，選接上的 iPhone 執行。命令列（手機需解鎖）：

```sh
xcodebuild -project Kitaeka.xcodeproj -scheme Kitaeka -destination 'id=<裝置 UDID>' -allowProvisioningUpdates build
xcrun devicectl device install app --device <裝置 UDID> <DerivedData>/Build/Products/Debug-iphoneos/Kitaeka.app
```

單元測試（在實機上跑）：

```sh
xcodebuild -project Kitaeka.xcodeproj -scheme Kitaeka -destination 'id=<裝置 UDID>' -allowProvisioningUpdates test
```

## 專案結構

```
Kitaeka/
  App/         App 進入點、TabView
  Core/        Models/（SwiftData 模型與固定詞彙、AI 用量）、Persistence/（ModelContainer、seed 匯入、備份匯出匯入）
               Security/（Keychain、API key）、Networking/（OpenAI Responses API）
               Settings/（外觀）、UI/（語意色、字級、共用元件）
  Features/    Today/ Workout/ Locations/ Plan/ Library/ Progress/ Settings/
  Services/    AIPlanner/（WeeklyTemplate、示範課表）、PlanValidator/（驗證、訓練量政策）
               CalendarPlanner/（LocalDate、展開與版本、日狀態、完成率、月統計）
               WorkoutSession/（時間估算、倒數、組數紀錄與 session）、CalorieEstimator/
               ExerciseRepository/（地點範本、GymStore、備用動作與替換）
  Resources/   Assets.xcassets（AppIcon、淺深色語意色）
               Seed/（equipment.json、exercises.json、TrainingPolicy.json、mock_plan.json）
KitaekaTests/  Swift Testing 單元測試
docs/          UI 畫面稿與圖示原稿
```

## 內建資料（seed）

- `Resources/Seed/` 的 JSON 帶 `seedVersion`。App 每次啟動檢查：版本比已匯入的新才寫入，依 ID 更新，不會重複。
- 升版時更新內建內容，但保留使用者設定：檢核狀態、已檢核的限制標籤、已確認的影片連結。
- 目前 60 筆（重訓 46、有氧 6、伸展 8），內容是 Claude 撰寫的草稿；依 Alvin 決定（SPEC §7）預設為已檢核，有疑慮的動作在 App 內修改或標「不採用」。
- 有氧 MET 照 SPEC §7.1 表格；重訓只用 §10 的整場 MET（02054＝3.5、徒手 02056＝3.0）；伸展用 2024 Compendium 02101（Stretching, mild）＝2.3。影片一律留空，不捏造連結。
- 動作圖片來自 Wikimedia Commons（SPEC §7），放在 `Resources/ExerciseImages/`，出處記在 `exercises.json` 的 `images`，畫面上顯示作者、授權與來源連結。手動下載的原檔放 `docs/images-inbox/`（不進 Git）。
- `TrainingPolicy.json` 是 SPEC §8.7 的暫定防呆上限，未經專業確認。
- `mock_plan.json` 是示範週課表（通過本機驗證）。用它啟用的計畫標記 `isDemo`，畫面上顯示「示範資料」。

## 開發注意

- SwiftData 解碼含 optional 的巢狀 Codable 結構會直接中止（例如 `METByIntensity`）。這類欄位一律以 JSON `Data` 儲存、用計算屬性存取（`StoredJSON`）。
- `#Predicate` 不要比較 Codable enum 欄位，改在 Swift 端過濾。
- 改了 seed 內容或欄位存法時，`seedVersion` 要加一，已安裝的 App 才會重新匯入。
- 以 JSON 存的結構（例如 `SessionItemSnapshot`）新增欄位時要用 optional，舊資料才解得開；解不開會變成空陣列。

## 備份（SPEC §9.1）

- 設定 → 匯出資料：單一 JSON（`Kitaeka-backup-YYYYMMDD-HHmm.json`），用「檔案」存放。內含個人資料、地點、計畫所有版本、課表、訓練與每組紀錄、動作資料（含檢核狀態）、外觀設定。不含 API key。
- 匯入只做整份取代：先驗證格式版本、欄位、ID 唯一與關聯；確認摘要後，先把目前資料存成 App 內 `Documents/匯入前的自動備份.json`，再一次寫入，失敗則完全不變。比 App 新的格式版本會被拒絕。
- 清除本機資料需要確認兩次；清除後重新載入內建動作資料。

## 動作檢核（SPEC §7 檢核門檻）

- 動作 Tab：搜尋（中英）、依類別、檢核狀態、器材、肌群篩選；點進詳情可檢核。
- 五項全部通過才能標「已檢核」：基本資料正確、步驟與注意事項完整、限制標籤逐一判斷、來源與授權已記錄、影片（若有）看過且為 https。
- 已檢核的動作被修改任何內容，會自動回到「未檢核」。改過的步驟、注意事項、來源、授權標記為使用者內容，內建資料升版時不覆蓋，並納入匯出。

## OpenAI（SPEC §8.2）

- 設定 → OpenAI：貼上 API key（存 Keychain、僅本機、遮蔽顯示）、model（預設 `gpt-5.6-luna`，可改）、測試連線、刪除金鑰、累計用量（金額為估算，以 OpenAI 帳單為準）。
- App 直接呼叫 `POST https://api.openai.com/v1/responses`，不串流、`store: false`，逾時 60 秒；結構化輸出用 `text.format` JSON Schema（strict）。
- `incomplete`、拒絕回應、`failed` 一律不當成結果。錯誤訊息裡 OpenAI 引用的部分金鑰會被遮蔽；程式不 log 金鑰或 prompt。
- 用量只記 token 數，納入匯出；金鑰不納入。清除本機資料會一併刪除金鑰。

## AI 生成課表（SPEC §8）

- 計畫頁「生成／調整計畫」或今日「生成課表」：寫本月限制 → AI 解析 → 有歧義就問（回答後重新解析）→ 確認條件（有氧要不要排、多常）→ 生成週課表 → 本機驗證，不過就把錯誤交回修正一次 → 預覽（附備用動作）→ 確認啟用。
- AI 只能從「可用動作清單」挑（已檢核、常用地點有器材、不違反本月排除），由 JSON Schema 的 enum 限制。
- 傳給 OpenAI 的只有：限制文字、經驗、目標、可用動作清單。不傳體重、姓名、聯絡方式。
- 有健康疑慮時，必須填專業人員給的限制才會生成（SPEC §8.7）。任何失敗都保留原本的課表。
- reasoning effort：解析 `low`、生成 `medium`（`OpenAIPlannerClient`），實測後再調。

## 今日縮短與回饋（SPEC §8.8、§8.11）

- 今日「今天時間不足」：輸入從現在起的分鐘數，本機依序縮短（optional 有氧先移除 → 收操到下限 → 主項有氧到下限 → 重訓從最後一個減到 1 組 → 從最後一個移除，至少留一個主項），已完成的組數保留；連暖身＋一個主項＋收操都放不下就建議休息。預覽後只改今天。一定要排的有氧只有勾「這次可以略過有氧」才會移除。
- 結束訓練時可選太輕鬆／剛剛好／太吃力；生成課表時把最近 8 次的統計交給 AI，單次回饋不會自動改課表。

## 下一階段


## 資料與隱私

- OpenAI API key（Phase 3 才接）只存 Keychain，不寫入原始碼、Git、log 或匯出檔。
- 規格原始壓縮檔 `Kitaeka_spec_v0.13.zip` 不進 Git。
