import SwiftUI

struct SwitcherView: View {
  @ObservedObject var model: AppSwitcher
  let size: CGSize
  @Environment(\.accessibilityReduceMotion) private var reduced
  private var motion: Animation? { reduced ? nil : .easeOut(duration: 0.13) }

  var body: some View {
    VStack(spacing: 12) {
      HStack(spacing: 9) {
        Image(systemName: "square.stack.3d.up.fill").foregroundStyle(.teal)
        Text(model.selected?.localizedName ?? "切換視窗").font(.title3.bold()).lineLimit(1)
        if !model.cards.isEmpty {
          Text("\(model.cards.count) 個視窗").font(.caption.monospacedDigit())
            .padding(.vertical, 3).padding(.horizontal, 9).background(.quaternary, in: Capsule())
        }
        Spacer()
        Button {
          model.close()
        } label: {
          Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary)
        }.buttonStyle(.plain).help("取消切換")
      }
      if model.cards.isEmpty {
        VStack(spacing: 8) {
          Image(systemName: "macwindow").font(.title2)
          Text(model.hint).font(.callout)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
          .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 16))
          .foregroundStyle(.secondary)
      } else {
        thumbnails
      }
      Divider()
      icons
      HStack(spacing: 16) {
        Label(model.instruction, systemImage: "keyboard")
        Label(
          model.selection?.window == nil ? "選 App  ·  ↑ 選視窗" : "選視窗  ·  ↓ 回 App",
          systemImage: "arrow.left.arrow.right")
        Spacer()
        Text("Esc 取消")
      }.font(.callout).foregroundStyle(.secondary)
    }.padding(20).frame(width: size.width, height: size.height)
      .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28))
      .background(
        LinearGradient(
          colors: [Color.teal.opacity(0.14), Color.blue.opacity(0.06)],
          startPoint: .topLeading, endPoint: .bottomTrailing),
        in: RoundedRectangle(cornerRadius: 28)
      )
      .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(.primary.opacity(0.13)))
  }

  private var icons: some View {
    ScrollViewReader { proxy in
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 6) {
          ForEach(model.apps, id: \.processIdentifier) { app in
            let active = model.selection?.current == app.processIdentifier
            Button {
              model.chooseApp(app.processIdentifier)
            } label: {
              ZStack {
                RoundedRectangle(cornerRadius: 16).fill(active ? Color.teal.opacity(0.25) : .clear)
                if let icon = app.icon {
                  Image(nsImage: icon).resizable().scaledToFit().padding(active ? 4 : 8)
                } else {
                  Image(systemName: "app").font(.largeTitle)
                }
              }.frame(width: 68, height: 68)
                .overlay(
                  RoundedRectangle(cornerRadius: 16).strokeBorder(
                    active ? Color.teal : .clear, lineWidth: 2)
                )
                .contentShape(Rectangle()).animation(motion, value: active)
            }.buttonStyle(.plain).focusable(false)
              .accessibilityLabel(app.localizedName ?? "App")
              .id(app.processIdentifier)
              .onHover { if $0 { model.hover(app.processIdentifier) } }
          }
        }.frame(minWidth: size.width - 40)
      }.frame(height: 68)
        .onChange(of: model.selection?.current, initial: true) { _, pid in
          if let pid { withAnimation(motion) { proxy.scrollTo(pid, anchor: .center) } }
        }
    }
  }

  private var thumbnails: some View {
    let w = min(250, (size.width - 64) / CGFloat(max(1, min(3, model.cards.count))))
    return ScrollViewReader { proxy in
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 10) {
          ForEach(Array(model.cards.enumerated()), id: \.element.id) { index, card in
            SwitchCard(card: card, index: index, active: model.selection?.window == index) {
              model.accept(card: card)
            }.frame(width: w, height: max(52, size.height - 215)).id(index)
          }
        }.frame(minWidth: size.width - 40)
      }.frame(maxHeight: .infinity)
        .onChange(of: model.selection?.window) { _, index in
          if let index { withAnimation(motion) { proxy.scrollTo(index, anchor: .center) } }
        }
    }
  }
}

private struct SwitchCard: View {
  let card: Thumb
  let index: Int
  let active: Bool
  let action: () -> Void
  @State private var hover = false
  var body: some View {
    Button(action: action) {
      VStack(spacing: 6) {
        ZStack {
          RoundedRectangle(cornerRadius: 11).fill(.black.opacity(0.11))
          WindowPicture(item: card)
        }.clipShape(RoundedRectangle(cornerRadius: 11))
          .overlay(
            RoundedRectangle(cornerRadius: 11).strokeBorder(
              active || hover ? .teal : .primary.opacity(0.10), lineWidth: 2))
        Text(card.title.isEmpty ? "視窗 \(index+1)" : card.title).font(.callout.weight(.medium))
          .lineLimit(1).truncationMode(.middle)
      }.contentShape(Rectangle())
    }.buttonStyle(.plain).focusable(false).onHover { hover = $0 }
  }
}
