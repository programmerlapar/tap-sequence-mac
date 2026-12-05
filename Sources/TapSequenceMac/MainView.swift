import SwiftUI
import TapSequenceCore

struct MainView: View {
  @ObservedObject var model: ControllerModel
  @State private var isAdvancedPlaybackExpanded = false

  var body: some View {
    VStack(spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: TapMetrics.sectionSpacing) {
          header
          setupStatus
          targetSection
        }
        .padding(TapMetrics.largeSpacing + TapMetrics.mediumSpacing)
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
        .font(TapTypography.display)
        .tracking(-0.5)
      Text("A floating Mac controller for iPhone Mirroring")
        .font(TapTypography.body)
        .foregroundStyle(.secondary)
    }
  }

  private var setupStatus: some View {
    VStack(spacing: 12) {
      HStack(alignment: .top, spacing: 14) {
        setupCard(
          title: "iPhone Mirroring & alignment",
          detail: model.hasMirroringAndSavedAlignment
            ? "iPhone Mirroring is open and the frame is saved. Confirm your iPhone is connected in Mirroring before testing or playback; Tap Sequence cannot verify that connection. Recalibrate if the window moves or resizes."
            : model.isMirroringApplicationRunning
              ? "Align the frame to the phone display. This app cannot confirm the phone connection or read screen pixels."
              : "Open iPhone Mirroring, connect your iPhone, then align the frame. Tap Sequence cannot verify the phone connection.",
          symbol: model.hasMirroringAndSavedAlignment ? "checkmark.circle.fill" : "iphone.gen3",
          ready: model.hasMirroringAndSavedAlignment,
          buttonTitle: model.hasMirroringAndSavedAlignment ? "Recalibrate" : model.isMirroringApplicationRunning ? "Align Screen" : "Open iPhone Mirroring",
          buttonAction: model.isMirroringApplicationRunning ? model.startManualCalibration : model.openMirroring,
          buttonDisabled: false
        )
        setupCard(
          title: "Click access",
          detail: model.hasClickPermission
            ? "Enabled. You can test targets and play your sequence."
            : model.permissionRequestMade
              ? "Needed to test or play. Enable this app in System Settings → Privacy & Security → Accessibility; you can build your sequence first."
              : "Needed only to test targets or play. Add and position your actions first if you prefer.",
          symbol: model.hasClickPermission ? "checkmark.circle.fill" : "hand.point.up.left.fill",
          ready: model.hasClickPermission,
          buttonTitle: model.hasClickPermission ? "Allowed" : model.permissionRequestMade ? "Open System Settings" : "Allow Access",
          buttonAction: model.hasClickPermission ? {} : model.permissionRequestMade ? model.openAccessibilitySettings : model.requestClickPermission,
          buttonDisabled: model.hasClickPermission
        )
      }

      DisclosureGroup(isExpanded: $isAdvancedPlaybackExpanded) {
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
        .padding(.top, 10)
      } label: {
        HStack {
          Text("Advanced playback")
          Spacer()
          Text(model.eventDeliveryMode == .foreground ? "Foreground · Recommended" : "Background · Experimental")
            .font(TapTypography.compact)
            .foregroundStyle(.secondary)
        }
      }
      .padding(TapMetrics.cardPadding)
      .tapSurface(cornerRadius: TapMetrics.compactCardCornerRadius)
    }
  }

  private func setupCard(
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
          .foregroundStyle(ready ? TapPalette.success : TapPalette.accent)
        Text(title)
          .font(TapTypography.cardTitle)
      }
      Text(detail)
        .font(TapTypography.detail)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
      Button(buttonTitle, action: buttonAction)
        .buttonStyle(.bordered)
        .tint(ready ? TapPalette.success : TapPalette.accent)
        .disabled(buttonDisabled ?? ready)
    }
    .padding(TapMetrics.cardPadding)
    .frame(maxWidth: .infinity, alignment: .leading)
    .tapSurface()
  }

  private var targetSection: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .firstTextBaseline) {
        VStack(alignment: .leading, spacing: 3) {
          Text("Action sequence")
            .font(TapTypography.sectionTitle)
          Text("Add taps or swipes and set their order. Drag points over the mirrored screen, or use each action’s menu for keyboard-accessible controls.")
            .font(TapTypography.detail)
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
            .font(TapTypography.detail)
            .foregroundStyle(.secondary)
        }
        .padding(TapMetrics.cardPadding)
        .frame(height: 170)
        .frame(maxWidth: .infinity)
        .tapSurface()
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
                  .foregroundStyle(group.isEnabled ? TapPalette.success : Color.secondary)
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
              .background(TapPalette.selectedSurface)

              ForEach(Array(group.targets.enumerated()), id: \.element.id) { index, target in
                ActionSequenceRow(
                  target: target,
                  ordinal: ordinalOffset + index + 1,
                  isSelecting: model.isSelectingActions,
                  isSelected: model.selectedActionIDs.contains(target.id),
                  groupEnabled: group.isEnabled,
                  interactionDisabled: model.isPlaying || model.isTestingAction,
                  canMoveUp: index > 0,
                  canMoveDown: index < group.targets.count - 1,
                  testDisabled: model.controlFrameInQuartz == nil || !model.hasClickPermission || model.isPlaying || model.isTestingAction,
                  onToggleSelection: { model.toggleActionSelection(target.id) },
                  onDelayChange: { model.setActionDelay($0, for: actionIDsForTimingEdit(target.id)) },
                  onDurationChange: { model.setSwipeDuration($0, for: actionIDsForTimingEdit(target.id)) },
                  onTest: {
                    model.selectTarget(target.id)
                    model.testSelectedTargetOnce()
                  },
                  onMoveUp: { model.moveAction(target.id, by: -1) },
                  onMoveDown: { model.moveAction(target.id, by: 1) },
                  onNudgeStart: { horizontal, vertical in
                    model.nudgeTarget(target.id, horizontalSteps: horizontal, verticalSteps: vertical)
                  },
                  onNudgeDestination: { horizontal, vertical in
                    model.nudgeSwipeDestination(target.id, horizontalSteps: horizontal, verticalSteps: vertical)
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
            .tapSurface(cornerRadius: TapMetrics.compactCardCornerRadius)
          }
        }
      }
    }
  }

  private var startSection: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Label(model.hasMirroringAndSavedAlignment ? "Frame aligned · iPhone Mirroring open" : "Waiting for iPhone Mirroring alignment", systemImage: model.hasMirroringAndSavedAlignment ? "checkmark.circle.fill" : "iphone.gen3")
          .font(.system(size: 12, weight: .medium))
          .foregroundStyle(model.hasMirroringAndSavedAlignment ? TapPalette.success : Color.secondary)
        Spacer()
        Text(!model.hasClickPermission
          ? "Arrange targets now; click access is needed to test or play"
          : model.eventDeliveryMode == .foreground
            ? "Foreground uses the visible cursor; Mirroring must stay in front"
            : "Background delivery is experimental; test one safe target first")
          .font(.system(size: 11))
          .foregroundStyle(.secondary)
      }
      if !model.hasMirroringAndSavedAlignment && model.isMirroringApplicationRunning {
        Button("Refresh Alignment Status", systemImage: "arrow.clockwise") {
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
          .frame(height: TapMetrics.primaryButtonHeight)
      }
      .buttonStyle(.borderedProminent)
      .tint(TapPalette.accent)
      .disabled(!model.hasMirroringAndSavedAlignment || model.targets.isEmpty || !model.hasEnabledActions)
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
      Rectangle().fill(TapPalette.border).frame(height: 1)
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
        .disabled(!model.hasMirroringAndSavedAlignment)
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
      Rectangle().fill(TapPalette.border).frame(height: 1)
    }
  }

  private var startTitle: String {
    if !model.hasMirroringAndSavedAlignment { return model.isMirroringApplicationRunning ? "Align the Mirrored Screen First" : "Open iPhone Mirroring First" }
    if model.targets.isEmpty { return "Add a Target First" }
    if !model.hasEnabledActions { return "Enable an Action Group First" }
    return model.hasClickPermission ? "Start Floating Controller" : "Open Target Editor"
  }

  private var startSymbol: String {
    !model.hasMirroringAndSavedAlignment ? "iphone.gen3" : "rectangle.inset.filled.and.cursorarrow"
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
  let canMoveUp: Bool
  let canMoveDown: Bool
  let testDisabled: Bool
  let onToggleSelection: () -> Void
  let onDelayChange: (Int) -> Void
  let onDurationChange: (Int) -> Void
  let onTest: () -> Void
  let onMoveUp: () -> Void
  let onMoveDown: () -> Void
  let onNudgeStart: (Int, Int) -> Void
  let onNudgeDestination: (Int, Int) -> Void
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
      Menu {
        Section("Reorder") {
          Button("Move Up in Group", systemImage: "arrow.up", action: onMoveUp)
            .disabled(!canMoveUp)
          Button("Move Down in Group", systemImage: "arrow.down", action: onMoveDown)
            .disabled(!canMoveDown)
        }
        Section("Start Point · 1% steps") {
          Button("Move Start Up", systemImage: "arrow.up") { onNudgeStart(0, -1) }
          Button("Move Start Down", systemImage: "arrow.down") { onNudgeStart(0, 1) }
          Button("Move Start Left", systemImage: "arrow.left") { onNudgeStart(-1, 0) }
          Button("Move Start Right", systemImage: "arrow.right") { onNudgeStart(1, 0) }
        }
        if target.action == .swipe {
          Section("Swipe Destination · 1% steps") {
            Button("Move Destination Up", systemImage: "arrow.up") { onNudgeDestination(0, -1) }
            Button("Move Destination Down", systemImage: "arrow.down") { onNudgeDestination(0, 1) }
            Button("Move Destination Left", systemImage: "arrow.left") { onNudgeDestination(-1, 0) }
            Button("Move Destination Right", systemImage: "arrow.right") { onNudgeDestination(1, 0) }
          }
        }
      } label: {
        Image(systemName: "ellipsis")
      }
      .buttonStyle(.plain)
      .accessibilityLabel("More options for action \(ordinal)")
      .help("Reorder this action or adjust its position by 1% of the screen")
      .disabled(interactionDisabled)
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
