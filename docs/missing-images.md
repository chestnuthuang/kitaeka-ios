# 動作圖片：下載清單與缺圖清單

SPEC §7。來源為 Wikimedia Commons（wger 的 API 受 robots.txt 限制無法取用）。Wikimedia 要求程式下載時附聯絡方式，所以改由 Alvin 用瀏覽器手動下載，不需要提供任何個人資訊。

授權與作者已逐頁查過（資料存在 `docs/image-candidates.json`）。只收 CC0、公有領域、CC BY、CC BY-SA；作者不明、GFDL、授權寫得不清楚的都不收。

## 怎麼下載

1. 用 Mac 的瀏覽器打開下表的「頁面」連結。
2. 在頁面上的大圖按右鍵 →「將影像儲存為…」（SVG 會存成 PNG 預覽，這樣就可以）。GIF 動畫請點頁面上的「Original file」再存。
3. 存到 `docs/images-inbox/`，**檔名不要改**。
4. 全部存好跟 Claude 說，Claude 會縮圖、配對到動作、記錄出處，打包進 App。

## 處理結果（2026-11-28）

已放進 App（`Kitaeka/Resources/ExerciseImages/`，以動作 ID 命名，只轉檔與縮小、未修改內容；出處寫在 `exercises.json` 的 `images`）：

| 動作 | 圖 |
|---|---|
| 啞鈴臥推、啞鈴肩推、伏地挺身、臀橋 | Everkinetic 起始／結束各 2 張（CC BY-SA 3.0） |
| 棒式 | Plank_exercise.svg（Pk0001，CC BY-SA 4.0） |
| 徒手深蹲 | Squats_01.gif 動畫（Zimmermanns，CC BY 3.0） |
| 跑步機快走 | Girl_walking_on_treadmill.jpg（Tyler Read，CC BY 2.0） |
| 滑輪下拉 | 只用 Wide_grip_lat_pull_down_2.svg（起始姿勢，Everkinetic，CC BY-SA 3.0） |
| 坐姿划船 | Seated_cable_rows_1/2.svg（滑輪版，動作相同，Alvin 同意採用） |
| 划船機 | Rowing_Machines.jpg（美國空軍，公有領域） |

下載了但沒用：

| 圖 | 原因 |
|---|---|
| Wide_grip_lat_pull_down_1.svg | 畫的是頸後下拉，和注意事項「不要把橫桿拉到頸後」衝突（第 2 張起始姿勢有採用） |
| Leg_Press_Machine.jpg | 只有機器正面，看不出動作（Alvin 同意不用） |
| Man_on_an_Exercise_Bike_GIF_Animation_Loop.gif | 原檔只有 75×100，太糊 |
| Bridge_exercise.svg | 臀橋改用 Everkinetic 版，畫風一致 |

## A. 下載清單（原始紀錄，共 19 張）

「配對」欄：**確定** = 圖的動作與 App 的動作一致；**待確認** = 動作相近但不完全相同，請下載後看一下，決定要不要用。

| 動作 | 圖檔 | 作者 | 授權 | 配對 | 頁面 |
|---|---|---|---|---|---|
| 啞鈴臥推 | Bench_press_dumbbell_1.svg | Everkinetic | CC BY-SA 3.0 | 確定（起始） | [開啟](https://commons.wikimedia.org/wiki/File:Bench_press_dumbbell_1.svg) |
| 啞鈴臥推 | Bench_press_dumbbell_2.svg | Everkinetic | CC BY-SA 3.0 | 確定（結束） | [開啟](https://commons.wikimedia.org/wiki/File:Bench_press_dumbbell_2.svg) |
| 啞鈴肩推 | Dumbbell_shoulder_press_1.svg | Everkinetic | CC BY-SA 3.0 | 確定（起始） | [開啟](https://commons.wikimedia.org/wiki/File:Dumbbell_shoulder_press_1.svg) |
| 啞鈴肩推 | Dumbbell_shoulder_press_2.svg | Everkinetic | CC BY-SA 3.0 | 確定（結束） | [開啟](https://commons.wikimedia.org/wiki/File:Dumbbell_shoulder_press_2.svg) |
| 滑輪下拉 | Wide_grip_lat_pull_down_1.svg | Everkinetic | CC BY-SA 3.0 | 確定（起始） | [開啟](https://commons.wikimedia.org/wiki/File:Wide_grip_lat_pull_down_1.svg) |
| 滑輪下拉 | Wide_grip_lat_pull_down_2.svg | Everkinetic | CC BY-SA 3.0 | 確定（結束） | [開啟](https://commons.wikimedia.org/wiki/File:Wide_grip_lat_pull_down_2.svg) |
| 伏地挺身 | Push_ups_1.svg | Everkinetic | CC BY-SA 3.0 | 確定（起始） | [開啟](https://commons.wikimedia.org/wiki/File:Push_ups_1.svg) |
| 伏地挺身 | Push_ups_2.svg | Everkinetic | CC BY-SA 3.0 | 確定（結束） | [開啟](https://commons.wikimedia.org/wiki/File:Push_ups_2.svg) |
| 坐姿划船 | Seated_cable_rows_1.svg | Everkinetic | CC BY-SA 3.0 | 待確認：畫的是滑輪划船，動作相同、器材不同 | [開啟](https://commons.wikimedia.org/wiki/File:Seated_cable_rows_1.svg) |
| 坐姿划船 | Seated_cable_rows_2.svg | Everkinetic | CC BY-SA 3.0 | 待確認（同上） | [開啟](https://commons.wikimedia.org/wiki/File:Seated_cable_rows_2.svg) |
| 棒式 | Plank_exercise.svg | Pk0001 | CC BY-SA 4.0 | 確定（Claude 已看過） | [開啟](https://commons.wikimedia.org/wiki/File:Plank_exercise.svg) |
| 臀橋 | Bridge-1.png | Everkinetic | CC BY-SA 3.0 | 待確認：還沒看過圖 | [開啟](https://commons.wikimedia.org/wiki/File:Bridge-1.png) |
| 臀橋 | Bridge-2.png | Everkinetic | CC BY-SA 3.0 | 待確認（同上） | [開啟](https://commons.wikimedia.org/wiki/File:Bridge-2.png) |
| 臀橋（另一選擇） | Bridge_exercise.svg | Pk0001 | CC BY-SA 4.0 | 待確認：還沒看過圖 | [開啟](https://commons.wikimedia.org/wiki/File:Bridge_exercise.svg) |
| 徒手深蹲 | Squats_01.gif | Zimmermanns | CC BY 3.0 | 確定，但逆光、畫質普通 | [開啟](https://commons.wikimedia.org/wiki/File:Squats_01.gif) |
| 跑步機快走 | Girl_walking_on_treadmill.jpg | Tyler Read | CC BY 2.0 | 確定（Claude 已看過） | [開啟](https://commons.wikimedia.org/wiki/File:Girl_walking_on_treadmill.jpg) |
| 划船機 | Rowing_Machines.jpg | Airman 1st Class Erin Currie（美國空軍） | 公有領域 | 確定 | [開啟](https://commons.wikimedia.org/wiki/File:Rowing_Machines.jpg) |
| 固定式腳踏車 | Man_on_an_Exercise_Bike_GIF_Animation_Loop.gif | VideoPlasty | CC BY-SA 4.0 | 確定（卡通動畫） | [開啟](https://commons.wikimedia.org/wiki/File:Man_on_an_Exercise_Bike_GIF_Animation_Loop.gif) |
| 腿推 | Leg_Press_Machine.jpg | Paulmcdonald | CC BY-SA 4.0 | 待確認：只有機器、沒有人在做 | [開啟](https://commons.wikimedia.org/wiki/File:Leg_Press_Machine.jpg) |

另外可考慮（授權還沒逐頁確認，下載前請看頁面下方授權欄是不是 CC BY 或 CC BY-SA）：

- 徒手深蹲：[Bodyweight Squats.gif](https://commons.wikimedia.org/wiki/File:Bodyweight_Squats.gif)（搜尋結果顯示 CC BY-SA 4.0，作者 Danielflefil），畫質可能比上面那張好。
- 跑步機跑步：[Treadmill-gym.jpg](https://commons.wikimedia.org/wiki/File:Treadmill-gym.jpg)（CC BY-SA 4.0，GhoziSeptiandri），還沒看過圖。

## B. 缺圖（先用 placeholder）

等你決定：自己拍，或繼續用 placeholder（SPEC §7）。

| 動作 ID | 名稱 | 原因 |
|---|---|---|
| chest_press | 胸推（器械） | 找不到器械胸推的示意圖 |
| leg_press | 腿推 | 只有機器照片，不採用 |
| stationary_bike | 固定式腳踏車 | 動畫太小，不採用 |
| band_lat_pulldown | 彈力帶下拉 | 找不到 |
| dumbbell_row | 單臂啞鈴划船 | 找不到（只有直立划船，是不同動作） |
| dumbbell_romanian_deadlift | 啞鈴羅馬尼亞硬舉 | 找不到（只有槓鈴硬舉，是不同動作） |
| shoulder_press_machine | 肩推（器械） | 找不到 |
| dead_bug | 死蟲式 | 找不到 |
| elliptical | 橢圓機 | 有照片，但作者不明，不收 |
| treadmill_run | 跑步機跑步 | 有候選（見上），還沒確認 |
| jog_in_place | 原地慢跑 | 找不到 |
| bodyweight_squat 的 Everkinetic 版 | Squats-1.png | 不採用：畫的是槓鈴深蹲 |

## 第二批（步驟 10，新增的 39 筆動作）

**2026-11-28 Alvin 決定先不下載，全部維持 placeholder。** 之後想補時照下表下載，或在健身房自己拍（SPEC §7 允許，記為自有素材）。

候選圖由網路搜尋找到；Everkinetic 系列的作者與授權（CC BY-SA 3.0）在搜尋結果與第一批逐頁確認中一致。標「請確認授權」的三張不是 Everkinetic，下載時請看頁面下方「Licensing」寫的是不是 CC BY／CC BY-SA／Public domain，不是的話就不要存。

下載方式同上：瀏覽器打開頁面 → 大圖右鍵另存（GIF 點「Original file」）→ 存到 `docs/images-inbox/`，檔名不改。

| 動作 | 圖檔 | 配對 | 頁面 |
|---|---|---|---|
| 滑輪三頭下壓 | Triceps_pushdown_with_cable_1.svg | 確定（起始） | [開啟](https://commons.wikimedia.org/wiki/File:Triceps_pushdown_with_cable_1.svg) |
| 滑輪三頭下壓 | Triceps_pushdown_with_cable_2.svg | 確定（結束） | [開啟](https://commons.wikimedia.org/wiki/File:Triceps_pushdown_with_cable_2.svg) |
| 啞鈴側平舉 | Dumbbell-lateral-raises-1.png | 確定 | [開啟](https://commons.wikimedia.org/wiki/File:Dumbbell-lateral-raises-1.png) |
| 啞鈴側平舉 | Dumbbell-lateral-raises-2.png | 確定 | [開啟](https://commons.wikimedia.org/wiki/File:Dumbbell-lateral-raises-2.png) |
| 側棒式 | Side_plank_1.svg | 確定 | [開啟](https://commons.wikimedia.org/wiki/File:Side_plank_1.svg) |
| 側棒式 | Side_plank_2.svg | 確定 | [開啟](https://commons.wikimedia.org/wiki/File:Side_plank_2.svg) |
| 啞鈴二頭彎舉 | Biceps_curl_with_dumbbell_1.svg | 確定 | [開啟](https://commons.wikimedia.org/wiki/File:Biceps_curl_with_dumbbell_1.svg) |
| 啞鈴二頭彎舉 | Biceps_curl_with_dumbbell_2.svg | 確定 | [開啟](https://commons.wikimedia.org/wiki/File:Biceps_curl_with_dumbbell_2.svg) |
| 啞鈴飛鳥 | Dumbbell_flys_1.svg | 確定 | [開啟](https://commons.wikimedia.org/wiki/File:Dumbbell_flys_1.svg) |
| 啞鈴飛鳥 | Dumbbell_flys_2.svg | 確定 | [開啟](https://commons.wikimedia.org/wiki/File:Dumbbell_flys_2.svg) |
| 椅上撐體 | Bench_dips_1.svg | 確定 | [開啟](https://commons.wikimedia.org/wiki/File:Bench_dips_1.svg) |
| 椅上撐體 | Bench_dips_2.svg | 確定 | [開啟](https://commons.wikimedia.org/wiki/File:Bench_dips_2.svg) |
| 啞鈴過頭三頭伸展 | Standing-overhead-triceps-extension-1.gif | 確定 | [開啟](https://commons.wikimedia.org/wiki/File:Standing-overhead-triceps-extension-1.gif) |
| 啞鈴過頭三頭伸展 | Standing-overhead-triceps-extension-2.gif | 確定 | [開啟](https://commons.wikimedia.org/wiki/File:Standing-overhead-triceps-extension-2.gif) |
| 鳥狗式 | Birddog_exercise.svg | 確定，**請確認授權** | [開啟](https://commons.wikimedia.org/wiki/File:Birddog_exercise.svg) |
| 捲腹 | Crunch_exercise.svg | 確定，**請確認授權** | [開啟](https://commons.wikimedia.org/wiki/File:Crunch_exercise.svg) |
| 大腿前側伸展 | Quad_stretch-CDC_strength_training_for_older_adults.gif | 確定，**請確認授權** | [開啟](https://commons.wikimedia.org/wiki/File:Quad_stretch-CDC_strength_training_for_older_adults.gif) |
| 弓步（徒手、啞鈴） | Walking_lunges_1.svg | 待確認 | [開啟](https://commons.wikimedia.org/wiki/File:Walking_lunges_1.svg) |
| 坐姿腿彎舉 | Lying_leg_curl_machine_1.svg | 待確認：圖是俯臥式 | [開啟](https://commons.wikimedia.org/wiki/File:Lying_leg_curl_machine_1.svg) |
| 坐姿腿彎舉 | Lying_leg_curl_machine_2.svg | 待確認（同上） | [開啟](https://commons.wikimedia.org/wiki/File:Lying_leg_curl_machine_2.svg) |
| 彈力帶拉開 | Back-flyes-with-resistance-bands-1.png | 待確認：彈力帶反向飛鳥 | [開啟](https://commons.wikimedia.org/wiki/File:Back-flyes-with-resistance-bands-1.png) |
| 彈力帶拉開 | Back-flyes-with-resistance-bands-2.png | 待確認（同上） | [開啟](https://commons.wikimedia.org/wiki/File:Back-flyes-with-resistance-bands-2.png) |
| 高腳杯深蹲 | Squats_using_dumbbells_1.svg | 待確認：啞鈴拿在兩側 | [開啟](https://commons.wikimedia.org/wiki/File:Squats_using_dumbbells_1.svg) |
| 高腳杯深蹲 | Squats_using_dumbbells_2.svg | 待確認（同上） | [開啟](https://commons.wikimedia.org/wiki/File:Squats_using_dumbbells_2.svg) |

不用下載：滑輪坐姿划船沿用第一批的 Seated_cable_rows_1/2.svg。

第二批找不到合適示意圖（先用 placeholder）：腿伸展、臉拉、滑輪夾胸、滑輪二頭彎舉、滑輪伐木、啞鈴俯身飛鳥、啞鈴登階、啞鈴提踵、啞鈴臀推、彈力帶划船、彈力帶胸推、彈力帶肩推、彈力帶側走、登山者、上斜伏地挺身、靠牆蹲、大腿後側伸展、胸部伸展、髖屈肌伸展、貓牛式、手臂繞環、擺腿、嬰兒式（後三者只有授權不一的瑜伽照片）。
