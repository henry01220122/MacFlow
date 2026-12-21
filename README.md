# MacFlow 1.0

MacFlow 是以 Swift、AppKit 和 SwiftUI 開發的 macOS 選單列工具。把視窗拖到螢幕上緣就能分割桌面，也可以從同一個 App 的多張縮圖中選到指定視窗。

![MacFlow 懸浮選單，左側三分之二已高亮](docs/images/palette.png)

上圖由專案的 SwiftUI 選單測試渲染。

## 快速開始

需要 macOS 14 以上。

### 方式一：直接下載使用（推薦）
1. 前往本專案的 [Releases 頁面](../../releases) 下載最新版本的 `MacFlow.zip`（或直接下載根目錄的 `MacFlow.zip`）。
2. 雙擊解壓縮 `MacFlow.zip`，將得到的 `MacFlow.app` 拖入「應用程式（Applications）」資料夾。
3. 雙擊開啟 `MacFlow`（若系統提示無法驗證開發者，請在圖示上按**右鍵 → 打開**，或至「系統設定 → 隱私權與安全性」點擊強制打開）。
4. 開啟後請參考下方第 3 步設定輔助使用權限。

### 方式二：從原始碼建置（開發者）
原始碼專案使用 Xcode 16 格式，實際建置環境為 Xcode 27.3。無須下載外部套件或提供 AI 金鑰。

1. 開啟 `MacFlow.xcodeproj`，選擇 MacFlow 和 My Mac，按 `⌘R` 執行 Debug。要日常使用，請依下方指令產生 Release。
2. 從選單列開啟「MacFlow 設定」。如果有其他版本正在執行，先結束其他版本。1.0 偵測到另一版時會暫停視窗控制和快捷鍵。
3. 在「權限管理」開啟系統設定。由使用者核准輔助使用，若系統可選擇控制對象，只加入要管理的 App。
4. 在「視窗預覽」將切換快捷鍵從「關閉」改成「`⌥ Tab`」。需要看縮圖時才開啟「啟用視窗縮圖」並核准螢幕錄影。


### 本機建置

在此專案根目錄執行以下指令。

```bash
Scripts/package.sh
```

完成後解壓縮 `dist/MacFlow-1.0.0-macOS.zip`，將 MacFlow.app 放在固定位置再啟動及授權。此腳本使用本機臨時簽章。尚未使用 Developer ID 簽署或公證，從網路下載的執行檔可能無法直接開啟。可從原始碼在自己的 Mac 編譯。重新建置後，系統可能要求重新授權。

## 平常怎麼用

| 動作 | 操作方式 |
| --- | --- |
| 排列 | 拖曳標題列至上緣中央，在半邊、四角、三欄、寬窄布局和最大化之間選擇，放開滑鼠套用 |
| 快速調整 | ⌃⌥ 加方向鍵排到對應半邊，⌃⌥C 置中，⌃⌥Return 最大化，⌃⌥Delete 還原 |
| 選窗 | 按住 Option 再按 Tab，左右鍵選 App，按 ↑ 進入縮圖列或用滑鼠選縮圖，放開 Option 確認。Esc 取消 |
| 找回視窗 | 選擇標示「已最小化」的卡片再確認。部分 App 或受保護內容只能顯示名稱或最近的預覽 |
| 工作情境 | 在「工作情境」命名並儲存目前布局，之後還原仍開啟的視窗。已關閉的文件不會重新開啟 |
| 整理桌面 | 從選單列隱藏其他或全部視窗，再次觸發可還原。也能在一般設定開啟搖動視窗隱藏其他視窗 |

若同時出現 macOS 和 MacFlow 的排列預覽，可在一般設定停用其中一種吸附方式。建議保留系統 ⌘Tab，避免系統切換列與自訂快捷鍵衝突。跨桌面、多螢幕、固定尺寸視窗及個別 App 的行為可能不同。

## 開發與測試

```bash
Scripts/build.sh Debug
Scripts/test.sh
Scripts/palette-test.sh
Scripts/switcher-test.sh --cache-only
```

後兩項需要已登入的圖形桌面。完整切換器測試會暫時註冊快捷鍵，需使用獨立示範程式。詳見[測試範圍](docs/TEST_REPORT.md)。

- [程式架構與資料處理](docs/ARCHITECTURE.md)
- [1.0.0 變更紀錄](CHANGELOG.md)
- [參考資料](docs/REFERENCES.md)與 [AI 使用說明](docs/AI_USAGE.md)
