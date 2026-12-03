import SwiftUI
import TapSequenceCore

struct OverlayMarkerView: View {
  @ObservedObject var model: ControllerModel
  let frameSize: CGSize

  var body: some View {
    ZStack {
      let orderedTargets = SequenceGroupRules.groups(in: model.targets).flatMap(\.targets)
      ForEach(model.targets.filter { $0.action == .swipe }) { target in
        Path { path in
          path.move(to: CGPoint(x: target.x * frameSize.width, y: target.y * frameSize.height))
          path.addLine(to: CGPoint(x: target.endX * frameSize.width, y: target.endY * frameSize.height))
        }
        .stroke(TapPalette.accent.opacity(0.75), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [5, 4]))
        .allowsHitTesting(false)
      }
      ForEach(Array(orderedTargets.enumerated()), id: \.element.id) { index, target in
        OverlayTargetMarker(model: model, target: target, ordinal: index + 1, frameSize: frameSize)
          .position(
            x: target.x * frameSize.width,
            y: target.y * frameSize.height
          )
      }
      ForEach(Array(orderedTargets.enumerated()).filter { $0.element.action == .swipe }, id: \.element.id) { index, target in
        OverlaySwipeDestinationMarker(model: model, target: target, ordinal: index + 1, frameSize: frameSize)
          .position(x: target.endX * frameSize.width, y: target.endY * frameSize.height)
      }
    }
    .frame(width: frameSize.width, height: frameSize.height)
    .background(Color.clear)
    .environment(\.colorScheme, .light)
  }
}

private struct OverlayTargetMarker: View {
  @ObservedObject var model: ControllerModel
  let target: TapTarget
  let ordinal: Int
  let frameSize: CGSize
  @State private var dragOrigin: CGPoint?

  private var active: Bool { model.activeTargetID == target.id }
  private var buttonSize: CGFloat { CGFloat(target.buttonSize) }

  var body: some View {
    ZStack {
      Text("\(ordinal)")
        .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
        .foregroundStyle(TapPalette.markerInk)
        .frame(width: buttonSize, height: buttonSize)
        .background(.white.opacity(0.96), in: Circle())
        .overlay(Circle().strokeBorder(active || model.selectedTargetID == target.id ? TapPalette.accent : Color.white, lineWidth: 2))
        .overlay(alignment: .topTrailing) {
          if active {
            Circle().fill(TapPalette.success).frame(width: 9, height: 9).offset(x: -2, y: 2)
          }
        }
        .scaleEffect(active ? 1.12 : 1)
        .opacity(1 - model.markerTransparency)

      PointerDragHandle(
        onBegin: {
          dragOrigin = CGPoint(x: target.x, y: target.y)
          model.selectTarget(target.id)
        },
        onDrag: { translation in
          guard model.isEditing, !model.isPlaying,
                frameSize.width > 0, frameSize.height > 0,
                let dragOrigin else { return }
          let point = TapSequenceRules.normalizedPoint(
            afterDragFrom: dragOrigin,
            translation: translation,
            within: frameSize
          )
          model.moveTarget(target.id, x: point.x, y: point.y)
        },
        onEnd: {
          dragOrigin = nil
          model.selectTarget(target.id)
        }
      )
      .frame(width: buttonSize, height: buttonSize)
      .accessibilityHidden(true)

    }
      .accessibilityElement()
      .accessibilityLabel("\(target.action == .swipe ? "Swipe" : "Tap") \(ordinal), \(target.intervalMs) milliseconds after action")
      .accessibilityHint(model.isEditing ? "Drag to reposition the start point" : "Target position")
  }
}

private struct OverlaySwipeDestinationMarker: View {
  @ObservedObject var model: ControllerModel
  let target: TapTarget
  let ordinal: Int
  let frameSize: CGSize
  @State private var dragOrigin: CGPoint?

  var body: some View {
    ZStack {
      Circle().fill(TapPalette.accent).opacity(1 - model.markerTransparency)
      Text("B")
        .font(.system(size: 11, weight: .bold, design: .rounded))
        .foregroundStyle(TapPalette.onAccent)
        .opacity(1 - model.markerTransparency)
      PointerDragHandle(
        onBegin: {
          dragOrigin = CGPoint(x: target.endX, y: target.endY)
          model.selectTarget(target.id)
        },
        onDrag: { translation in
          guard model.isEditing, !model.isPlaying,
                frameSize.width > 0, frameSize.height > 0,
                let dragOrigin else { return }
          let point = TapSequenceRules.normalizedPoint(
            afterDragFrom: dragOrigin,
            translation: translation,
            within: frameSize
          )
          model.moveSwipeEnd(target.id, x: point.x, y: point.y)
        },
        onEnd: {
          dragOrigin = nil
          model.selectTarget(target.id)
        }
      )
      .accessibilityHidden(true)
    }
    .frame(width: 34, height: 34)
    .accessibilityElement()
    .accessibilityLabel("Swipe destination for step \(ordinal)")
    .accessibilityHint(model.isEditing ? "Drag to reposition the swipe end point" : "Swipe end point")
  }
}
