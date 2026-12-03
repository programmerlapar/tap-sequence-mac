import AppKit
import SwiftUI
import TapSequenceCore

@MainActor
final class FloatingOverlayController {
  static let shared = FloatingOverlayController()

  private var dockPanel: NSPanel?
  private var markerPanel: NSPanel?
  private var calibrationPanel: NSPanel?
  private var markerSize: CGSize?
  private var calibrationMoveOrigin: NSRect?
  private var calibrationResizeOrigin: NSRect?
  private weak var model: ControllerModel?

  private init() {}

  func show(model: ControllerModel) {
    guard let frame = model.controlFrameInCocoa,
          frame.width > 0, frame.height > 0 else { return }
    self.model = model

    if dockPanel == nil {
      let panel = makePanel(size: NSSize(width: 286, height: 256))
      let hostingView = NSHostingView(rootView: ControllerDockView(model: model))
      hostingView.sizingOptions = []
      panel.contentView = hostingView
      panel.isMovableByWindowBackground = true
      panel.becomesKeyOnlyIfNeeded = true
      panel.setFrame(dockFrame(near: frame, size: panel.frame.size), display: false)
      dockPanel = panel
    }
    if markerPanel == nil {
      let panel = makePanel(size: frame.size)
      panel.contentView = NSHostingView(rootView: OverlayMarkerView(model: model, frameSize: frame.size))
      markerPanel = panel
      markerSize = frame.size
    }
    update(model: model)
  }

  func update(model: ControllerModel) {
    guard model.isOverlayVisible,
          let frame = model.controlFrameInCocoa,
          frame.width > 0, frame.height > 0,
          let markerPanel, let dockPanel else { return }
    self.model = model

    resizeDockIfNeeded(dockPanel, isSelectingActions: model.isSelectingActions)
    markerPanel.setFrame(frame, display: true, animate: false)
    markerPanel.ignoresMouseEvents = TapSequenceRules.markerOverlayPassesThrough(
      isEditing: model.isEditing,
      isPlaying: model.isPlaying,
      hasTargets: !model.targets.isEmpty
    )
    if markerSize != frame.size, let host = markerPanel.contentView as? NSHostingView<OverlayMarkerView> {
      host.rootView = OverlayMarkerView(model: model, frameSize: frame.size)
      markerSize = frame.size
    }
    markerPanel.orderFrontRegardless()
    dockPanel.orderFrontRegardless()
  }

  private func resizeDockIfNeeded(_ panel: NSPanel, isSelectingActions: Bool) {
    let visibleFrame = NSScreen.screens.first(where: { $0.frame.intersects(panel.frame) })?.visibleFrame ?? NSScreen.main?.visibleFrame
    let height = isSelectingActions
      ? min(410, max(256, (visibleFrame?.height ?? 426) - 16))
      : 256
    guard panel.frame.height != height else { return }
    let frame = panel.frame
    var resizedFrame = DockFrameRules.resizedFrame(frame, toHeight: height)
    if let visibleFrame {
      resizedFrame.origin.y = min(
        max(visibleFrame.minY + 8, resizedFrame.minY),
        visibleFrame.maxY - height - 8
      )
    }
    panel.setFrame(resizedFrame, display: true, animate: true)
  }

  func showCalibration(model: ControllerModel, initialFrame: NSRect) {
    self.model = model
    if calibrationPanel == nil {
      let panel = makePanel(size: initialFrame.size, resizable: true)
      panel.contentView = NSHostingView(rootView: CalibrationFrameView(
        onMove: { [weak self] delta in self?.moveCalibrationPanel(by: delta) },
        onResize: { [weak self] size in self?.resizeCalibrationPanel(by: size) },
        onCancel: { [weak self] in self?.model?.cancelManualCalibration() },
        onUseFrame: { [weak self] in self?.finishCalibration() }
      ))
      calibrationPanel = panel
    }
    calibrationPanel?.setFrame(initialFrame, display: true, animate: false)
    calibrationPanel?.ignoresMouseEvents = false
    calibrationPanel?.orderFrontRegardless()
  }

  func moveCalibrationPanel(by delta: CGSize?) {
    guard let panel = calibrationPanel else { return }
    guard let delta else { calibrationMoveOrigin = nil; return }
    if calibrationMoveOrigin == nil { calibrationMoveOrigin = panel.frame }
    guard let origin = calibrationMoveOrigin else { return }
    panel.setFrameOrigin(NSPoint(x: origin.minX + delta.width, y: origin.minY - delta.height))
  }

  func resizeCalibrationPanel(by translation: CGSize?) {
    guard let panel = calibrationPanel else { return }
    guard let translation else { calibrationResizeOrigin = nil; return }
    if calibrationResizeOrigin == nil { calibrationResizeOrigin = panel.frame }
    guard let origin = calibrationResizeOrigin else { return }
    panel.setFrame(CalibrationFrameRules.resizedFrame(origin, by: translation), display: true, animate: false)
  }

  func hideCalibration() {
    calibrationPanel?.orderOut(nil)
    calibrationMoveOrigin = nil
    calibrationResizeOrigin = nil
  }

  func hide() {
    dockPanel?.orderOut(nil)
    markerPanel?.orderOut(nil)
  }

  private func finishCalibration() {
    guard let panel = calibrationPanel else { return }
    model?.finishManualCalibration(cocoaFrame: panel.frame)
  }

  private func makePanel(size: NSSize, resizable: Bool = false) -> NSPanel {
    var styleMask: NSWindow.StyleMask = [.borderless, .nonactivatingPanel]
    if resizable { styleMask.insert(.resizable) }
    let panel = NSPanel(
      contentRect: NSRect(origin: .zero, size: size),
      styleMask: styleMask,
      backing: .buffered,
      defer: false
    )
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.level = .floating
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    return panel
  }

  private func dockFrame(near mirror: NSRect, size: NSSize) -> NSRect {
    let screen = NSScreen.screens.first(where: { $0.frame.intersects(mirror) }) ?? NSScreen.main ?? NSScreen.screens[0]
    let gap: CGFloat = 10
    let inset: CGFloat = 10
    let left = mirror.minX - size.width - gap
    let right = mirror.maxX + gap
    let x: CGFloat
    if left >= screen.frame.minX + inset {
      x = left
    } else if right + size.width <= screen.frame.maxX - inset {
      x = right
    } else {
      x = min(max(screen.frame.minX + inset, mirror.minX), screen.frame.maxX - size.width - inset)
    }
    let y = min(max(screen.frame.minY + inset, mirror.midY - size.height / 2), screen.frame.maxY - size.height - inset)
    return NSRect(x: x, y: y, width: size.width, height: size.height)
  }
}

private struct CalibrationFrameView: View {
  let onMove: (CGSize?) -> Void
  let onResize: (CGSize?) -> Void
  let onCancel: () -> Void
  let onUseFrame: () -> Void
  var body: some View {
    GeometryReader { geometry in
      ZStack {
        Rectangle().fill(Color.white.opacity(0.025))
        Rectangle().strokeBorder(TapPalette.accent, style: StrokeStyle(lineWidth: 2, dash: [9, 6]))
        VStack(spacing: 0) {
          HStack(spacing: 8) {
            Image(systemName: "viewfinder").foregroundStyle(TapPalette.accent)
            Text("ALIGN WITH IPHONE SCREEN")
              .font(.system(size: 10, weight: .bold, design: .rounded))
              .tracking(0.5)
              .overlay {
                PointerDragHandle(
                  onBegin: { onMove(.zero) },
                  onDrag: { onMove($0) },
                  onEnd: { onMove(nil) }
                )
                .accessibilityHidden(true)
              }
            Spacer(minLength: 8)
            Button("Cancel", action: onCancel).buttonStyle(.plain)
            Button("Use Frame", action: onUseFrame)
              .buttonStyle(.borderedProminent)
              .tint(TapPalette.accent)
          }
          .padding(.horizontal, 11)
          .padding(.vertical, 9)
          .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
          Spacer()
          HStack {
            Text("Drag this outline to match the phone. Resize from its corner.")
              .font(.system(size: 10, weight: .medium))
              .padding(.horizontal, 9)
              .padding(.vertical, 6)
              .background(.regularMaterial, in: Capsule())
            Spacer()
            Image(systemName: "arrow.down.right.and.arrow.up.left")
              .font(.system(size: 10, weight: .bold))
              .foregroundStyle(TapPalette.onAccent)
              .frame(width: 25, height: 25)
              .background(TapPalette.accent, in: Circle())
              .overlay {
                PointerDragHandle(
                  onBegin: { onResize(.zero) },
                  onDrag: { onResize($0) },
                  onEnd: { onResize(nil) }
                )
                .accessibilityHidden(true)
              }
          }
        }
        .padding(7)
      }
      .frame(width: geometry.size.width, height: geometry.size.height)
    }
    .environment(\.colorScheme, .light)
  }

}
