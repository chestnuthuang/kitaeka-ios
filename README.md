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
| 6 | 紀錄、月曆、匯出匯入 | 測試通過，待實機試匯出匯入 |

## 環境

- Xcode 27.2，iOS 26.0 以上，Swift 6，僅 iPhone、僅直向。
- 無第三方套件。
- 測試機：iPhone 13（iOS 26.5）、iPhone 17（iOS 27.2.1）。不使用模擬器。
- 簽章：免費 Personal Team `YOUR_TEAM_ID`，bundle id `com.alvin.kitaeka`。免費簽章 7 天到期，到期重新安裝即可，覆蓋安裝不會清掉資料。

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
  Core/        Models/（SwiftData 模型與固定詞彙）、Persistence/（ModelContainer、seed 匯入、備份匯出匯入）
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
- 目前是 15 筆**示範資料**，全部 `unverified`、`tagsReviewed: false`，不會進入正式 AI 課表。
- 有氧 MET 照 SPEC §7.1 表格；重訓只用 §10 的整場 MET（02054＝3.5、徒手 02056＝3.0）。影片、圖片、來源、授權一律留空。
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

## 下一階段（Phase 3，等確認後再接）

- 步驟 7：OpenAI API key 輸入、遮蔽、刪除、連線測試、Keychain、model 設定（預設 `gpt-5.6-luna`）、token 用量；清除本機資料時一併刪 key。
- 步驟 8：解析本月限制 → 確認條件（含有氧）→ 生成週模板 → 本機驗證（修正一次）→ 預覽 → 啟用。需要先有一批已檢核的動作（暖身、收操、推、拉、下肢、核心、有氧）。
- 尚未做、需要時再排：首次設定（Onboarding）與個人資料頁（填體重後才會有熱量估算）、動作庫搜尋與篩選、動作詳情頁。

## 資料與隱私

- OpenAI API key（Phase 3 才接）只存 Keychain，不寫入原始碼、Git、log 或匯出檔。
- 規格原始壓縮檔 `Kitaeka_spec_v0.13.zip` 不進 Git。
