# Kitaeka：iOS MVP 完整開發規格書

版本：v0.13（2026-11-28）｜平台：iPhone｜狀態：可開始 Phase 1–2；Phase 3、5 有待決事項（見 §16）

本文件合併原 MVP 規格與 UI 規格，衝突時以本文件為準。版面參考 `docs/ui/`（13 張畫面，深色版在 `docs/ui/dark/`；PNG 看版面、HTML 查尺寸與色碼）；`docs/Fitness_App_UI_Reference.svg` 是原始風格稿，與 `docs/ui/` 不同時以 `docs/ui/` 為準。畫面內容全為示意資料。

標記說明：**【暫定】** = v0.3 新增的預設決定，產品擁有者可推翻。

---

## 1. 目的與範圍

使用者每月設定一次訓練目標與限制，AI 產生以一週為循環的月課表。到健身房打開 App 就能依序完成訓練，不必自己查器材、排組數或算時間。

第一版是單一使用者自用。**成功標準：能完整使用一個月**，不是功能數量。

**做**
- 個人資料、多個訓練地點與器材、本月自然語言限制。
- 每個主項附備用動作，器材沒有或被占用時一鍵替換。
- AI 生成月課表、每日清單、器材教學、組數紀錄、休息計時。
- 今日縮短或替換動作、訓練回饋、歷史與統計。
- 本機熱量估算，明確標示為估算。
- 訓練菜單與紀錄可完整匯出、匯入（換手機、重裝）。

**不做**
Apple Watch、HealthKit、登入、雲端同步、社群、飲食紀錄、訂閱、姿勢辨識、GPS、推播、常駐 AI 聊天、後端服務、成就徽章、廣告。

## 2. 技術選型

| 項目 | 選擇 |
|---|---|
| UI | SwiftUI 原生元件 |
| 最低版本 | iOS 26.0（需相容 iPhone 13／iOS 26.5 與 iPhone 17／iOS 27）|
| 開發工具 | Xcode（2026-11 正式版為 27.2，需 macOS 26.6 以上）；以實機與現有環境為準 |
| 資料 | SwiftData；內建 JSON seed |
| 架構 | Feature-based MVVM，Service/Repository 分離 |
| 並行 | async/await、可取消的 Task |
| AI | App 直接呼叫 OpenAI Responses API（使用者自帶金鑰），JSON Schema 結構化輸出；保留 provider protocol |
| 金鑰 | 使用者自行輸入，存 Keychain；不得硬編碼、寫入 Git 或 log |
| 圖表 | Swift Charts |
| 第三方套件 | 無【暫定】 |
| 語言 | 繁中 UI；動作名稱中英並列；程式碼與識別碼用英文 |
| 單位 | kg、cm、kcal、秒 |
| 裝置方向 | 僅直向【暫定】 |
| 測試 | Swift Testing 或 XCTest；Mock AI client |

不架後端。只有「生成／調整月計畫」需要連線；訓練、縮短、替換、紀錄、統計都能離線（外部影片除外）。若未來公開發行，須重新設計憑證與隱私架構。

**簽章**：免費 Apple 帳號（Personal Team）安裝的 App 7 天到期，需重新建置安裝；付費 Developer Program（US$99／年）的開發版可用約一年。覆蓋安裝（相同 Bundle ID）保留資料，刪除 App 則資料消失。

## 3. 使用流程

1. **首次啟動**：安全告知 → 個人資料、目標、經驗、可訓練日與時間 → 建立常用地點（從範本開始勾選器材）。API 設定可略過。沒有個人資料且未完成過才自動出現；設定頁可「重新進行首次設定」與查看「安全須知」；清除本機資料後會再出現（v0.14）。
2. **本月限制**：例如「平日只有 30 分鐘，週末 60 分鐘，週三休息，不做跑步」。
3. **解析確認**：AI 轉成結構化摘要；有歧義就要求補充，不猜測傷勢可承受的負荷。
4. **生成預覽**：七日模板 → 本機驗證 → 展開到月底 → 預覽 → 使用者確認才啟用。
5. **每日訓練**：Today → 確認今天地點 → 開始 → 依序完成組數與休息；缺器材的動作換成備用，時間不足可縮短。
6. **結束**：記錄時間、組數、重量（選填）、回饋（太輕鬆／剛剛好／太吃力）。
7. **下個月**：沿用設定、修改限制後重新生成；歷史永遠保留。

## 4. 視覺設計

- 簡潔、安靜、低資訊負擔，以今日訓練為核心。
- App 名稱：**Kitaeka**（日文「鍛え」＋ka，與 Yomika 同系列）；專案、target、主畫面顯示名稱都用它。
- App 圖示：`docs/icon/AppIcon-1024.png`（1024×1024、無透明、直角，圓角由 iOS 裁切），向量原稿 `docs/icon/AppIcon.svg`。綠色漸層 `#2F9068`→`#0F3A28`、白色與淡綠 `#9CC5B1` 的圓角筆畫字母 K。步驟 0 建專案時放進 Asset Catalog 的 AppIcon。圖示漸層只用於圖示，介面仍不用漸層。
- 顏色（淺色）：背景 `#F7F8F7`、卡片 `#FFFFFF`、主色 `#247451`、次色 `#39956C`、正文 `#18231E`、次要文字 `#66736C`、分隔線 `#E4E9E5`。
- 深色模式【暫定】：背景 `#101412`、卡片 `#1A201D`、主色 `#4DB386`、正文 `#ECF2EE`、次要文字 `#9BA8A1`、分隔線 `#2A322E`。淡綠底 `#1F3A2E`、輸入框邊線 `#3A463F`、危險操作 `#FF8A80`、主色按鈕上的文字 `#08150F`（淺色版為白字）。一律定義為 Asset Catalog 語意色。
- 外觀切換：設定頁提供「跟隨系統（預設）／淺色／深色」，用 `@AppStorage` 保存、`preferredColorScheme` 套用到整個 App（含 sheet 與 full-screen cover），立即生效，納入匯出資料。
- 字體 SF：標題 32pt bold、區塊 18pt semibold、正文 16pt、次要 13–14pt；用可隨 Dynamic Type 縮放的樣式。
- 外距 20、卡片內距 16、區塊間距 16–24、圓角 16。
- 主按鈕綠色實心、高 ≥50；次要用文字或描邊；點擊區 ≥44pt。不用漸層與重陰影。
- VoiceOver 標籤完整；狀態不可只靠顏色。

### 畫面對照（`docs/ui/`）

| 檔名 | 畫面 | 規格 |
|---|---|---|
| 01-today | 今日（含今天地點） | §5.1 |
| 02-missing-equipment | 開始前缺器材確認 | §8.9 |
| 03-workout-swap | 訓練中替換 | §5.2、§8.9 |
| 04-library | 動作庫 | §5.4 |
| 05-gym | 地點與器材 | §5.4、§8.10 |
| 06-onboarding | 首次設定第 2 步 | §3、§5.6 |
| 07-plan-constraints | 本月限制 | §5.3 |
| 08-plan-confirm | 確認條件與歧義 | §5.3、§8.4 |
| 09-plan-preview | 課表預覽 | §5.3、§8.3 |
| 10-settings | 金鑰與匯出匯入 | §5.6、§9.1 |
| 11-plan | 月曆（12/7 檢視） | §5.3 |
| 12-progress | 紀錄（假設 12/31 檢視） | §5.5 |
| 13-cardio | 有氧訓練（計時、強度、備用） | §7.1 |

- 畫面是靜態稿，非像素規格；依原生安全區、Dynamic Type 調整，長內容可捲動。
- 缺器材採「開始前一次列出、一鍵套用」【暫定】。
- 首次設定第 1 步（安全告知）依 §11；第 3 步沿用 05-gym 樣式。
- 06 的星期選擇應盡量排成一列。
- Tab 列使用 iOS 原生樣式（iOS 26 為浮動 Liquid Glass），不照畫面稿的貼底平條；未選取項目顏色依系統。
- 未畫出的狀態（空白、休息日、完成、錯誤）依文字規格。
- HTML 僅供查閱版面，App 以 SwiftUI 實作，不使用 WebView。

**共用元件**：MetricCard、WorkoutSummaryCard、ExerciseRow、PrimaryButton、MonthlyCalendar、SetRow、RestTimerView、EmptyStateView。

## 5. 畫面規格

TabView 四頁：今日（`house`）、計畫（`calendar`）、動作（`dumbbell`）、紀錄（`chart.bar`）。設定由 Today／Plan 右上角齒輪進入。訓練畫面從 Today full-screen cover【暫定】，不是第五個 Tab。

### 5.1 Today
由上到下：標題列（「今日」大標，右側同一行小字日期如「11/28 星期六」，最右齒輪；各 Tab 標題高度一致，切換不跳動）、今天地點（可切換）、課表卡片（名稱、預計分鐘、動作數、估算熱量若可得、進度條、完成數）、動作列表（完成圖示、名稱、組數×次數或秒數）、「今天時間不足」、底部主按鈕。列表可捲動，主按鈕固定在安全區上方。

| 狀態 | 顯示 |
|---|---|
| 無有效計畫 | 空狀態＋「生成課表」 |
| 休息日 | 「今日休息」，無開始按鈕，不催補課 |
| 未開始 | 「開始訓練」 |
| 進行中 | 「繼續訓練」 |
| 部分完成 | 「繼續訓練」（限當日）＋「查看紀錄」 |
| 完成 | 「查看紀錄」 |

### 5.2 訓練畫面
- 「沒有這台器材／被占用」按鈕，列出備用動作（§8.9）。
- 返回、目前序號（例 2／5）、中英名稱、器材、示範圖區（無授權圖片時用中性 placeholder）。
- 指標卡：組數、次數或秒數、休息秒數；建議重量可為空。
- 教學影片按鈕只在有已驗證連結時出現；一律提供文字步驟與注意事項。
- 每組可填實際次數與重量（kg）或秒數；勾選完成後進入休息倒數，可暫停、跳過、延長（+15 秒【暫定】）；完成可撤銷。
- 重量預填：本次上一組 → 否則空白；換動作或換器材即清空。
- 計時型動作用計時器，不要求重量。
- 上一個、下一個、替換、結束訓練。未全部完成就結束時顯示部分完成確認。
- 訓練畫面開啟時停用自動鎖定【暫定】；離開時恢復。
- 休息結束：前景時震動＋提示音【暫定】。背景提醒見 §16。
- 倒數以「目標結束時間」與「暫停剩餘秒數」持久化，進背景或重啟後可恢復，不依賴背景執行。

### 5.3 Plan
- 月曆（週一起始）、月份切換；選取日綠底白字；訓練日淡綠底＋圖示。
- 訓練、休息、完成、部分完成、未完成皆可辨識。
- 下方：本月目標、有效限制、每週循環、選取日摘要、「生成／調整計畫」。
- 點日期只顯示內容，不自動開始。

**生成流程**：TextEditor（預填上月限制；月底最後 7 天可選「本月」或「下個月」，下個月從 1 日開始）→ 條件確認（目標、時間、休息日、器材、排除項目）→ 傳送內容告知 → 生成中（可取消）→ 預覽 → 確認啟用。失敗顯示原因與重試，保留舊計畫。

### 5.4 Library
- 名稱搜尋（中英）、器材／肌群／類別篩選。
- 詳情：器材、名稱、肌群、步驟、注意事項、影片、資料來源與授權。
- 地點管理：新增、改名、刪除、設預設，各自勾選器材。常用地點器材變更後，標記受影響的未來課表，由使用者確認重新規劃。
- 影片缺漏或失效：顯示文字步驟，可提供標示「未經驗證」的 YouTube 搜尋連結。

### 5.5 Progress
- 月份選擇；2×2 指標：完整完成次數、實際訓練分鐘、估算熱量、完成率。
- 每週分鐘柱狀圖（週一起算、依月份邊界裁切，可能 4–6 根）。
- 歷史清單，點擊看實際紀錄。
- 無資料顯示「—」或 0 並說明；不得用示意數字。

### 5.6 設定／Onboarding
- 外觀：跟隨系統／淺色／深色（§4）。
- 個人資料（v0.14 先做最簡版，在設定頁）：經驗、體重、身高、健康疑慮與專業人員給的限制。體重只用於本機熱量估算，不傳給 AI。
- 體重、身高（選填）、目標（減脂、體能、肌力、維持習慣，可複選）、經驗（新手／中階／進階）、可訓練日、每日時間。
- 硬性限制：禁止動作、器材、肌群負荷、動作模式、醫療專業人員給的限制；可附文字。
- OpenAI API key（遮蔽顯示）、model、連線測試、刪除 key。
- 資料匯出、匯入（§9.1），顯示上次匯出時間。
- 清除本機資料（二次確認，含 Keychain 金鑰）。

## 6. 資料模型

識別碼穩定；刪除關聯不得影響歷史 snapshot。日期一律存本地 `YYYY-MM-DD` 加時區 ID。

| Entity | 欄位 |
|---|---|
| UserProfile | id, heightCm?, weightKg?, goals[], experience, preferredWeekdays[], defaultMinutes, hasHealthConcern, professionalClearanceNote?, updatedAt |
| Equipment | id, nameZh, nameEn, category |
| GymProfile | id, name, availableEquipmentIDs[], isDefault, createdAt |
| Exercise | id, nameZh, nameEn, category, equipmentIDs[], primaryMuscles[], secondaryMuscles[], movementPattern, difficulty, trackingMode, isPerSide, allowedRoles[], restrictionTags[], tagsReviewed, instructions[], cautions[], images[]{file, author, license, licenseURL, sourceURL, modified}, videoURL?, videoCheckedAt?, sourceURL?, license?, metValue?, metSourceCode?, metByIntensity?{light,moderate,vigorous: {value, sourceCode}}, reviewStatus, reviewedAt? |
| MonthlyConstraints | id, monthKey, rawText, goals[], weekdayTimeLimits{1…7}, excludedExerciseIDs[], excludedEquipmentIDs[], excludedTags[], requiredRestDays[], cardioMode, cardioFrequency?, professionalRestrictions, confirmedAt |
| WorkoutPlan | id, monthKey, version, constraintsSnapshot, policyVersion, createdAt, effectiveFrom, status(draft/active/archived) |
| WorkoutDay | id, planID, localDate, timeZoneID, dayType(training/rest), title, timeBudgetSeconds, items[] |
| PlannedExercise | id, exerciseID, order, role(warmup/main/cooldown), trackingMode, sets, reps?, durationSeconds?, restSeconds, estimatedRepSeconds?, suggestedWeightKg?, intensity?, transitionSeconds, alternativeExerciseIDs[] |
| WorkoutSession | id, workoutDayID?, localDate, planVersion, startedAt, endedAt?, status(inProgress/completed/partial/abandoned), gymID, gymNameSnapshot, activeSeconds, elapsedSeconds, estimatedKcal?, weightKgSnapshot?, feedback?, itemsSnapshot[], timerState? |
| SetLog | id, sessionID, plannedItemID, index, actualReps?, actualWeightKg?, actualDurationSeconds?, status(done/skipped), completedAt? |

`(sessionID, plannedItemID, index)` 唯一，重複點擊不得產生第二筆。每組狀態即時儲存。

### 固定詞彙【暫定】
- category：`strength`, `cardio`, `mobility`
- trackingMode：`reps`, `time`
- difficulty：`beginner`, `intermediate`, `advanced`
- movementPattern：`squat`, `hinge`, `lunge`, `horizontal_push`, `vertical_push`, `horizontal_pull`, `vertical_pull`, `core`, `isolation`, `locomotion`, `mobility`
- muscles：`chest`, `lats`, `upper_back`, `lower_back`, `shoulders`, `biceps`, `triceps`, `forearms`, `abs`, `obliques`, `glutes`, `quadriceps`, `hamstrings`, `adductors`, `calves`
- restrictionTags：`overhead`, `grip_required`, `spinal_loading`, `spinal_flexion`, `deep_knee_flexion`, `knee_load`, `wrist_load`, `shoulder_load`, `impact`, `balance_required`, `floor_required`, `prone_or_supine`
- intensity（僅有氧）：`light`, `moderate`, `vigorous`
- reviewStatus：`unverified`, `reviewed`, `rejected`

未知詞彙在匯入時視為錯誤。

### 日狀態（由 session 推導，不另存）

| 狀態 | 條件 |
|---|---|
| rest | dayType = rest |
| scheduled | 訓練日、日期 ≥ 今天、無 session |
| inProgress | 當日 session 進行中 |
| completed | 所有計畫組數皆 done |
| partial | 至少一組 done，但未全部完成 |
| missed | 訓練日、日期 < 今天、沒有任何完成組 |

### Session 規則【暫定】
- 每個訓練日最多一筆 session；當日的 partial 可接續。
- 跨午夜的訓練歸屬開始日期。
- 隔日開啟時，未結束的舊 session 依完成組數結為 partial 或 abandoned。
- 替換或略過的動作記在 itemsSnapshot。skipped 不算完成。
- 用備用動作完成視同完成原計畫項目；itemsSnapshot 同時記原動作與實際動作。

## 7. 器材與動作資料庫

**地點範本**【暫定】：完整健身房（預設全勾）、只有啞鈴與訓練椅、彈力帶、純徒手。範本只是起點，使用者可增刪。App 不依賴任何外部 API 取得器材清單；徒手永遠視為可用。

**器材初始清單**：跑步機、飛輪／健身車、橢圓機、划船機、腿推機、腿伸展機、腿彎舉機、胸推機、肩推機、滑輪下拉、坐姿划船機、滑輪機、啞鈴、訓練椅、彈力帶、徒手。實際以各地點勾選為準。

**數量**：Phase 1 用 15 筆示範 seed；正式版 50–100 筆。必須涵蓋暖身、收操與各主要動作模式。

**來源**
| 來源 | 授權注意事項 | 用法 |
|---|---|---|
| OpenExerciseDB（主要基底） | 資料 CC BY-SA 4.0，需標示出處，散布改作須同授權；沿用上游逐筆授權 | 開發時篩選匯入；繁中步驟自行補寫 |
| Free Exercise DB | repo 標示 Unlicense；圖片權利範圍未確認清楚 | 交叉比對文字；**圖片先不匯入** |
| wger | 程式為 AGPL；內容採 CC 授權，需逐筆確認 | 交叉比對；使用內容須標示出處與授權 |
| 2024 Adult Compendium | 引用並記錄代碼 | MET 值 |
| Wikimedia Commons | 逐檔授權（CC0、公有領域、CC BY、CC BY-SA）；需標示作者與授權 | 動作圖片（v0.14 起，wger API 受 robots.txt 限制無法取用） |
| YouTube | 只放連結，不下載不轉載 | 教學影片 |

### 動作圖片
- **圖片來源限 wger 與 Wikimedia Commons**（逐張授權）。wger 的 robots.txt 禁止抓取 `/api/v2`，實際以 Wikimedia Commons 為主（2026-11-28 Alvin 決定）。只收 CC0、公有領域、CC BY、CC BY-SA；NC、ND 或作者不明不收。Free Exercise DB 維護者表示不清楚圖片來源與權利，不匯入；OpenExerciseDB 只用文字資料。
- 開發時下載並打包進 App，執行時不連網抓圖。
- 每張記錄：作者、授權名稱、授權網址、來源網址、是否修改過。授權不明或欄位缺漏就不收。動作詳情頁顯示出處。
- 建資料時由本機 Claude Code 對選定的動作清單做比對，產出 `docs/missing-images.md`：動作 ID、名稱、缺圖原因（找不到／授權不符／待確認）。比對不確定的列為待確認，不自動配對。
- **缺圖清單交給 Alvin 逐項決定：自己拍，或使用 placeholder。** 決定前一律 placeholder，不另找網路圖片。
- 自己拍的照片在開發時加入 App 資源，記為自有素材；MVP 不做 App 內拍照上傳。
- 尊重資料網站的使用條款與爬取限制。

不得捏造影片 ID、MET 或安全標籤；缺漏填 `null`。資料在開發時一次匯入並打包進 App，執行時不呼叫健身資料 API。網路爬取不是 App 執行依賴。

**檢核門檻**：正式模式只有 `reviewStatus = reviewed` 且 `tagsReviewed = true` 的動作可進入 AI 課表。檢核項目：
1. 名稱、器材、肌群、動作模式正確。
2. 繁中步驟與注意事項完整。
3. restrictionTags 已逐一判斷（空陣列代表「確認沒有」）。
4. 來源與授權已記錄。
5. 影片（若有）實際看過且連結有效。

自用版由產品擁有者檢核，不等同專業安全認證。

**2026-11-28 Alvin 決定**：不逐筆檢核。內建動作（Claude 撰寫的草稿）預設為已檢核，來源記為「自行撰寫（Claude 草稿）」、授權「自有」；有疑慮的動作在 App 內修改或標「不採用」。使用者改過的檢核狀態與內容，內建資料升版時不覆蓋。

```json
{
  "id": "lat_pulldown",
  "nameZh": "滑輪下拉",
  "nameEn": "Lat Pulldown",
  "category": "strength",
  "equipmentIDs": ["lat_pulldown_machine"],
  "primaryMuscles": ["lats"],
  "secondaryMuscles": ["biceps"],
  "movementPattern": "vertical_pull",
  "difficulty": "beginner",
  "trackingMode": "reps",
  "isPerSide": false,
  "allowedRoles": ["main"],
  "restrictionTags": ["grip_required", "overhead"],
  "tagsReviewed": false,
  "instructions": [],
  "cautions": [],
  "images": [],
  "videoURL": null,
  "sourceURL": null,
  "license": null,
  "metValue": null,
  "metSourceCode": null,
  "reviewStatus": "unverified"
}
```
此為格式範例，不是已驗證的動作資料。

### 7.1 有氧
**初始動作**（Phase 1 seed 就要包含）

| 動作 | 器材 | light | moderate | vigorous |
|---|---|---|---|---|
| 跑步機快走 | 跑步機 | 3.0（17349） | 3.8（17355） | 4.8（17358） |
| 跑步機跑步 | 跑步機 | null | null | null |
| 固定式腳踏車 | 飛輪／健身車 | 4.0（01214） | 5.0（01216） | 6.8（01224） |
| 橢圓機 | 橢圓機 | null | 5.0（02048） | 9.0（02049） |
| 划船機 | 划船機 | null | 5.0（02071） | 7.3（02070） |
| 原地慢跑 | 徒手 | null | 4.8（12025） | null |

數字為 MET（2024 Adult Compendium 代碼）。原代碼多以速度或瓦數分級，**對應到三個強度是本專案的近似【暫定】**；跑步機快走約採 3.2–3.9／4.8–5.5／5.6–6.3 km/h。null 表示尚未找到合適值，熱量顯示「無法估算」。

- `category = cardio`、`trackingMode = time`、`movementPattern = locomotion`、`sets = 1`、不記重量。距離與心率不記錄（MVP）。
- 可作暖身、主項或收操（依 allowedRoles）。
- 強度用說話測試呈現：輕鬆＝可正常聊天；中等＝能說話但沒辦法唱歌；激烈＝只能說幾個字。
- 政策【暫定，未經專業確認】：新手主項有氧每次 10–30 分鐘、light／moderate；中階 10–45 分鐘，可用 vigorous。不套用次數與肌群組數規則。
- **備用規則（取代 §8.9 的肌群條件）**：同為 cardio、role 允許、通過器材與限制；保留時間，強度不得高於原動作。跑步類標 `impact`，被排除時不得出現。
- 「不做跑步」：排除跑步機跑步與原地慢跑；跑步機快走是否可用須向使用者確認。
- 縮短時間：有氧主項先減時間（最低到政策下限），再考慮移除。
- 畫面：大字倒數、目標時間、強度說明、暫停、提早完成、換器材。提早完成記實際秒數；未達目標時間算部分完成。

### 7.2 有氧排入每日菜單
**每次規劃都在「確認條件」畫面詢問**，不在首次設定決定：

| 問題 | 選項 | 欄位 |
|---|---|---|
| 這個月要排有氧嗎？ | 一定要排 | `cardioMode = required` |
| | 有時間再排 | `cardioMode = optional` |
| | 不排主項有氧 | `cardioMode = none` |
| 多常？（`none` 時不問） | 每個訓練日／每週 2 天 | `cardioFrequency = every / twice` |

- 第一次沒有預選，必須回答才能生成；之後預填上次答案，仍可修改。
- 限制文字已寫明（例如「每天都要有氧」）就預先帶入，讓使用者確認。
- **required（硬性）**：依頻率排入，本機驗證不符就拒絕。時間不夠先減重訓組數（最低 1 組）；仍放不下就列出衝突讓使用者選（加時間、降頻率或改為 optional），不默默省略。
- **optional**：重訓優先，時間有剩才依頻率排；沒排到不算驗證失敗，預覽標示哪幾天沒有有氧。
- **none**：不排主項有氧；暖身、收操仍可用低強度有氧。完全不要某種器材請寫在限制裡。
- 今日縮短時：required 的有氧減到政策下限仍保留，放不下依 §8.8 第 5 點處理（或由使用者明確同意略過）；optional 的有氧最先移除。
- `twice` 遇到訓練日少於 2 天，則每個訓練日都排。
- 暖身或收操的有氧**不計**為主項有氧。
- 順序【暫定】：暖身 → 重訓 → 有氧 → 收操。
- 30 分鐘參考配置：暖身 5 分＋重訓 3 個動作各 2×12（約 9.3 分）＋有氧 10 分（另加轉場 30 秒）＋收操 4 分 ≈ 28.8 分。
- 整天只做有氧也允許（使用者在限制中指定時）。
- 有氧器材不可用時依 §7.1 備用規則。
- 本機驗證必須檢查頻率是否符合。

## 8. AI Planner

### 8.1 分工
- **LLM**：解析自然語言、安排每週動作與建議量、給簡短理由。
- **Swift**：篩選動作、驗證、算時間與熱量、展開日期、版本、session、timer。
- **使用者**：確認限制與課表、決定重量。

### 8.2 介面

```swift
protocol AIPlannerClient {
    func parseConstraints(_ rawText: String,
                          profile: ProfileSummary) async throws -> ParsedConstraints
    func generateWeeklyTemplate(_ request: TemplateRequest) async throws -> WeeklyTemplate
}
```
實作：`MockAIPlannerClient`、`OpenAIPlannerClient`。

#### OpenAI 串接
- App 以 `URLSession` 直接呼叫 `POST https://api.openai.com/v1/responses`，不經自有伺服器，不加第三方 SDK。
- 金鑰由使用者在設定頁輸入，存 Keychain（僅本機、不隨 iCloud 同步【暫定】）。不寫入 SwiftData、UserDefaults、匯出檔或 log。
- model 預設 `gpt-5.6-luna`【暫定，沿用 Yomika Chrome 版，以 yomika-ios 實際設定為準】，設定頁可改，不寫死在多處。排課品質不足時再換模型。
- 請求帶 `store: false`。結構化輸出用 `text.format`（`type: json_schema`、`strict: true`）；schema 依 §8.4、§8.5。
- `strict` 模式下所有欄位列為 required、`additionalProperties: false`，可空欄位用含 null 的型別。
- reasoning effort 做成 adapter 內的設定值，Phase 3 實測後決定。
- 處理拒絕回應、輸出不完整（`status: incomplete`）與 §11 的 HTTP 錯誤。
- 每次呼叫記錄 token 用量，設定頁顯示累計【暫定】；金額只是估算，以 OpenAI 帳單為準。

### 8.3 流程
1. `parseConstraints` → 顯示結構化結果與歧義。
2. 本機依**預設地點**器材、硬性限制、檢核狀態算出 `allowedExercises`。
3. `generateWeeklyTemplate`（輸入：個人摘要、確認後限制、allowlist metadata、訓練量政策、近期回饋摘要）。
4. 本機驗證（§8.6）。
5. 失敗帶錯誤清單要求修正**一次**；仍失敗就顯示原因，不啟用。無可行動作時直接回報。
6. 本機為每個 main 動作產生備用清單（§8.9），預覽時可查看。
7. 從 effectiveFrom 展開到月底。每週沿用模板，不自動加重。
8. 使用者確認後以單一 transaction 啟用。

### 8.4 解析輸出

```json
{
  "schemaVersion": 1,
  "weekdayTimeLimitMinutes": {"1": 30, "2": 30, "3": 0, "4": 30, "5": 30, "6": 60, "7": 60},
  "requiredRestDays": [3],
  "cardioMode": "required",
  "cardioFrequency": "every",
  "excludedExerciseIDs": [],
  "excludedEquipmentIDs": ["treadmill"],
  "excludedTags": [],
  "goals": ["habit"],
  "ambiguities": [],
  "healthConcernDetected": false,
  "unsupportedRequests": []
}
```
文字沒提到的日子：在個人資料「可訓練日」裡的用每日時間，不在的視為休息（清單為空則都用每日時間）（v0.14）。
`ambiguities` 每項為 `{question, options[]}`，使用者選一個選項或自己寫，答案附回原文後重新解析（v0.14）。
`cardioMode`、`cardioFrequency` 在文字未提及時為 null，由使用者在確認畫面回答（§7.2）。
`ambiguities` 非空或 `healthConcernDetected` 為 true 時，不得直接生成。「不做跑步」是否等於排除跑步機（仍可快走）屬歧義，應詢問。上例假設使用者已回答「排除整台跑步機」。

### 8.5 模板輸出

純 JSON，不加 Markdown fence。必須含 weekday 1–7（ISO，1＝週一）各一次。以下為局部示意：

```json
{
  "schemaVersion": 1,
  "summary": "每週循環訓練計畫",
  "days": [
    {
      "weekday": 1,
      "dayType": "training",
      "title": "示例訓練",
      "items": [
        {
          "exerciseID": "lat_pulldown",
          "role": "main",
          "trackingMode": "reps",
          "sets": 2,
          "reps": 10,
          "durationSeconds": null,
          "restSeconds": 60,
          "estimatedRepSeconds": 4,
          "suggestedWeightKg": null,
          "intensity": null,
          "transitionSeconds": 30
        }
      ]
    },
    {"weekday": 2, "dayType": "rest", "title": "休息", "items": []}
  ]
}
```
有氧項目 `intensity` 必填，其他項目為 null。`trackingMode = time` 時 `reps`、`estimatedRepSeconds` 為 null。秒數為整數。`suggestedWeightKg` 在沒有使用者歷史重量時必須為 null。LLM 不決定日期、不宣稱安全、不給熱量。API 的結構化輸出只保證格式，不能取代本機驗證。

### 8.6 本機驗證
- 可解碼、版本支援、七天齊全不重複；訓練日有動作、休息日為空。
- exerciseID 在 allowlist；器材可用；不衝突任何禁止項目；未檢核標籤不當作安全。
- role 在該動作的 allowedRoles 內；trackingMode 一致。
- 有氧的強度與時間符合 §7.1 政策，次數符合 §7.2。
- 數值為正且有限；休息、轉場非負。
- 符合可訓練日、休息日、每日時間上限（含暖身、收操、轉場）。
- 符合訓練量政策。
- 不得因失敗放寬硬性限制。
- 驗證前先清掉多填的欄位（非有氧的 intensity、計時項目的 reps、次數項目的 durationSeconds、suggestedWeightKg），只清不補，不算放寬規則；唯一會補的是暖身或收操的有氧漏填強度時補「輕鬆」，主項有氧漏填仍視為錯誤（v0.14）。

### 8.7 訓練量政策【暫定，未經專業確認】

放在 `TrainingPolicy.json`，LLM 不可修改。下列是工程防呆上限，不是醫療或訓練處方：

| 項目 | 新手 | 中階 |
|---|---|---|
| 每週訓練日 | ≤4 | ≤5 |
| 每動作組數 | 1–3 | 1–4 |
| 每組次數 | 8–15 | 6–15 |
| 組間休息（秒） | 30–180 | 30–240 |
| 每日 main 動作數 | ≤6 | ≤8 |
| 每週每肌群直接組數（primary） | ≤10 | ≤16 |
| 同一 primary 肌群 | 不排連續兩天 | 不排連續兩天 |
| 暖身／收操 | ≥5／≥3 分鐘 | ≥5／≥3 分鐘 |

週日與下週一視為連續。進階等級先沿用中階。有氧與伸展不套用次數與肌群組數規則。
背景參考：ACSM 2026 阻力訓練立場聲明強調每週至少兩次訓練主要肌群與持續性；上表數字仍是本專案自訂。

`hasHealthConcern = true` 且沒有專業人員提供的限制內容時，正式模式不生成課表。AI 從文字判斷出健康疑慮但使用者表示只是一般描述時，可把這個說明附回重新解析（v0.14）；個人資料勾選的健康疑慮需到設定關閉。

### 8.8 今日縮短【暫定：本機規則，不呼叫 AI】
輸入可用分鐘數（指「從現在起剩餘」）：
1. 保留已完成組。
2. 保留尚未完成的暖身與收操（收操可降到政策下限）。
3. 從最後一個 main 動作開始，逐一減到 1 組。
4. 仍超時，從最後一個 main 動作開始移除。（有氧依 §7.1 先減時間。）
5. 容不下「暖身＋至少一個 main＋收操」時，建議今天休息。
6. 預覽確認後只改今天。

### 8.9 備用與替換動作
全部由本機從動作資料庫計算，離線可用，不呼叫 AI。

**候選條件**（有氧見 §7.1）：primaryMuscles 有交集、movementPattern 相同、role 允許、通過所有硬性限制與檢核。`isolation` 與 `core` 須主要肌群相符。

**產生備用**【暫定】：每個 main 動作最多存 3 個，盡量依序涵蓋：
1. 同器材類型以外的另一台器械或滑輪。
2. 啞鈴或彈力帶版本。
3. 徒手版本。

同條件下依難度相近、最近做過排序。找不到就留空並在預覽標示「無備用」，不得放寬限制硬湊（例如沒有單槓或彈力帶時，垂直拉可能沒有徒手替代）。

**開始訓練時**：用今天地點檢查每個動作。缺器材者列出「原動作 → 建議備用」，使用者一次確認或逐項更改。備用清單在此地點都不可用時，即時重新搜尋整個資料庫；仍沒有則可略過並記錄。

**訓練中**：器材被占用只替換當次，不改地點設定；選「這裡沒有這台」才從該地點移除器材。

**替換後**：保留組數與休息，次數或秒數依 trackingMode 檢查（不同時使用政策預設值），重量清空（不同器械的重量不能直接換算），重算時間與熱量；超過時間上限時提示縮短。替換只影響當次 session，原計畫不變。

### 8.10 臨時地點
可從範本快速建立，或選「只用一次」（器材存在當次 session，不加入地點清單）。換地點不需重新生成月計畫。已開始的訓練中途換地點，只重新檢查尚未完成的動作。

### 8.11 回饋
儲存 easy／appropriate／hard，下次生成時作為輸入。不因單次回饋自動加重或改整月。

## 9. 計畫版本與日期

- effectiveFrom 預設：今天尚無 session 用今天，否則明天。
- 新版本只取代 effectiveFrom 之後且沒有 session 的日期；歷史不改寫。
- 舊版本設為 archived。
- 首月不足四週不補造過去日期。
- 進入新月份且無計畫：Today 顯示「生成本月課表」，可沿用上月設定。
- 旅行換時區：已排定的本地日期不平移。

### 9.1 資料匯出與匯入
目標：換手機或刪除重裝後，菜單與紀錄完整還原。不做雲端同步。

**匯出**：單一 JSON 檔 `Kitaeka-backup-YYYYMMDD-HHmm.json`，用系統分享／「檔案」App 儲存。

內容：`formatVersion`、`exportedAt`、`appVersion`、`seedVersion`、UserProfile、全部地點與器材勾選、MonthlyConstraints、所有版本的 WorkoutPlan／WorkoutDay／PlannedExercise（含備用清單）、WorkoutSession／SetLog（含 snapshot 與進行中的 session）、使用者對動作資料的修改（檢核狀態、影片、自訂內容）、課表引用到的動作資料、非機密設定與 AI 用量。

**不含**：API key（新裝置重新輸入）。檔案含個人訓練與身體資料，匯出前提示使用者自行保管。

**匯入**【暫定：只做整份取代】
1. 驗證格式版本、必要欄位、ID 唯一與關聯完整。
2. 顯示摘要（日期範圍、計畫數、訓練次數），使用者確認。
3. 取代前自動在本機保存一份目前資料。
4. 單一 transaction 寫入；任一步失敗則完全不變。
5. 不支援比 App 新的 formatVersion；舊版本要能升級讀取。

驗收：匯出 → 清除資料 → 匯入後，課表、歷史、統計與匯出前一致；重複匯入不產生重複紀錄。

## 10. 計算

### 時間
- reps：`sets × reps × estimatedRepSeconds × sideFactor + max(sets−1, 0) × restSeconds + transitionSeconds`
- time：`sets × durationSeconds × sideFactor + max(sets−1, 0) × restSeconds + transitionSeconds`
- `sideFactor`：isPerSide 為 2，否則 1。次數與秒數皆指「單側」。
- 每日時間為所有項目總和。最後一組不啟動組間休息。
- 預估是規劃值；實際超時不代表失敗。

驗算例：3 組 × 12 下 × 4 秒、休 60 秒、轉場 30 秒 = 144 + 120 + 30 = **294 秒**。

- `elapsedSeconds`：開始到結束。
- `activeSeconds`：elapsed 扣除使用者暫停整場訓練的時間【暫定】。連續 15 分鐘無操作時，結束時請使用者確認時長。

### 熱量
`kcal = MET × 3.5 × weightKg / 200 × minutes`
- 重訓用「整場活動」MET，不另外把休息拆開。例：代碼 02054（多動作、8–15 下）為 3.5；徒手一般 02056 為 3.0。
- 有氧依動作與強度各自取值；找不到合適代碼填 null。
- 各動作分鐘數依完成部分分配實際 activeSeconds。
- 缺體重、時間或任一完成動作的 MET → 該場顯示「無法估算」，不以 0 或猜值代替。
- 月合計只加可估算場次，並註明未納入次數。
- 這是含靜息的總消耗估算，不等同手錶量測。Compendium 的成人值以 19–59 歲為對象。

驗算例：3.5 MET、70 kg、30 分鐘 ≈ **129 kcal**。

### 完成率【暫定定義】
`完整完成的訓練日 ÷ 應執行的訓練日`
- 分母：該月日期 < 今天的訓練日；今天若已 completed 則分子分母都計入。
- 休息日排除；partial 不算分子，另外顯示次數。
- 分母 0 顯示「—」。
- 歷史日期以當日生效的計畫版本為準。

## 11. 安全、隱私、錯誤

- 一般健身規劃工具，不診斷、不提供復健或醫療處方。運動中出現胸痛、暈眩、異常呼吸困難等應停止並就醫。
- 初次健身且有健康疑慮者，先確認專業人員允許的活動與強度。不以 BMI 或年齡推導醫療許可。
- AI 請求前告知會傳送目標、限制、訓練摘要給指定 provider，可取消。不傳姓名與聯絡資訊。提醒使用者勿在限制文字中填身分識別資料。
- 不記錄金鑰與 prompt 到 console。
- Mock 模式清楚標示「示範資料」；正式模式不得默默改用 mock。

| 錯誤 | 行為 |
|---|---|
| 無網路／timeout（60 秒【暫定】） | 說明、可重試 |
| 401／403 | 引導檢查金鑰 |
| 429 | 稍後再試，不自動狂重試 |
| 5xx | 可重試 |
| JSON 解碼／驗證失敗 | 修正一次後顯示原因 |
| 使用者取消 | 回上一步 |

任何失敗都保留原計畫與 session。

## 12. 專案結構

```text
Kitaeka/
  App/
  Core/        Models/ Persistence/ Networking/ Security/
  Features/    Onboarding/ Today/ Plan/ Workout/ Library/ Progress/ Settings/
  Services/    AIPlanner/ PlanValidator/ CalendarPlanner/
               ExerciseRepository/ WorkoutSession/ CalorieEstimator/
  Resources/   Seed/ (equipment.json, exercises.json, TrainingPolicy.json, mock_plan.json)
KitaekaTests/
```
`PlanValidator`、`WorkoutTimeEstimator`、`CalorieEstimator`、`PlanShortener` 為純函式。時鐘與時區以參數注入，方便測試。View 不直接呼叫 API 或做複雜計算。

seed 需有版本號；升版時更新內建資料，不覆蓋使用者紀錄與器材勾選。

## 13. 開發階段與驗收

### 13.1 施工順序

一次做一步，每步能 build、通過測試、在實機或模擬器看得到結果，Alvin 確認後再進下一步。

| 步驟 | 階段 | 內容 | 完成標準 | 需要 Alvin |
|---|---|---|---|---|
| 0 | — | 讀 yomika-ios、確認 Xcode／iOS／簽章、列實作計畫 | 回報可沿用項目與衝突 | 確認手機型號與簽章 |
| 1 | 1 | 專案骨架、四個 Tab、語意色、外觀切換 | 深淺色切換生效 | 看外觀 |
| 2 | 1 | Models、SwiftData、示範 seed（含有氧、備用） | 匯入不重複 | — |
| 3 | 1 | 時間／熱量／驗證純函式與測試 | 測試通過 | — |
| 4 | 2 | Today、訓練流程、組數紀錄、休息與有氧計時（mock） | 走完一次訓練、可恢復 | 在模擬器或手機上走一次 |
| 5 | 2 | 多地點、器材、備用替換 | 缺器材能換（用地點範本測） | — |
| 6 | 2 | 紀錄、月曆、匯出匯入 | 往返一致 | 試匯出匯入 |
| 7 | 3 | OpenAI 金鑰、Keychain、連線測試 | 連線成功、log 無金鑰 | 輸入 key |
| 8 | 3 | 解析限制、確認條件（含有氧）、生成、驗證、啟用 | 產生合規月計畫 | 先檢核至少一批動作 |
| 9 | 4 | 今日縮短、回饋、統計完善 | 只影響今天 | — |
| 10 | 5 | 50–100 動作、檢核、wger 圖片、缺圖清單、影片 | 資料可追溯 | 檢核、決定缺圖 |
| 11 | 5 | 健身房現場試用、勾實際器材、實機完整測試、細節修整 | 可連續使用一個月 | **拿去健身房試、勾實際器材**、實際使用 |

步驟 10 的資料整理可從步驟 2 之後與開發並行。步驟 8 實測前，需有已檢核動作涵蓋暖身、收操、推、拉、下肢、核心、有氧。

**之後再說（MVP 不做）**：背景休息通知、顯示上次重量（兩者待決，見 §16）、其他 LLM provider、漸進加重、App 內拍照、雲端同步、HealthKit／Apple Watch。

### 13.2 階段驗收

| 階段 | 工作 | 驗收 |
|---|---|---|
| 1 | Models（含多地點、備用欄位）、seed、SwiftData、Mock、純函式服務 | 首次匯入、重啟不重複；時間與熱量測試通過 |
| 2 | 四個 Tab、設定、Mock 課表、訓練流程、匯出匯入 | 無 API key 走完一次訓練（含切換地點與換備用）；逐組存檔、退出恢復、歷史可讀；匯出後清除再匯入一致 |
| 3 | AI 解析、生成、驗證、展開、版本 | 合法回應產生月計畫；禁止動作、未知 ID、超時、缺 weekday 皆被拒；舊計畫不受影響 |
| 4 | 縮短、備用排序完善、回饋、統計 | 只影響今天；替換符合限制；統計正確 |
| 5 | 50–100 筆資料、檢核、圖片比對與缺圖清單、影片、UX | 資料可追溯且已檢核；實機完整流程、離線可訓練 |

**注意**：Phase 3 實測正式模式前，需先有一批已檢核動作（至少涵蓋暖身、收操、推、拉、下肢、核心），否則 allowlist 是空的。

**必要測試**
- 跨月、閏年、時區變更、週一／週日映射。
- 30 分鐘上限含休息與轉場；單側動作時間。
- 未知器材、排除動作、傷勢歧義、未檢核動作被擋。
- required／optional／none 與兩種頻率的通過與拒絕；未回答不可生成；30 分鐘放得下主項有氧的情境。
- 切換地點後缺器材偵測；備用不違反限制；無備用可略過；替換不改原計畫與常用地點。
- 缺 MET 或體重不顯示假熱量。
- 背景與重啟後 timer；重複點擊不重複寫入；跨午夜。
- 縮短後容不下的情況。
- 完成率：休息日、partial、今天、分母 0。
- API 失敗保留舊資料；log 不含金鑰。
- AI 測試一律用 mock。
- 匯出匯入往返一致；損毀檔、較新版本被拒且原資料不變；匯出檔不含金鑰。

**UI 驗收**：Preview 含正常、空白、休息日、進行中、深色、放大字體；實機無截字、底部按鈕不遮清單、鍵盤不遮輸入。

## 14. 給 Claude Code 的第一個指令

### 參考專案

**主要參考：Yomika iOS**　`https://github.com/chestnuthuang/yomika-ios`

撰寫本規格時**未讀取此 repo**，以下是要去確認並沿用的項目，不代表它一定都有。由本機 Claude Code 讀取（讀不到就向 Alvin 要本機路徑，不要猜測內容）：

1. 使用者輸入 API key 的畫面、遮蔽、刪除與連線測試。
2. Keychain 存取封裝。
3. OpenAI 呼叫、model 設定、錯誤處理、用量統計。
4. 資料匯出／匯入（若有）。
5. 專案結構、簽章與建置設定。

讀完先回報：哪些可沿用、哪些沒有、哪些與本規格衝突。行為以本規格為準；不得把其中的金鑰或私人資料複製過來。

**次要參考：Yomika（Chrome 擴充版）**　`https://github.com/chestnuthuang/yomika`（`master`，查看時為 `0cf6e56`）
`server/server.mjs` 有 Responses API 呼叫（`translateChunk`，帶 `store: false`，未使用 JSON Schema）與用量估算（`normalizeUsage`、`PRICING`）。它是 Node 伺服器架構，金鑰放 `.env`，本 App 不沿用此做法。

> 請先閱讀 SPEC.md，再依 §14「參考專案」讀取 yomika-ios 並回報可沿用的部分；接著閱讀 docs/ui/ 的畫面與 docs/Fitness_App_UI_Reference.svg，檢查現有 repository、Xcode 版本與 deployment target。若為空專案，建立 SwiftUI iOS App，依 §13.1 的步驟順序完成步驟 0–6（Phase 1 與 Phase 2），每步完成後停下來讓我確認，使用 SwiftData、內建 JSON seed 與 Mock AI client。先列簡短 implementation plan，再實作並執行 build 與 unit tests。不得加入規格外功能、硬編碼 API key、虛構影片連結或 MET，或把 mock 資料標成正式建議。無法 build 時回報實際錯誤與已完成項目，不得宣稱測試通過。完成後列出檔案變更、測試結果、下一階段待辦並更新 README。Phase 3 的真實 API 等我確認後再接。

## 15. 風險

| 風險 | 影響 | 對策 |
|---|---|---|
| 備用不足 | 某些器材缺少時無法替換 | seed 每個主要動作模式涵蓋器械、啞鈴／彈力帶、徒手 |
| 動作檢核是人工活 | 最容易拖延上線 | 先做 25–30 筆自己健身房用得到的 |
| 免費簽章 7 天到期 | 訓練當天打不開 | 固定每週重裝，或付費 |
| 忘記匯出 | 刪 App 即遺失之後的紀錄 | 設定頁顯示上次匯出時間；重裝前先匯出 |
| AI 輸出不合規 | 無法生成 | 清楚錯誤訊息、保留舊計畫 |
| 時間預估不準 | 課表超時 | 一個月後依實際紀錄調整參數 |

## 16. 待決事項

| # | 事項 | 目前預設 | 卡住哪個階段 |
|---|---|---|---|
| 1 | ~~Mac、Xcode、iPhone iOS 版本~~ 已決定 | Xcode 27.2；iOS 26.0+；測試機 iPhone 13（26.5）與 iPhone 17（27.2.1） | 不卡 |
| 2 | ~~簽章方式~~ 已決定 | 免費 Personal Team | 不卡 |
| 3 | 常用地點的實際器材 | 完整健身房範本 | Phase 3、5 |
| 4 | 經驗、目標、可訓練時間 | 新手 | Mock 與政策 |
| 5 | model 是否沿用 `gpt-5.6-luna` | 沿用，可在設定改 | Phase 3 |
| 6 | 動作檢核人與方式 | 本人 | Phase 3、5 |
| 7 | 訓練量政策是否接受 | §8.7 | Phase 3 |
| 8 | 背景休息結束提醒（本機通知） | 不做 | Phase 2 |
| 9 | 顯示「上次重量」 | 不做 | Phase 2 |
| 10 | ~~App 名稱與圖示~~ 已決定 | Kitaeka、綠色圖示（見 §4）；上架前需正式查名稱與商標 | 不卡 |
