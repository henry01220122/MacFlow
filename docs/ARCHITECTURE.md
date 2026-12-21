# 程式架構與資料處理

## 從拖曳到排列

App.swift 建立選單列和設定視窗，Model.swift 管理暫停、權限、偏好及其他版本的偵測。Drag.swift 觀察視窗拖曳，Snap.swift 依游標位置選取區域，Palette.swift 繪製提示。Layout.swift 將布局比例換算成螢幕的可用範圍。Windows.swift 透過輔助使用 API 分段調整位置與尺寸，讀回結果後決定是否需要再試。App 自訂最小尺寸和系統動畫都可能影響結果。

## 從按鍵到選窗

HotKeys.swift 管理布局快捷鍵。SwitchKeys.swift 處理切換列的快捷鍵，SwitchLogic.swift 決定選取方向與連選時機。AppSwitcher.swift 連接選取狀態和 SwitcherView.swift。WindowPreview.swift 查詢視窗與擷取影像，使用者確認後才讓選中的最小化視窗回到前景。

## 資料留在哪裡

- 一般偏好、快捷鍵和工作情境存入本機 UserDefaults。情境名稱由使用者輸入，另存顯示器資訊、布局比例與視窗識別摘要。識別摘要使用程序、啟動時間、App 識別碼及標題配對，重新開啟 App 後可能無法對應。
- 縮圖預設關閉。開啟後以 ScreenCaptureKit 取得視窗影像，最近的預覽僅暫存在記憶體中，關閉縮圖會清除快取。預覽可能包含私人資料，分享螢幕前可先關閉。
- 視窗管理在本機執行，沒有分析服務或 AI API。使用者可隨時在系統設定撤回權限。
- Release 和 Debug 分別使用 tw.local.MacFlow.Release、tw.local.MacFlow.Debug。舊版偏好不會自動匯入。請只為實際使用的版本授權。
