# 參考資料

以 [Wins](https://wins.cool/zh-hant) 的邊緣排列和懸浮選單、[oh-my-tab](https://github.com/eacryo/oh-my-tab) 的選單列與快捷鍵體驗作為需求研究。MacFlow 自行實作核心行為，沒有引入這兩個產品的程式碼、圖示或錄影。專案圖示的繪製程式位於 Scripts/Icon.swift。

使用 Apple 隨系統提供的框架，無額外第三方套件。主要文件包括 [AppKit](https://developer.apple.com/documentation/appkit)、[AXUIElement](https://developer.apple.com/documentation/applicationservices/axuielement)、[ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit)、[SMAppService](https://developer.apple.com/documentation/servicemanagement/smappservice)。
