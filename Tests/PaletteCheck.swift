import AppKit
import SwiftUI

@main
struct PaletteCheck {
  @MainActor static func main() throws {
    _ = NSApplication.shared
    let area = CGRect(x: 0, y: 30, width: 1920, height: 1050)
    let screen = Display(id:"fixture",name:"Test",area:area,bounds:area)
    let snap = Snap(screen:screen)
    var count = 0
    for theme in [ColorScheme.light, .dark] {
      for (index,group) in snap.tiles.enumerated() {
        for (action,hit) in group {
          let point = CGPoint(x:snap.panel.minX+hit.midX,y:snap.panel.minY+hit.midY)
          precondition(snap.choice(point) == action && snap.group(point) == index)
          let view = Palette(layout:snap,selected:action,group:index).environment(\.colorScheme,theme)
          let renderer = ImageRenderer(content:view)
          renderer.scale = 2
          guard let pixels = renderer.cgImage else { fatalError("render failed") }
          let rep = NSBitmapImageRep(cgImage:pixels)
          precondition(rep.pixelsWide == 1308 && rep.pixelsHigh == 212)
          for (i,tiles) in snap.tiles.enumerated() {
            for (a,r) in tiles {
              let rgb = rep.colorAt(x:Int(r.midX*2),y:Int(r.midY*2))!.usingColorSpace(.sRGB)!
              let highlighted = rgb.greenComponent-rgb.redComponent > 0.30
              precondition(highlighted == (i == index && a == action), "Unexpected highlight \(a) when selecting \(action)")
              count += 1
            }
          }
          if action == .wideL || action == .first {
            let file = URL(fileURLWithPath:"build/test-ui/palette-\(theme)-\(index)-\(action.id).png")
            try rep.representation(using:.png,properties:[:])!.write(to:file)
          }
        }
      }
    }
    print("PASS \(count) palette color checks")
    for n in [0,1,3,6] {
      let layout = PreviewLayout(area:area,anchor:nil,count:n)
      let cards = (0..<n).map { i in
        Thumb(title:"測試視窗 \(i+1)",frame:area,image:nil)
      }
      let strip = PreviewStrip(appName:"測試用面板",icon:nil,layout:layout,items:cards,
                               hint:"沒有可預覽的視窗",select:{_ in},close:{})
      let host = NSHostingView(rootView:strip)
      host.frame = CGRect(origin:.zero,size:layout.frame.size)
      host.layoutSubtreeIfNeeded()
      let rep = host.bitmapImageRepForCachingDisplay(in:host.bounds)!
      host.cacheDisplay(in:host.bounds,to:rep)
      precondition(host.bounds.size == layout.frame.size)
      try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"build/test-ui/empty-preview-\(n).png"))
    }
    print("PASS preview panel sizing for 0, 1, 3 and 6 unavailable images")
  }
}
