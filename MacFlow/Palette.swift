import SwiftUI

struct Palette: View {
  let layout: Snap
  let selected: Action?
  var group: Int? = nil
  @Environment(\.accessibilityReduceMotion) private var reduce
  @Environment(\.colorScheme) private var scheme
  private var dark: Bool { scheme == .dark }
  var body: some View {
    let tiles = layout.tiles
    ZStack(alignment: .topLeading) {
      ForEach(tiles.indices, id: \.self) { i in
        let outline = tiles[i].reduce(CGRect.null) { $0.union($1.1) }
        let focused = group == i && selected != nil
        RoundedRectangle(cornerRadius: 10, style: .continuous)
          .fill(focused ? Color.mint.opacity(0.13) : Color.primary.opacity(0.035))
          .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
              .strokeBorder(focused ? Color.mint.opacity(0.82) : .primary.opacity(0.09))
          )
          .frame(width: outline.width + 6, height: outline.height + 6)
          .position(x: outline.midX, y: outline.midY)
        ForEach(tiles[i], id: \.0) { a, r in
          let on = a == selected && (group == nil || group == i)
          RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(
              LinearGradient(
                colors: on
                  ? [
                    Color(red: 0.33, green: 0.97, blue: 0.78),
                    Color(red: 0.02, green: 0.73, blue: 0.90),
                  ]
                  : [
                    Color.primary.opacity(dark ? 0.25 : 0.18),
                    Color.primary.opacity(dark ? 0.15 : 0.09),
                  ],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            .overlay(
              RoundedRectangle(cornerRadius: 5).strokeBorder(.white.opacity(on ? 0.5 : 0.08))
            )
            .frame(width: r.width - 4, height: r.height - 4)
            .shadow(color: .mint.opacity(on ? 0.34 : 0), radius: 5)
            .scaleEffect(on && !reduce ? 1.035 : 1)
            .position(x: r.midX, y: r.midY)
        }
      }
      HStack(spacing: 7) {
        Image(systemName: selected == nil ? "cursorarrow.motionlines" : "rectangle.inset.filled")
          .foregroundStyle(dark ? Color.mint : Color.teal)
        Text(selected.map { "放開以套用 · " + $0.rawValue } ?? "移到色塊選擇布局")
          .font(.system(size: 12, weight: .semibold))
          .contentTransition(.opacity)
        Spacer()
        Text("esc").font(.system(size: 10, weight: .medium, design: .rounded))
          .padding(.horizontal, 5).padding(.vertical, 2).overlay(
            RoundedRectangle(cornerRadius: 4).stroke(.secondary.opacity(0.45)))
        Text("取消").font(.caption).foregroundStyle(.secondary)
      }.padding(.horizontal, 17).frame(width: layout.panel.width)
        .position(x: layout.panel.width / 2, y: 85)
    }
    .frame(width: layout.panel.width, height: layout.panel.height)
    .background(
      LinearGradient(
        colors: [.teal.opacity(0.09), .clear, .blue.opacity(0.10)], startPoint: .leading,
        endPoint: .trailing)
    )
    .background(
      dark ? Color(red: 0.055, green: 0.10, blue: 0.18).opacity(0.89) : .white.opacity(0.84)
    )
    .background(.ultraThinMaterial)
    .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 21, style: .continuous).strokeBorder(.primary.opacity(0.12))
    )
    .animation(reduce ? nil : .easeOut(duration: 0.115), value: selected)
    .animation(reduce ? nil : .easeOut(duration: 0.115), value: group)
  }
}

struct SnapHint: View {
  @Environment(\.colorScheme) var scheme
  var body: some View {
    RoundedRectangle(cornerRadius: 19, style: .continuous)
      .fill(
        LinearGradient(
          colors: [.mint.opacity(0.24), .cyan.opacity(0.14), .blue.opacity(0.18)],
          startPoint: .topLeading, endPoint: .bottomTrailing)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 19, style: .continuous)
          .strokeBorder(
            LinearGradient(
              colors: [.mint, .cyan, .blue], startPoint: .topLeading, endPoint: .bottomTrailing),
            lineWidth: 3)
      )
      .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.42)).padding(3))
      .padding(5)
  }
}
