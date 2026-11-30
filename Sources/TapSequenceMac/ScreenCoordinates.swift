import AppKit
import CoreGraphics

enum ScreenCoordinates {
  static func quartzRect(from cocoaRect: NSRect) -> CGRect? {
    guard let screen = screenContaining(cocoaRect) else { return nil }
    let displayID = displayID(for: screen)
    let display = CGDisplayBounds(displayID)
    guard screen.frame.width > 0, screen.frame.height > 0 else { return nil }
    let scaleX = display.width / screen.frame.width
    let scaleY = display.height / screen.frame.height
    return CGRect(
      x: display.minX + (cocoaRect.minX - screen.frame.minX) * scaleX,
      y: display.minY + (screen.frame.maxY - cocoaRect.maxY) * scaleY,
      width: cocoaRect.width * scaleX,
      height: cocoaRect.height * scaleY
    )
  }

  static func cocoaRect(from quartzRect: CGRect) -> NSRect? {
    guard let screen = NSScreen.screens.first(where: { screen in
      let display = CGDisplayBounds(displayID(for: screen))
      return display.intersects(quartzRect)
    }) ?? NSScreen.main else { return nil }
    let display = CGDisplayBounds(displayID(for: screen))
    guard display.width > 0, display.height > 0 else { return nil }
    let scaleX = screen.frame.width / display.width
    let scaleY = screen.frame.height / display.height
    return NSRect(
      x: screen.frame.minX + (quartzRect.minX - display.minX) * scaleX,
      y: screen.frame.minY + (display.maxY - quartzRect.maxY) * scaleY,
      width: quartzRect.width * scaleX,
      height: quartzRect.height * scaleY
    )
  }

  static func defaultCalibrationFrame() -> NSRect {
    let screen = NSScreen.main ?? NSScreen.screens[0]
    let visible = screen.visibleFrame.insetBy(dx: 20, dy: 20)
    let width = min(318, visible.width * 0.7)
    let height = min(701, visible.height * 0.86)
    return NSRect(
      x: visible.midX - width / 2,
      y: visible.midY - height / 2,
      width: width,
      height: height
    )
  }

  private static func screenContaining(_ rect: NSRect) -> NSScreen? {
    NSScreen.screens.first(where: { $0.frame.intersects(rect) }) ?? NSScreen.main
  }

  private static func displayID(for screen: NSScreen) -> CGDirectDisplayID {
    screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? CGMainDisplayID()
  }
}
