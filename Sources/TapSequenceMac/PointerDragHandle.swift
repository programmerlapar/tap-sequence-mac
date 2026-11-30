import AppKit
import SwiftUI

struct PointerDragHandle: NSViewRepresentable {
  let onBegin: () -> Void
  let onDrag: (CGSize) -> Void
  let onEnd: () -> Void

  func makeNSView(context: Context) -> PointerDragTrackingView {
    let view = PointerDragTrackingView()
    view.onBegin = onBegin
    view.onDrag = onDrag
    view.onEnd = onEnd
    return view
  }

  func updateNSView(_ view: PointerDragTrackingView, context: Context) {
    view.onBegin = onBegin
    view.onDrag = onDrag
    view.onEnd = onEnd
  }
}

final class PointerDragTrackingView: NSView {
  var onBegin: (() -> Void)?
  var onDrag: ((CGSize) -> Void)?
  var onEnd: (() -> Void)?

  private var startLocation: NSPoint?

  override var isOpaque: Bool { false }

  override func hitTest(_ point: NSPoint) -> NSView? {
    bounds.contains(point) ? self : nil
  }

  override func mouseDown(with event: NSEvent) {
    startLocation = NSEvent.mouseLocation
    onBegin?()
  }

  override func mouseDragged(with event: NSEvent) {
    guard let startLocation else { return }
    let currentLocation = NSEvent.mouseLocation
    onDrag?(CGSize(
      width: currentLocation.x - startLocation.x,
      height: startLocation.y - currentLocation.y
    ))
  }

  override func mouseUp(with event: NSEvent) {
    startLocation = nil
    onEnd?()
  }
}
