import SwiftUI

enum Page: String, CaseIterable, Identifiable {
  case preview = "視窗預覽"
  case general = "一般設定"
  case layout = "布局與快捷鍵"
  case profile = "工作情境"
  case screens = "顯示器"
  case access = "權限管理"
  var id: String { rawValue }
  var icon: String {
    switch self {
    case .preview: return "macwindow.on.rectangle"
    case .general: return "slider.horizontal.3"
    case .layout: return "rectangle.split.2x2"
    case .profile: return "square.stack.3d.up"
    case .screens: return "display.2"
    case .access: return "hand.raised"
    }
  }
}

struct Diagram: View {
  let action: Action
  var body: some View {
    if let unit = action.unit {
      let rect = unit.expanded(in: CGRect(x: 0, y: 0, width: 46, height: 28))
      ZStack(alignment: .topLeading) {
        RoundedRectangle(cornerRadius: 5).fill(.secondary.opacity(0.13))
        RoundedRectangle(cornerRadius: 3).fill(
          LinearGradient(
            colors: [.cyan, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .frame(width: rect.width - 2, height: rect.height - 2).offset(
          x: rect.minX + 1, y: rect.minY + 1)
      }.frame(width: 46, height: 28)
    } else {
      let icons: [Action: String] = [
        .center: "scope", .restore: "arrow.uturn.backward", .next: "arrow.right.to.line",
        .previous: "arrow.left.to.line", .others: "rectangle.on.rectangle",
        .all: "rectangle.compress.vertical",
      ]
      Image(systemName: icons[action] ?? "macwindow").font(.title2).foregroundStyle(.blue).frame(
        width: 46, height: 28)
    }
  }
}

struct SettingsView: View {
  @ObservedObject var model: Model
  @State private var page: Page? = AXIsProcessTrusted() ? .general : .access
  init(model: Model, initial: Page? = nil) {
    self.model = model
    _page = State(initialValue: initial ?? .preview)
  }
  @State private var name = ""
  @State private var deletion: Profile?
  var body: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 18) {
        HStack {
          Image(nsImage: NSImage(named: "Flow") ?? NSApp.applicationIconImage).resizable().frame(
            width: 42, height: 42)
          Text("MacFlow").font(.title2.bold())
        }.padding(.leading, 14).padding(.top, 38)
        VStack(spacing: 5) {
          ForEach(Page.allCases) { item in
            Button {
              page = item
            } label: {
              HStack(spacing: 9) {
                Image(systemName: item.icon).frame(width: 20).foregroundStyle(Color.blue)
                Text(item.id).fontWeight(page == item ? .semibold : .regular)
                Spacer()
              }.padding(10).contentShape(Rectangle())
                .background(
                  Color.blue.opacity(page == item ? 0.15 : 0),
                  in: RoundedRectangle(cornerRadius: 10))
            }.buttonStyle(.plain)
          }
        }.padding(.horizontal, 10)
        Spacer()
        VStack(alignment: .leading, spacing: 12) {
          Label(
            model.otherVersionOpen ? "另有版本執行中" : model.paused
              ? "已暫停"
              : (model.previewActive && !model.trusted ? "僅預覽" : (model.trusted ? "運作中" : "等待授權")),
            systemImage: "circle.fill"
          ).font(.caption).foregroundStyle(
            model.active || model.previewActive ? Color.green : Color.orange)
          Button(model.paused ? "恢復運作" : "暫停運作") { model.paused.toggle() }
            .frame(maxWidth: .infinity, alignment: .leading)
          Text(
            "版本 "
              + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
                ?? "1.0.0")
          ).font(.caption).foregroundStyle(.secondary)
        }.padding(20)
      }.frame(width: 185).background(.thinMaterial)
      Divider()
      VStack(alignment: .leading, spacing: 0) {
        Text((page ?? .general).id).font(.largeTitle.bold()).padding(.horizontal, 26).padding(
          .top, 36
        ).padding(.bottom, 16)
        if model.otherVersionOpen {
          Label("偵測到另一版 MacFlow，已暫停控制。結束另一版後會自動恢復。", systemImage: "pause.circle")
            .foregroundStyle(.orange).padding(.horizontal, 24).padding(.bottom, 12)
        }
        ScrollView {
          VStack(alignment: .leading, spacing: 16) {
            switch page {
            case .preview: previewPage
            case .general, nil: general
            case .layout: layouts
            case .access: access
            case .profile: profiles
            case .screens: screens
            }
          }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 26).padding(
            .bottom, 24)
        }
        Divider()
        Label(model.message, systemImage: "info.circle").font(.callout).foregroundStyle(.secondary)
          .padding(.horizontal, 22).frame(minHeight: 46)
      }.frame(maxWidth: .infinity, alignment: .leading)
    }
    .background(Color(nsColor: .windowBackgroundColor)).ignoresSafeArea()
    .toggleStyle(.switch)
    .onChange(of: page) { _, _ in model.stopRecording() }
    .alert(
      "刪除「\(deletion?.name ?? "")」？",
      isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } })
    ) {
      Button("取消", role: .cancel) {}
      Button("刪除", role: .destructive) { if let deletion { model.remove(deletion) } }
    }
  }

  var previewPage: some View {
    Group {
      HStack(spacing: 18) {
        VStack(alignment: .leading, spacing: 9) {
          Text("先看一眼，再切換").font(.title2.bold())
          Text("開啟切換列後，用 Tab 選 App。按 ↑ 選擇視窗，或點選縮圖直接切換。").lineSpacing(4)
        }
        Spacer()
        HStack(spacing: 5) {
          ForEach(0..<3, id: \.self) { i in
            VStack(alignment: .leading, spacing: 5) {
              RoundedRectangle(cornerRadius: 7).fill(i == 1 ? Color.mint : .white.opacity(0.49))
                .frame(width: 54, height: 41)
              Capsule().fill(.white.opacity(0.72)).frame(width: 34, height: 3)
            }.offset(y: i == 1 ? -7 : 0)
          }
        }.padding(10).background(.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 14))
      }.foregroundStyle(.white).padding(20).background(
        LinearGradient(
          colors: [
            Color(red: 0.06, green: 0.14, blue: 0.30), Color(red: 0.05, green: 0.41, blue: 0.49),
          ], startPoint: .topLeading, endPoint: .bottomTrailing),
        in: RoundedRectangle(cornerRadius: 18))
      VStack(alignment: .leading, spacing: 12) {
        Toggle(
          isOn: Binding(
            get: { model.previewsOn },
            set: { on in
              if on { model.requestPreview() } else { model.previewsOn = false }
            })
        ) { Text("啟用視窗縮圖").font(.headline).frame(maxWidth: .infinity, alignment: .leading) }
        Text("只在預覽時擷取所選 App。最近縮圖僅在記憶體保留最多兩分鐘，供隱藏或最小化時使用。關閉縮圖會清除快取，不會撤銷系統權限。").foregroundStyle(.secondary)
        if model.previewsOn && !model.captureAllowed {
          HStack {
            Button("開啟螢幕錄影設定") { model.openCaptureSettings() }.buttonStyle(.borderedProminent)
            Button("重新檢查") { model.check() }
          }
        }
        if model.captureAllowed && model.previewsOn {
          HStack(spacing: 10) {
            Menu("立即預覽…") {
              ForEach(model.previewApps, id: \.processIdentifier) { app in
                Button(app.localizedName ?? "App") { model.previews.show(app) }
              }
            }.fixedSize().disabled(!model.previewActive)
          }
        }
        Divider()
        HStack {
          Label("MacFlow 切換列", systemImage: "rectangle.stack").font(.headline)
          Spacer()
          Picker("切換快捷鍵", selection: Binding(get: { model.shortcutMode }, set: model.selectMode)) {
            ForEach(SwitchMode.allCases, id: \.self) { mode in Text(mode.label).tag(mode) }
          }.labelsHidden().pickerStyle(.segmented).frame(width: 250)
            .disabled(!model.canSwitch)
        }
        Text("建議使用 ⌥Tab，保留系統的 ⌘Tab。選擇 ⌘Tab 需要允許過濾鍵盤事件，可能與系統切換列衝突。關閉縮圖後仍能切換 App。")
          .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        Text(model.switchStatus).font(.callout).fixedSize(horizontal: false, vertical: true)
        HStack {
          Button("開啟切換列") { model.openSwitcher() }
        }.disabled(!model.canSwitch)
      }.card()
      Text("最多列出 16 個視窗。按 ↑ 選擇最小化的視窗，放開切換鍵才還原。系統未提供畫面時會顯示上次預覽或視窗名稱。").font(.callout).foregroundStyle(.secondary)
    }
  }

  var general: some View {
    Group {
      HStack {
        VStack(alignment: .leading, spacing: 10) {
          Text("讓視窗各就各位").font(.title2.bold())
          Text("拖曳標題列至螢幕上方中央，移到布局色塊後放開。").lineSpacing(4)
        }
        Spacer()
        HStack(spacing: 6) {
          RoundedRectangle(cornerRadius: 7).fill(.white).frame(width: 68)
          VStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 7).fill(.mint)
            RoundedRectangle(cornerRadius: 7).fill(.white.opacity(0.6))
          }.frame(width: 49)
        }.frame(height: 82)
      }.foregroundStyle(.white).padding(22)
        .background(
          LinearGradient(
            colors: [
              Color(red: 0.08, green: 0.17, blue: 0.41), Color(red: 0.08, green: 0.42, blue: 0.61),
            ], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 18))
      VStack(spacing: 12) {
        Toggle(isOn: Binding(get: { model.login }, set: model.setLogin)) {
          Text("登入時啟動").frame(maxWidth: .infinity, alignment: .leading)
        }
        Divider()
        Toggle(isOn: $model.edges) {
          Text("螢幕邊緣吸附").frame(maxWidth: .infinity, alignment: .leading)
        }
        Divider()
        Toggle(isOn: $model.palette) {
          Text("上方懸浮布局選單").frame(maxWidth: .infinity, alignment: .leading)
        }
        Divider()
        Toggle(isOn: $model.shakeEnabled) {
          VStack(alignment: .leading, spacing: 4) {
            Text("搖動視窗以隱藏其他視窗")
            Text("按住標題列，約一秒內左右來回兩次。再次搖動即可還原。").font(.caption).foregroundStyle(.secondary)
          }.frame(maxWidth: .infinity, alignment: .leading)
        }
      }.card()
      Text("若同時出現兩種排列預覽，可在「系統設定 › 桌面與 Dock」檢查視窗排列選項，或關閉上方的吸附功能。")
        .foregroundStyle(.secondary)
      if !model.trusted { Button("前往授權") { page = .access }.buttonStyle(.borderedProminent) }
    }
  }
  var access: some View {
    VStack(alignment: .leading, spacing: 18) {
      Image(systemName: model.trusted ? "checkmark.shield.fill" : "hand.raised.fill")
        .font(.system(size: 44)).foregroundStyle(.blue.gradient)
      Text(model.trusted ? "已授權 · 仍受系統選取範圍限制" : "允許 MacFlow 管理視窗").font(.title2.bold())
      Text("MacFlow 需要輔助使用權限，才能讀取視窗資訊、調整位置與大小，並在拖曳時顯示預覽。這項權限可以控制其他 App，請確認授權對象為 MacFlow。")
        .lineSpacing(5)
      if !model.trusted {
        Text(
          "若系統顯示 System & App Protection Override，請選 Choose Apps，只加入要管理的 App。舊版系統請在「輔助使用」開啟 MacFlow。"
        )
        HStack {
          Button("開啟系統設定") { model.authorize() }.buttonStyle(.borderedProminent)
          Button("重新檢查") { model.check() }
        }
      } else {
        Button("設定視窗布局") { page = .layout }.buttonStyle(.borderedProminent)
      }
      Divider()
      Label("只有視窗縮圖需要螢幕錄影權限。可在「視窗預覽」個別開啟。", systemImage: "eye.slash").foregroundStyle(.secondary)
    }.card()
  }
  var layouts: some View {
    Group {
      Text("按一下按鍵組合即可重新錄製。搭配 ⌃、⌥ 或 ⌘，按 Esc 取消。").foregroundStyle(.secondary)
      ForEach(Action.allCases) { a in
        let shortcut = model.shortcuts[a.id]
        HStack(spacing: 12) {
          Diagram(action: a)
          Text(a.id).fontWeight(.medium)
          Spacer()
          if model.conflicts.contains(a) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).help(
              "此組合無法註冊")
          }
          Button(model.recording == a ? "按下按鍵…" : shortcut?.label ?? "錄製") { model.record(a) }
            .frame(minWidth: 88)
          Button {
            model.store(a, nil)
          } label: {
            Image(systemName: "xmark.circle")
          }.buttonStyle(.plain)
            .disabled(shortcut == nil || model.recording != nil).help("清除")
          Toggle(
            "啟用",
            isOn: Binding(
              get: { shortcut?.enabled ?? false },
              set: { flag in
                if var value = shortcut {
                  value.enabled = flag
                  model.store(a, value)
                }
              })
          ).labelsHidden().disabled(shortcut == nil || model.recording != nil)
        }.card()
      }
    }
  }
  var profiles: some View {
    Group {
      Text("記住目前開著、未最小化且可調整的視窗。移除外接螢幕後，會依比例放到主螢幕。").foregroundStyle(.secondary)
      HStack {
        TextField("情境名稱，例如「報告撰寫」", text: $name).textFieldStyle(.roundedBorder)
        Button("儲存目前布局") { if model.save(name) { name = "" } }
          .buttonStyle(.borderedProminent).disabled(
            !model.active || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }.card()
      if model.profiles.isEmpty {
        ContentUnavailableView(
          "尚無工作情境", systemImage: "square.stack.3d.up",
          description: Text("排列好視窗後，在上方輸入名稱。"))
      }
      ForEach(model.profiles) { p in
        HStack(spacing: 14) {
          Image(systemName: "square.stack.3d.up.fill").font(.title).foregroundStyle(.blue.gradient)
          VStack(alignment: .leading, spacing: 5) {
            Text(p.name).font(.headline)
            Text("\(p.entries.count) 個視窗 · \(Set(p.entries.map(\.place.display)).count) 部顯示器")
              .foregroundStyle(.secondary)
          }
          Spacer()
          Button("套用") { model.recall(p) }.disabled(!model.active)
          Button {
            deletion = p
          } label: {
            Image(systemName: "trash")
          }.help("刪除情境")
        }.card()
      }
      Text("僅套用至仍可辨識的視窗，不會重新開啟 App。情境存在本機，包含位置、名稱和視窗識別摘要。").font(.callout).foregroundStyle(
        .secondary)
    }
  }
  var screens: some View {
    Group {
      Text("依系統順序切換，尺寸使用邏輯點數，已扣除選單列與 Dock。").foregroundStyle(.secondary)
      ForEach(model.displays) { d in
        HStack(spacing: 16) {
          Image(systemName: "display").font(.largeTitle).foregroundStyle(.blue)
          VStack(alignment: .leading, spacing: 6) {
            Text(d.name).font(.headline)
            Text(
              "可用範圍 \(Int(d.area.width)) × \(Int(d.area.height)) pt · 起點 (\(Int(d.area.minX)), \(Int(d.area.minY)))"
            )
            .foregroundStyle(.secondary)
          }
          Spacer()
          if model.displays.first?.id == d.id { Text("主螢幕").foregroundStyle(.secondary) }
        }.card()
      }
    }
  }
}

extension View {
  func card() -> some View {
    padding(16).frame(maxWidth: .infinity, alignment: .leading)
      .background(.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 15))
      .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(.primary.opacity(0.08)))
  }
}
