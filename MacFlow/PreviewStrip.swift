import SwiftUI

struct Thumb: Identifiable {
  let id = UUID()
  let title: String
  let frame: CGRect
  let image: CGImage?
  var target: AXUIElement? = nil
  var hidden = false
  var minimized = false
  var cached = false

  var status: String {
    [hidden ? "已隱藏" : nil, minimized ? "已最小化" : nil, cached ? "上次預覽" : nil]
      .compactMap { $0 }.joined(separator: " · ")
  }
}

struct WindowPicture: View {
  let item: Thumb
  var body: some View {
    ZStack(alignment: .topLeading) {
      if let image = item.image {
        Image(decorative: image, scale: 2).resizable().scaledToFit().padding(4)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        Label(
          item.minimized || item.hidden ? "選取後還原" : "無法擷取",
          systemImage: item.minimized || item.hidden ? "macwindow.on.rectangle" : "eye.slash"
        )
        .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      if !item.status.isEmpty {
        Text(item.status).font(.caption2.weight(.semibold)).lineLimit(1)
          .foregroundStyle(.white).padding(.horizontal, 8).padding(.vertical, 4)
          .background(.black.opacity(0.78), in: Capsule()).padding(6)
      }
    }
  }
}

struct PreviewStrip: View {
  let appName: String
  let icon: NSImage?
  let layout: PreviewLayout
  let items: [Thumb]
  let hint: String
  let select: (Thumb) -> Void
  let close: () -> Void
  @State private var hovered: UUID?
  @Environment(\.accessibilityReduceMotion) private var reduced

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 8) {
        if let icon { Image(nsImage: icon).resizable().frame(width: 22, height: 22) }
        Text(appName).font(.headline).lineLimit(1)
        if !items.isEmpty {
          Text("\(items.count)").font(.caption.monospacedDigit()).padding(.horizontal, 7)
            .padding(.vertical, 2).background(.secondary.opacity(0.14), in: Capsule())
        }
        Spacer()
        Button(action: close) {
          Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary)
        }
        .buttonStyle(.plain).help("關閉預覽")
      }.padding(.horizontal, 4)
      if items.isEmpty {
        VStack(spacing: 10) {
          Image(systemName: "macwindow").font(.title).foregroundStyle(.secondary)
          Text(hint).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView(.horizontal) {
          HStack(spacing: 10) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
              let active = hovered == item.id
              Button {
                select(item)
              } label: {
                VStack(alignment: .leading, spacing: 7) {
                  ZStack {
                    RoundedRectangle(cornerRadius: 10).fill(.black.opacity(0.12))
                    WindowPicture(item: item)
                  }.frame(height: layout.cardWidth * 0.60).clipShape(
                    RoundedRectangle(cornerRadius: 10)
                  )
                  .overlay(
                    RoundedRectangle(cornerRadius: 10).strokeBorder(
                      active ? Color.mint : .primary.opacity(0.09), lineWidth: active ? 2 : 1))
                  HStack(spacing: 6) {
                    Text(item.title.isEmpty ? "視窗 \(index+1)" : item.title).lineLimit(1)
                      .truncationMode(.middle)
                    Spacer(minLength: 0)
                    if active { Image(systemName: "arrow.up.right").foregroundStyle(.mint) }
                  }.padding(.horizontal, 4).font(.callout.weight(.medium))
                }.frame(width: layout.cardWidth).contentShape(Rectangle())
              }.buttonStyle(.plain).onHover { on in
                withAnimation(reduced ? nil : .easeOut(duration: 0.12)) {
                  if on { hovered = item.id } else if hovered == item.id { hovered = nil }
                }
              }
            }
          }
        }.scrollIndicators(items.count > layout.columns ? .visible : .hidden)
      }
    }.padding(15).frame(width: layout.frame.width, height: layout.frame.height)
      .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))
      .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.primary.opacity(0.12)))
  }
}
