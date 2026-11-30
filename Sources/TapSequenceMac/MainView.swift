import SwiftUI
import TapSequenceCore

struct MainView: View {
  @ObservedObject var model: ControllerModel

  var body: some View {
    VStack(spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: 22) {
          header
          setupStatus
          targetSection
        }
        .padding(28)
        .frame(maxWidth: 720, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .center)
      }
      if model.isSelectingActions {
        selectionActionBar
      }
      startSection
    }
    .frame(minWidth: 620, minHeight: 560)
    .background(Color(nsColor: .windowBackgroundColor))
    .preferredColorScheme(.light)
  }

  private var header: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("Tap Sequence")
        .font(.system(size: 30, weight: .bold, design: .rounded))
        .tracking(-0.5)
      Text("A floating Mac controller for iPhone Mirroring")
        .font(.system(size: 14))
        .foregroundStyle(.secondary)
    }
  }

  private var setupStatus: some View {
    VStack(spacing: 12) {
      HStack(alignment: .top, spacing: 14) {
        setupCard(
          number: "1",
          title: "Allow click control",
          detail: model.hasClickPermission
            ? "macOS is allowing this app to send clicks."
            : "Enable this signed app in Accessibility. If an older Tap Sequence entry is listed, replace it with this current build.",
          symbol: model.hasClickPermission ? "checkmark.circle.fill" : "hand.point.up.left.fill",
          ready: model.hasClickPermission,
          buttonTitle: model.hasClickPermission ? "Allowed" : model.permissionRequestMade ? "Open System Settings" : "Allow Access",
          buttonAction: model.hasClickPermission ? {} : model.permissionRequestMade ? model.openAccessibilitySettings : model.requestClickPermission,
          buttonDisabled: model.hasClickPermission
        )
        setupCard(
          number: "2",
          title: "Connect iPhone Mirroring",
          detail: model.isReadyToControl
            ? "Manual alignment is saved. Recalibrate if the Mirroring window moves or resizes."
            : (model.isMirroringApplicationRunning
              ? "Align a frame over the mirrored phone. This app does not read or record screen pixels."
              : "Open iPhone Mirroring, connect your iPhone, and keep that window on screen."),
          symbol: model.isReadyToControl ? "checkmark.circle.fill" : "iphone.gen3",
          ready: model.isReadyToControl,
          buttonTitle: model.isReadyToControl
            ? "Recalibrate"
            : model.isMirroringApplicationRunning ? "Align Screen" : "Open iPhone Mirroring",
          buttonAction: model.isMirroringApplicationRunning ? model.startManualCalibration : model.openMirroring,
          buttonDisabled: false
        )
      }

      HStack(spacing: 14) {
        VStack(alignment: .leading, spacing: 4) {
          Text("Playback delivery")
            .font(.system(size: 13, weight: .semibold))
          Text(model.eventDeliveryMode == .foreground
            ? "Foreground uses the visible cursor and requires Mirroring to stay in front."
            : "Background routes events to Mirroring's process. Experimental; Mirroring may ignore them, and cursor behavior is unverified.")
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        Spacer(minLength: 8)
        Picker("Playback delivery", selection: Binding(
          get: { model.eventDeliveryMode },
          set: { model.setEventDeliveryMode($0) }
        )) {
          Text("Foreground").tag(TapEventDeliveryMode.foreground)
          Text("Background · Experimental").tag(TapEventDeliveryMode.processTargeted)
        }
        .pickerStyle(.menu)
        .frame(width: 190)
        .disabled(model.isPlaying)
      }
      .padding(14)
      .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color(nsColor: .separatorColor).opacity(Double(0.35)), lineWidth: 1))
    }
  }

  private func setupCard(
    number: String,
    title: String,
    detail: String,
    symbol: String,
    ready: Bool,
    buttonTitle: String,
    buttonAction: @escaping () -> Void,
    buttonDisabled: Bool? = nil
  ) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 8) {
        Image(systemName: symbol)
          .font(.system(size: 15, weight: .semibold))
          .foregroundStyle(ready ? Color.green : TapPalette.accent)
        Text("STEP \(number)")
          .font(.system(size: 10, weight: .bold, design: .rounded))
          .tracking(0.7)
          .foregroundStyle(.secondary)
      }
      Text(title)
        .font(.system(size: 16, weight: .semibold))
      Text(detail)
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
      Button(buttonTitle, action: buttonAction)
        .buttonStyle(.bordered)
        .tint(ready ? .green : TapPalette.accent)
        .disabled(buttonDisabled ?? ready)
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color(nsColor: .separatorColor).opacity(Double(0.35)), lineWidth: 1))
  }

  private var targetSection: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .firstTextBaseline) {
        VStack(alignment: .leading, spacing: 3) {
          Text("Action sequence")
            .font(.system(size: 18, weight: .semibold))
          Text("Add taps or swipes. Drag each start point, plus swipe destinations, over the mirrored screen.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
        }
        Spacer()
        if !model.isSelectingActions {
          Button("Select") {
            model.beginActionSelection()
          }
          .disabled(model.isPlaying || model.isTestingAction || model.targets.isEmpty)
        }
        Menu {
          Button("Tap", systemImage: "hand.point.up.left") { model.addTarget(action: .tap) }
          Button("Swipe", systemImage: "arrow.up.right") { model.addTarget(action: .swipe) }
        } label: {
          Label("Add Action", systemImage: "plus")
        }
        .buttonStyle(.bordered)
        .tint(TapPalette.accent)
        .disabled(model.isPlaying || model.isTestingAction)
      }
      if model.targets.isEmpty {
        VStack(spacing: 8) {
          Image(systemName: "scope")
            .font(.system(size: 24, weight: .medium))
            .foregroundStyle(TapPalette.accent)
          Text("No targets yet")
            .font(.system(size: 14, weight: .semibold))
          Text("Add a tap or swipe, then drag its markers to the points you want.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
        }
        .frame(height: 170)
        .frame(maxWidth: .infinity)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
      } else {
        VStack(spacing: 10) {
          ForEach(Array(actionGroups.enumerated()), id: \.element.groupNumber) { groupIndex, group in
            let ordinalOffset = actionGroups.prefix(groupIndex).reduce(0) { $0 + $1.targets.count }
            VStack(spacing: 0) {
              HStack {
                Text("Group \(group.groupNumber)")
                  .font(.system(size: 12, weight: .semibold))
                Text(group.isEnabled ? "Enabled" : "Disabled")
                  .font(.system(size: 10, weight: .medium))
                  .foregroundStyle(group.isEnabled ? Color.green : Color.secondary)
                Spacer()
                Button("Select Group") {
                  model.selectAllActions(inGroup: group.groupNumber)
                }
                .help("Select all actions in Group \(group.groupNumber)")
                .disabled(model.isPlaying || model.isTestingAction)
                Button(group.isEnabled ? "Disable" : "Enable") {
                  model.setGroupEnabled(!group.isEnabled, for: [group.groupNumber])
                }
                .disabled(model.isPlaying || model.isTestingAction)
                Stepper(value: Binding(
                  get: { group.repeatCount },
                  set: { model.setGroupRepeatCount($0, for: group.groupNumber) }
                ), in: TapSequenceRules.minimumGroupRepeatCount...TapSequenceRules.maximumGroupRepeatCount) {
                  Text("Repeats \(group.repeatCount)×")
                    .font(.system(size: 11, weight: .medium, design: .rounded).monospacedDigit())
                }
                .accessibilityLabel("Repeat Group \(group.groupNumber) \(group.repeatCount) times")
                .disabled(model.isPlaying || model.isTestingAction)
              }
              .padding(.horizontal, 12)
              .padding(.vertical, 9)
              .background(TapPalette.accent.opacity(0.06))

              ForEach(Array(group.targets.enumerated()), id: \.element.id) { index, target in
                ActionSequenceRow(
                  target: target,
                  ordinal: ordinalOffset + index + 1,
                  isSelecting: model.isSelectingActions,
                  isSelected: model.selectedActionIDs.contains(target.id),
                  groupEnabled: group.isEnabled,
                  interactionDisabled: model.isPlaying || model.isTestingAction,
                  testDisabled: model.controlFrameInQuartz == nil || !model.hasClickPermission || model.isPlaying || model.isTestingAction,
                  onToggleSelection: { model.toggleActionSelection(target.id) },
                  onDelayChange: { model.setActionDelay($0, for: actionIDsForTimingEdit(target.id)) },
                  onDurationChange: { model.setSwipeDuration($0, for: actionIDsForTimingEdit(target.id)) },
                  onTest: {
                    model.selectTarget(target.id)
                    model.testSelectedTargetOnce()
                  },
                  onRemove: {
                    model.selectTarget(target.id)
                    model.removeSelectedTarget()
                  }
                )
                if index < group.targets.count - 1 {
                  Divider().padding(.leading, 56)
                }
              }
            }
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color(nsColor: .separatorColor).opacity(Double(0.35)), lineWidth: 1))
          }
        }
      }
    }
  }

  private var startSection: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Label(model.isReadyToControl ? "Frame aligned · iPhone Mirroring open" : "Waiting for the mirrored iPhone", systemImage: model.isReadyToControl ? "checkmark.circle.fill" : "iphone.gen3")
          .font(.system(size: 12, weight: .medium))
          .foregroundStyle(model.isReadyToControl ? Color.green : Color.secondary)
        Spacer()
        Text(!model.hasClickPermission
          ? "Arrange targets now; click access is needed to test or play"
          : model.eventDeliveryMode == .foreground
            ? "Foreground uses the visible cursor; Mirroring must stay in front"
            : "Background delivery is experimental; test one safe target first")
          .font(.system(size: 11))
          .foregroundStyle(.secondary)
      }
      if !model.isReadyToControl && model.isMirroringApplicationRunning {
        Button("Refresh Connection", systemImage: "arrow.clockwise") {
          model.refreshConnection()
        }
        .buttonStyle(.plain)
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(TapPalette.accent)
      }
      Button {
        model.showOverlay()
      } label: {
        Label(startTitle, systemImage: startSymbol)
          .frame(maxWidth: .infinity)
          .frame(height: 42)
      }
      .buttonStyle(.borderedProminent)
      .tint(TapPalette.accent)
      .disabled(!model.isReadyToControl || model.targets.isEmpty || !model.hasEnabledActions)
      Text(model.statusMessage)
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(.horizontal, 28)
    .padding(.top, 13)
    .padding(.bottom, 18)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(.regularMaterial)
    .overlay(alignment: .top) {
      Rectangle().fill(Color(nsColor: .separatorColor).opacity(Double(0.35))).frame(height: 1)
    }
  }

  private var selectionActionBar: some View {
    VStack(spacing: 6) {
      HStack(spacing: 8) {
        Text("\(model.selectedActionIDs.count) selected")
          .font(.system(size: 12, weight: .semibold))
        Spacer(minLength: 4)
        Button("Group", systemImage: "folder.badge.plus") { model.createGroup() }
          .disabled(model.selectedActionIDs.isEmpty)
        Button("Ungroup", systemImage: "folder") { model.ungroupSelectedActions() }
          .disabled(model.selectedActionIDs.isEmpty)
        Button(
          model.selectedGroupsAreEnabled ? "Disable groups" : "Enable groups",
          systemImage: model.selectedGroupsAreEnabled ? "pause.circle" : "play.circle"
        ) {
          model.toggleSelectedGroupsEnabled()
        }
        .disabled(model.selectedGroupNumbers.isEmpty)
      }
      HStack(spacing: 8) {
        Button("Select All", systemImage: "checkmark.circle") { model.selectAllActions() }
          .disabled(model.targets.isEmpty)
        Button("This Group", systemImage: "rectangle.stack") { model.selectAnchorGroupActions() }
          .disabled(model.selectionAnchorGroupNumber == nil)
        Button("Open Floating Dock", systemImage: "rectangle.inset.filled.and.cursorarrow") {
          model.showOverlay()
        }
        .disabled(!model.isReadyToControl)
        Spacer(minLength: 4)
      }
      HStack(spacing: 8) {
        Spacer(minLength: 4)
        Button("Clear", systemImage: "xmark.circle") { model.clearActionSelection() }
        Button("Done", systemImage: "checkmark") { model.finishActionSelection() }
      }
    }
    .buttonStyle(.bordered)
    .controlSize(.small)
    .disabled(model.isPlaying || model.isTestingAction)
    .padding(.horizontal, 18)
    .padding(.vertical, 9)
    .background(.regularMaterial)
    .overlay(alignment: .top) {
      Rectangle().fill(Color(nsColor: .separatorColor).opacity(Double(0.35))).frame(height: 1)
    }
  }

  private var startTitle: String {
    if !model.isReadyToControl { return model.isMirroringApplicationRunning ? "Align the Mirrored Screen First" : "Connect iPhone Mirroring First" }
    if model.targets.isEmpty { return "Add a Target First" }
    if !model.hasEnabledActions { return "Enable an Action Group First" }
    return model.hasClickPermission ? "Start Floating Controller" : "Open Target Editor"
  }

  private var startSymbol: String {
    !model.isReadyToControl ? "iphone.gen3" : "rectangle.inset.filled.and.cursorarrow"
  }

  private var actionGroups: [SequenceActionGroup] {
    SequenceGroupRules.groups(in: model.targets)
  }

  private func actionIDsForTimingEdit(_ id: UUID) -> Set<UUID> {
    model.selectedActionIDs.contains(id) ? model.selectedActionIDs : [id]
  }
}

private struct ActionSequenceRow: View {
  let target: TapTarget
  let ordinal: Int
  let isSelecting: Bool
  let isSelected: Bool
  let groupEnabled: Bool
  let interactionDisabled: Bool
  let testDisabled: Bool
  let onToggleSelection: () -> Void
  let onDelayChange: (Int) -> Void
  let onDurationChange: (Int) -> Void
  let onTest: () -> Void
  let onRemove: () -> Void

  var body: some View {
    HStack(spacing: 12) {
      if isSelecting {
        Button(action: onToggleSelection) {
          Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(isSelected ? TapPalette.accent : Color.secondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(isSelected ? "Deselect" : "Select") action \(ordinal)")
        .disabled(interactionDisabled)
      }
      Text("\(ordinal)")
        .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
        .foregroundStyle(TapPalette.accent)
        .frame(width: 32, height: 32)
        .background(TapPalette.accent.opacity(0.1), in: Circle())
      VStack(alignment: .leading, spacing: 3) {
        Text("\(target.action == .swipe ? "Swipe" : "Tap") \(ordinal)")
          .font(.system(size: 13, weight: .semibold))
        Text(target.action == .swipe
          ? "A: \(Int(target.x * 100))%, \(Int(target.y * 100))% → B: \(Int(target.endX * 100))%, \(Int(target.endY * 100))%"
          : "X \(Int(target.x * 100))% · Y \(Int(target.y * 100))%")
          .font(.system(size: 11, design: .rounded).monospacedDigit())
          .foregroundStyle(.secondary)
      }
      Spacer(minLength: 4)
      MillisecondsField(
        label: "Delay",
        value: target.intervalMs,
        range: TapSequenceRules.minimumIntervalMs...TapSequenceRules.maximumIntervalMs,
        disabled: interactionDisabled,
        onCommit: onDelayChange
      )
      if target.action == .swipe {
        MillisecondsField(
          label: "Duration",
          value: target.swipeDurationMs,
          range: TapSequenceRules.minimumSwipeDurationMs...TapSequenceRules.maximumSwipeDurationMs,
          disabled: interactionDisabled,
          onCommit: onDurationChange
        )
      }
      Spacer(minLength: 2)
      Button(action: onTest) {
        Image(systemName: "smallcircle.filled.circle")
      }
      .buttonStyle(.plain)
      .help(target.action == .swipe ? "Test one swipe from A to B" : "Test one tap on Target \(ordinal)")
      .disabled(testDisabled)
      Button(role: .destructive, action: onRemove) {
        Image(systemName: "trash")
      }
      .buttonStyle(.plain)
      .help("Remove action \(ordinal)")
      .disabled(interactionDisabled)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
    .opacity(groupEnabled ? 1 : 0.58)
  }
}

private struct MillisecondsField: View {
  let label: String
  let value: Int
  let range: ClosedRange<Int>
  let disabled: Bool
  let onCommit: (Int) -> Void
  @State private var draft: String
  @FocusState private var isFocused: Bool

  init(label: String, value: Int, range: ClosedRange<Int>, disabled: Bool, onCommit: @escaping (Int) -> Void) {
    self.label = label
    self.value = value
    self.range = range
    self.disabled = disabled
    self.onCommit = onCommit
    _draft = State(initialValue: String(value))
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(label)
        .font(.system(size: 10, weight: .medium))
        .foregroundStyle(.secondary)
      HStack(spacing: 4) {
        TextField("", text: $draft)
          .textFieldStyle(.roundedBorder)
          .multilineTextAlignment(.trailing)
          .frame(width: 58)
          .accessibilityLabel("\(label) in milliseconds")
          .focused($isFocused)
          .disabled(disabled)
          .onSubmit(commit)
          .onChange(of: isFocused) { focused in
            if !focused { commit() }
          }
          .onChange(of: value) { updatedValue in
            if !isFocused { draft = String(updatedValue) }
          }
          .onChange(of: disabled) { isDisabled in
            if isDisabled {
              draft = String(value)
              isFocused = false
            }
          }
        Text("ms")
          .font(.system(size: 10, weight: .medium, design: .rounded).monospacedDigit())
          .foregroundStyle(.secondary)
      }
    }
  }

  private func commit() {
    guard !disabled else {
      draft = String(value)
      return
    }
    let normalized = TapSequenceRules.normalizedMillisecondsInput(draft, fallback: value, within: range)
    draft = String(normalized)
    onCommit(normalized)
  }
}
