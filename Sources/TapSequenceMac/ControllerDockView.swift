import SwiftUI
import TapSequenceCore

struct ControllerDockView: View {
  @ObservedObject var model: ControllerModel

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 8) {
        Circle()
          .fill(model.isPlaying ? TapPalette.success : (!model.hasMirroringAndSavedAlignment || !model.hasEnabledActions ? TapPalette.warning : TapPalette.accent))
          .frame(width: 8, height: 8)
        Text(headerStatus)
          .font(.system(size: 10, weight: .semibold, design: .rounded))
          .tracking(0.5)
          .foregroundStyle(Color.secondary)
        Spacer(minLength: 4)
        if model.targets.count > 0 {
          Text("\(model.targets.count) targets")
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Color.secondary)
        }
      }

      HStack(spacing: 6) {
        Menu {
          Button("Tap", systemImage: "hand.point.up.left") { model.addTarget(action: .tap) }
          Button("Swipe", systemImage: "arrow.up.right") { model.addTarget(action: .swipe) }
        } label: {
          VStack(spacing: 5) {
            Image(systemName: "plus")
              .font(.system(size: 15, weight: .semibold))
              .foregroundStyle(TapPalette.onAccent)
              .frame(width: TapMetrics.floatingControlSize, height: TapMetrics.floatingControlSize)
              .background(TapPalette.accent, in: Circle())
            Text("Add")
              .font(.system(size: 10, weight: .medium))
              .foregroundStyle(Color.primary)
          }
          .frame(maxWidth: .infinity)
          .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .disabled(model.isPlaying || model.isTestingAction)
        action(title: model.isEditing ? "Phone" : "Edit", symbol: model.isEditing ? "iphone.gen3" : "pencil", tint: model.isEditing ? .secondary : TapPalette.accent) {
          model.toggleEditMode()
        }
        action(title: model.isPlaying ? "Stop" : "Play", symbol: model.isPlaying ? "stop.fill" : "play.fill", tint: model.isPlaying ? .primary : TapPalette.accent) {
          model.togglePlayback()
        }
        action(title: "Exit", symbol: "xmark", tint: .secondary) { model.exitOverlay() }
      }

      HStack(spacing: 8) {
        Text("Button transparency")
          .font(.system(size: 11))
          .foregroundStyle(Color.secondary)
        Slider(value: Binding(
          get: { model.markerTransparency },
          set: { model.setMarkerTransparency($0) }
        ), in: 0...0.9)
        .accessibilityLabel("Button transparency")
        .help("Make the numbered frame markers more see-through")
        Text("\(Int(model.markerTransparency * 100))%")
          .font(TapTypography.measurement)
          .frame(width: 34, alignment: .trailing)
          .accessibilityLabel("\(Int(model.markerTransparency * 100)) percent transparent")
      }

      if model.isSelectingActions {
        VStack(spacing: 5) {
          HStack(spacing: 5) {
            Text("\(model.selectedActionIDs.count) selected")
              .font(.system(size: 10, weight: .semibold))
            Spacer(minLength: 2)
            Button("Clear", systemImage: "xmark.circle") { model.clearActionSelection() }
              .help("Unselect all actions")
            Button("Done", systemImage: "checkmark") { model.finishActionSelection() }
              .help("Finish selecting actions")
          }
          HStack(spacing: 5) {
            selectionButton("Group", symbol: "folder.badge.plus", disabled: model.selectedActionIDs.isEmpty) {
              model.createGroup()
            }
            selectionButton("Ungroup", symbol: "folder", disabled: model.selectedActionIDs.isEmpty) {
              model.ungroupSelectedActions()
            }
            selectionButton(
              model.selectedGroupsAreEnabled ? "Disable" : "Enable",
              symbol: model.selectedGroupsAreEnabled ? "pause.circle" : "play.circle",
              disabled: model.selectedGroupNumbers.isEmpty
            ) {
              model.toggleSelectedGroupsEnabled()
            }
          }
          HStack(spacing: 5) {
            selectionButton("Select all", symbol: "checkmark.circle", disabled: model.targets.isEmpty) {
              model.selectAllActions()
            }
            selectionButton("This group", symbol: "rectangle.stack", disabled: model.selectionAnchorGroupNumber == nil) {
              model.selectAnchorGroupActions()
            }
          }
        }
        .disabled(model.isPlaying || model.isTestingAction)
      }

      if let target = model.selectedTarget {
        HStack(spacing: 7) {
          Text("\(target.action == .swipe ? "S" : "T")\(model.selectedOrdinal ?? 1)")
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .frame(minWidth: 24, alignment: .leading)
          Text("Delay")
            .font(.system(size: 11))
            .foregroundStyle(Color.secondary)
          Spacer(minLength: 2)
          stepperButton("minus", disabled: target.intervalMs <= TapSequenceRules.minimumIntervalMs) {
            model.adjustSelectedInterval(by: -50)
          }
          Text("\(target.intervalMs) ms")
            .font(TapTypography.measurement)
            .frame(minWidth: 63)
          stepperButton("plus", disabled: target.intervalMs >= TapSequenceRules.maximumIntervalMs) {
            model.adjustSelectedInterval(by: 50)
          }
          Button {
            model.testSelectedTargetOnce()
          } label: {
            Image(systemName: "smallcircle.filled.circle")
              .font(.system(size: 13, weight: .medium))
          }
          .buttonStyle(.plain)
          .help(target.action == .swipe ? "Send one test swipe from A to B" : "Send one test tap to this target")
          .disabled(model.isPlaying || model.isTestingAction || !model.hasMirroringAndSavedAlignment || !model.hasClickPermission)
        }
        .padding(.top, 2)

        if target.action == .swipe {
          HStack(spacing: 7) {
            Text("Swipe duration")
              .font(.system(size: 11))
              .foregroundStyle(Color.secondary)
            Spacer(minLength: 2)
            stepperButton("minus", disabled: target.swipeDurationMs <= TapSequenceRules.minimumSwipeDurationMs) {
              model.adjustSelectedSwipeDuration(by: -100)
            }
            Text("\(target.swipeDurationMs) ms")
              .font(TapTypography.measurement)
              .frame(minWidth: 63)
            stepperButton("plus", disabled: target.swipeDurationMs >= TapSequenceRules.maximumSwipeDurationMs) {
              model.adjustSelectedSwipeDuration(by: 100)
            }
          }
        }

        HStack(spacing: 7) {
          Text("Button size")
            .font(.system(size: 11))
            .foregroundStyle(Color.secondary)
          Spacer(minLength: 4)
          stepperButton("minus", disabled: target.buttonSize <= TapSequenceRules.minimumButtonSize) {
            model.adjustSelectedButtonSize(by: -8)
          }
          Text("\(Int(target.buttonSize)) pt")
            .font(TapTypography.measurement)
            .frame(minWidth: 52)
          stepperButton("plus", disabled: target.buttonSize >= TapSequenceRules.maximumButtonSize) {
            model.adjustSelectedButtonSize(by: 8)
          }
        }
      } else {
        Text("Add a target, then drag it over the iPhone screen.")
          .font(.system(size: 11))
          .foregroundStyle(Color.secondary)
          .lineLimit(2)
      }

      if model.undoAvailable {
        HStack {
          Text("Target removed")
            .font(.system(size: 11))
            .foregroundStyle(Color.secondary)
          Spacer()
          Button("Undo") { model.undoRemoveTarget() }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(TapPalette.accent)
        }
      }

      Text(model.statusMessage)
        .font(.system(size: 10, weight: .medium))
        .foregroundStyle(Color.secondary)
        .lineLimit(2)
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(TapMetrics.dockPadding)
    .frame(width: TapMetrics.dockWidth)
    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: TapMetrics.dockCornerRadius, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: TapMetrics.dockCornerRadius, style: .continuous).strokeBorder(Color.white.opacity(Double(0.82)), lineWidth: 1))
    .shadow(color: .black.opacity(0.12), radius: 18, x: 0, y: 7)
    .environment(\.colorScheme, .light)
    .accessibilityElement(children: .contain)
  }

  private func action(title: String, symbol: String, tint: Color, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      VStack(spacing: 5) {
        Image(systemName: symbol)
          .font(.system(size: 15, weight: .semibold))
          .foregroundStyle(tint == TapPalette.accent ? TapPalette.onAccent : tint)
          .frame(width: TapMetrics.floatingControlSize, height: TapMetrics.floatingControlSize)
          .background(tint == TapPalette.accent ? TapPalette.accent : TapPalette.subtleControl, in: Circle())
        Text(title)
          .font(.system(size: 10, weight: .medium))
          .foregroundStyle(Color.primary)
      }
      .frame(maxWidth: .infinity)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(model.isTestingAction || ((title == "Play" || title == "Stop") && (model.targets.isEmpty || !model.hasEnabledActions) && !model.isPlaying))
    .help(title == "Play" ? "Run the action sequence" : title == "Stop" ? "Stop playback" : title == "Phone" ? "Click through the target overlay to use iPhone Mirroring" : title == "Edit" ? "Return to target editing" : title)
  }

  private func selectionButton(
    _ title: String,
    symbol: String,
    disabled: Bool,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      HStack(spacing: 4) {
        Image(systemName: symbol)
        Text(title)
      }
      .font(.system(size: 10, weight: .medium))
      .frame(maxWidth: .infinity, minHeight: 30)
      .contentShape(Rectangle())
    }
    .buttonStyle(TapDockControlButtonStyle())
    .disabled(disabled)
  }

  private var headerStatus: String {
    if model.isPlaying {
      return model.eventDeliveryMode == .processTargeted
        ? "BACKGROUND · \(model.tapCount) ACTIONS"
        : "RUNNING · \(model.tapCount) ACTIONS"
    }
    if !model.hasEnabledActions && !model.targets.isEmpty { return "ALL GROUPS DISABLED" }
    return model.eventDeliveryMode == .processTargeted ? "BACKGROUND · EXPERIMENTAL" : "IPHONE MIRRORING"
  }

  private func stepperButton(_ symbol: String, disabled: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 10, weight: .bold))
        .frame(width: 26, height: 26)
    }
    .buttonStyle(TapDockControlButtonStyle(isCircular: true))
    .disabled(disabled || model.isPlaying)
  }
}

private extension ControllerModel {
  var selectedOrdinal: Int? {
    guard let selectedTargetID else { return nil }
    return SequenceGroupRules.groups(in: targets)
      .flatMap(\.targets)
      .firstIndex(where: { $0.id == selectedTargetID })
      .map { $0 + 1 }
  }
}
