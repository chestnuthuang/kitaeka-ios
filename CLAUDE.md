# Kitaeka iOS

個人用 iOS 健身 App：每月設定目標與限制，AI 產生以一週為循環的月課表，到健身房依序完成訓練。

## 以 SPEC.md 為準

- **`SPEC.md` 是唯一的規格來源。** 任何文件、畫面稿、參考專案（yomika-ios）、本檔案或過去對話與 SPEC.md 衝突時，一律以 SPEC.md 為準。
- 版面參考 `docs/ui/`（深色版在 `docs/ui/dark/`；PNG 看版面、HTML 查尺寸與色碼）。`docs/Fitness_App_UI_Reference.svg` 與 `docs/ui/` 不同時以 `docs/ui/` 為準；畫面稿與 SPEC.md 文字不同時以 SPEC.md 為準。
- 標記【暫定】的項目是預設決定，產品擁有者（Alvin）可推翻；推翻後先更新 SPEC.md 再改程式。
- 規格沒寫的決定，先問，不要自行假設。不得加入規格外功能（見 SPEC.md §1「不做」與 §13.1「之後再說」）。

## 工作方式

- 依 SPEC.md §13.1 的步驟順序施工，**一次做一步，每步做完停下來等 Alvin 確認**才進下一步。
- 每步要能 build、通過測試、在模擬器或實機看得到結果。無法 build 時回報實際錯誤與已完成項目，不得宣稱測試通過。
- 每步完成後列出檔案變更、測試結果、下一步待辦，並更新 README。
- Phase 3 的真實 OpenAI API 等 Alvin 確認後再接；在那之前只用 Mock AI client。

## 不可做

- 不得硬編碼、提交或 log API key 與 prompt。key 只存 Keychain，不進 SwiftData、UserDefaults、匯出檔。
- 不得捏造影片連結、MET 值、安全標籤；缺漏填 `null`。
- 不得把 mock／示範資料標成正式建議；Mock 模式要清楚標示「示範資料」，正式模式不得默默改用 mock。
- 不得從 yomika-ios 複製金鑰、Team 以外的私人設定或私人資料。

## 參考專案

- yomika-ios：本機與本專案同層的 `../yomika-ios`（GitHub `chestnuthuang/yomika-ios`）。Keychain 封裝、API key 設定畫面、OpenAI Responses 呼叫、用量統計可參考；行為以 SPEC.md 為準。
