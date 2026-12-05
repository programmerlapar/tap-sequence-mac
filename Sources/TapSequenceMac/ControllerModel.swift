import AppKit
import ApplicationServices
import Combine
import CoreGraphics
import Foundation
import TapSequenceCore

private struct SavedScreenFrame: Codable {
  let x: Double
  let y: Double
  let width: Double
  let height: Double

  init(_ rect: CGRect) {
    x = rect.minX
    y = rect.minY
    width = rect.width
    height = rect.height
  }

  var rect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
}

@MainActor
final class ControllerModel: ObservableObject {
  static let targetListKey = "tapSequence.targets.v1"
  static let manualFrameKey = "tapSequence.manualMirrorFrame.v1"
  static let eventDeliveryModeKey = "tapSequence.eventDeliveryMode.v1"
  static let markerTransparencyKey = "tapSequence.markerTransparency.v1"

  @Published private(set) var targets: [TapTarget]
  @Published private(set) var selectedTargetID: UUID?
  @Published private(set) var isSelectingActions = false
  @Published private(set) var selectedActionIDs: Set<UUID> = []
  @Published private(set) var manualScreenFrame: CGRect?
  @Published private(set) var isCalibrating = false
  @Published private(set) var hasClickPermission = CGPreflightPostEventAccess()
  @Published private(set) var permissionRequestMade = false
  @Published private(set) var isOverlayVisible = false
  @Published private(set) var isEditing = true
  @Published private(set) var isPlaying = false
  @Published private(set) var isTestingAction = false
  @Published private(set) var eventDeliveryMode: TapEventDeliveryMode = .foreground
  @Published private(set) var markerTransparency = 0.0
  @Published private(set) var activeTargetID: UUID?
  @Published private(set) var tapCount = 0
  @Published private(set) var statusMessage = "Open iPhone Mirroring to connect your iPhone."
  @Published private(set) var undoAvailable = false

  private var cursor = TapSequenceCursor()
  private var playbackID = UUID()
  private var pendingWork: DispatchWorkItem?
  private var pendingMouseUp: CGEvent?
  private var swipeInProgress = false
  private var currentSwipePoint: CGPoint?
  private var removedTarget: (target: TapTarget, index: Int)?
  private var refreshTimer: Timer?
  private var workspaceObserver: NSObjectProtocol?

  var selectedTarget: TapTarget? {
    targets.first { $0.id == selectedTargetID }
  }

  var selectedGroupNumbers: Set<Int> {
    Set(targets.filter { selectedActionIDs.contains($0.id) }.map(\.groupNumber))
  }

  var selectionAnchorGroupNumber: Int? {
    targets.first(where: { selectedActionIDs.contains($0.id) })?.groupNumber
  }

  var selectedGroupsAreEnabled: Bool {
    let groups = SequenceGroupRules.groups(in: targets).filter { selectedGroupNumbers.contains($0.groupNumber) }
    return !groups.isEmpty && groups.contains(where: \.isEnabled)
  }

  var hasEnabledActions: Bool {
    SequenceGroupRules.groups(in: targets).contains(where: \.isEnabled)
  }

  var controlFrameInQuartz: CGRect? {
    manualScreenFrame
  }

  var controlFrameInCocoa: NSRect? {
    guard let manualScreenFrame else { return nil }
    return ScreenCoordinates.cocoaRect(from: manualScreenFrame)
  }

  var hasMirroringAndSavedAlignment: Bool {
    MirroringApp.isRunning && controlFrameInQuartz != nil
  }

  var mirrorStatus: String {
    if manualScreenFrame != nil && MirroringApp.isRunning { return "Manual screen alignment saved" }
    if MirroringApp.isRunning { return "Align the iPhone Mirroring screen" }
    return "iPhone Mirroring is not open"
  }

  var needsManualCalibration: Bool {
    manualScreenFrame == nil && MirroringApp.isRunning
  }

  var initialCalibrationFrame: NSRect {
    manualScreenFrame.flatMap(ScreenCoordinates.cocoaRect(from:)) ?? ScreenCoordinates.defaultCalibrationFrame()
  }

  var isMirroringApplicationRunning: Bool {
    MirroringApp.isRunning
  }

  init() {
    if let saved = UserDefaults.standard.data(forKey: Self.targetListKey),
       let decoded = try? JSONDecoder().decode([TapTarget].self, from: saved) {
      targets = decoded
      selectedTargetID = decoded.first?.id
    } else {
      targets = []
      selectedTargetID = nil
    }
    if let saved = UserDefaults.standard.data(forKey: Self.manualFrameKey),
       let decoded = try? JSONDecoder().decode(SavedScreenFrame.self, from: saved) {
      manualScreenFrame = decoded.rect
    } else {
      manualScreenFrame = nil
    }
    if let savedMode = UserDefaults.standard.string(forKey: Self.eventDeliveryModeKey),
       let decodedMode = TapEventDeliveryMode(rawValue: savedMode) {
      eventDeliveryMode = decodedMode
    }
    markerTransparency = min(0.9, max(0, UserDefaults.standard.double(forKey: Self.markerTransparencyKey)))

    refreshConnectionState()
    refreshTimer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.refreshConnectionState() }
    }
    workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didActivateApplicationNotification,
      object: nil,
      queue: .main
    ) { [weak self] notification in
      let activeBundleID = (notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
      Task { @MainActor [weak self, activeBundleID] in
        guard let self else { return }
        if self.isTestingAction,
           self.eventDeliveryMode.requiresMirroringToBeFrontmost,
           activeBundleID != MirroringApp.bundleIdentifier {
          self.pendingWork?.cancel()
          self.releaseSwipeIfNeeded(deliveryMode: self.eventDeliveryMode)
          self.isTestingAction = false
          self.statusMessage = "Test swipe stopped because iPhone Mirroring is no longer active. Your actions are saved."
          return
        }
        guard self.isPlaying else { return }
        if self.eventDeliveryMode.requiresMirroringToBeFrontmost,
           activeBundleID != MirroringApp.bundleIdentifier {
          self.stopPlayback(message: "Playback stopped because iPhone Mirroring is no longer active. Your targets are saved.")
        }
      }
    }
  }

  func requestClickPermission() {
    hasClickPermission = CGPreflightPostEventAccess()
    guard !hasClickPermission else { return }

    permissionRequestMade = true
    _ = CGRequestPostEventAccess()
    hasClickPermission = CGPreflightPostEventAccess()
    statusMessage = hasClickPermission
      ? "Click access is ready. Connect iPhone Mirroring to start."
      : "Allow Tap Sequence in System Settings → Privacy & Security → Accessibility, then return. Your targets stay saved."
  }

  func openAccessibilitySettings() {
    guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
    NSWorkspace.shared.open(url)
  }

  func setEventDeliveryMode(_ mode: TapEventDeliveryMode) {
    guard !isPlaying else { return }
    eventDeliveryMode = mode
    UserDefaults.standard.set(mode.rawValue, forKey: Self.eventDeliveryModeKey)
    statusMessage = mode == .foreground
      ? "Foreground mode activates iPhone Mirroring and uses the visible cursor."
      : "Background mode is experimental. Mirroring may ignore events when it is not frontmost."
  }

  func setMarkerTransparency(_ transparency: Double) {
    markerTransparency = min(0.9, max(0, transparency))
    UserDefaults.standard.set(markerTransparency, forKey: Self.markerTransparencyKey)
    refreshOverlay()
  }

  func openMirroring() {
    MirroringApp.open()
    statusMessage = "Connect your iPhone in iPhone Mirroring. Keep the phone locked while the controller is active."
    refreshConnectionState()
  }

  func refreshConnection() {
    refreshConnectionState()
    statusMessage = hasMirroringAndSavedAlignment
      ? "iPhone Mirroring is open and the frame is saved. Confirm your iPhone is connected in Mirroring before playback."
      : needsManualCalibration
        ? "Align the frame to the visible phone screen, then choose Use Frame."
        : "Open iPhone Mirroring and connect your iPhone."
  }

  func startManualCalibration() {
    guard MirroringApp.isRunning else {
      openMirroring()
      statusMessage = "Open iPhone Mirroring, connect your phone, then align the screen frame."
      return
    }
    isCalibrating = true
    statusMessage = "Align the outline to the phone display. No screen image is captured."
    MirroringApp.activate()
    FloatingOverlayController.shared.showCalibration(model: self, initialFrame: initialCalibrationFrame)
  }

  func finishManualCalibration(cocoaFrame: NSRect) {
    guard let frame = ScreenCoordinates.quartzRect(from: cocoaFrame),
          frame.width >= 220, frame.height >= 300 else {
      statusMessage = "The aligned area is too small. Resize it to cover the mirrored phone screen."
      return
    }
    manualScreenFrame = frame
    let saved = SavedScreenFrame(frame)
    if let data = try? JSONEncoder().encode(saved) {
      UserDefaults.standard.set(data, forKey: Self.manualFrameKey)
    }
    isCalibrating = false
    FloatingOverlayController.shared.hideCalibration()
    statusMessage = "Screen area saved. Foreground playback requires Mirroring in front; background delivery is experimental."
  }

  func cancelManualCalibration() {
    isCalibrating = false
    FloatingOverlayController.shared.hideCalibration()
    statusMessage = "Screen alignment canceled. Your saved targets are unchanged."
  }

  func resizeCalibrationPanel(by translation: CGSize?) {
    FloatingOverlayController.shared.resizeCalibrationPanel(by: translation)
  }

  func showOverlay() {
    refreshConnectionState()
    guard MirroringApp.isRunning else {
      openMirroring()
      statusMessage = "Connect your iPhone in iPhone Mirroring, then open the target editor again."
      return
    }
    guard controlFrameInCocoa != nil else {
      startManualCalibration()
      return
    }

    isOverlayVisible = true
    isEditing = true
    statusMessage = hasClickPermission
      ? "Drag the numbered targets into place."
      : "Arrange targets now. Grant click access before testing or playing."
    FloatingOverlayController.shared.show(model: self)
    MirroringApp.activate()
  }

  func exitOverlay() {
    hideOverlay(message: "Floating controller closed. Your targets are saved.")
    NSApp.activate(ignoringOtherApps: true)
  }

  func toggleEditMode() {
    if isPlaying {
      stopPlayback(message: "Playback stopped. Targets are saved.")
    }
    isEditing.toggle()
    statusMessage = isEditing
      ? "Edit mode: drag targets to reposition or resize them."
      : "Phone mode: click iPhone Mirroring directly. Drag the dock aside if it covers a spot."
    refreshOverlay()
  }

  func removeSelectedTarget() {
    guard !isPlaying, let selectedTargetID,
          let index = targets.firstIndex(where: { $0.id == selectedTargetID }) else { return }
    selectedActionIDs.remove(selectedTargetID)
    removedTarget = (targets.remove(at: index), index)
    self.selectedTargetID = targets.isEmpty ? nil : targets[min(index, targets.count - 1)].id
    persistTargets()
    statusMessage = "Target removed. Undo is available."
    refreshOverlay()
  }

  func undoRemoveTarget() {
    guard !isPlaying, let removedTarget else { return }
    targets.insert(removedTarget.target, at: min(removedTarget.index, targets.count))
    selectedTargetID = removedTarget.target.id
    self.removedTarget = nil
    persistTargets()
    statusMessage = "Target restored."
    refreshOverlay()
  }

  func addTarget(action: TapActionKind = .tap) {
    guard !isPlaying, !isTestingAction else { return }
    let points: [(Double, Double)] = [
      (0.32, 0.34), (0.68, 0.34), (0.5, 0.58), (0.32, 0.78), (0.68, 0.78),
    ]
    let point = points[targets.count % points.count]
    let finalGroup = SequenceGroupRules.groups(in: targets).last
    let target = TapTarget(
      x: point.0,
      y: point.1,
      action: action,
      endX: min(0.92, point.0 + 0.2),
      endY: point.1,
      groupNumber: finalGroup?.groupNumber ?? 1,
      groupRepeatCount: finalGroup?.repeatCount ?? TapSequenceRules.minimumGroupRepeatCount,
      groupEnabled: finalGroup?.isEnabled ?? true
    )
    targets.append(target)
    selectedTargetID = target.id
    removedTarget = nil
    persistTargets()
    statusMessage = action == .swipe
      ? "Swipe \(targets.count) added. Drag the start and end markers to safe points."
      : "Target \(targets.count) added. Drag it to a safe point in the mirrored screen."
    refreshOverlay()
  }

  func beginActionSelection() {
    guard !isPlaying, !isTestingAction else { return }
    isSelectingActions = true
    selectedActionIDs.removeAll()
    refreshOverlay()
  }

  func toggleActionSelection(_ id: UUID) {
    guard !isPlaying, !isTestingAction, targets.contains(where: { $0.id == id }) else { return }
    isSelectingActions = true
    if selectedActionIDs.contains(id) {
      selectedActionIDs.remove(id)
      if selectedTargetID == id {
        selectedTargetID = targets.first(where: { selectedActionIDs.contains($0.id) })?.id
      }
    } else {
      selectedActionIDs.insert(id)
      selectedTargetID = id
    }
    refreshOverlay()
  }

  func selectAllActions(inGroup groupNumber: Int? = nil) {
    guard !isPlaying, !isTestingAction else { return }
    isSelectingActions = true
    let matchingTargets = targets.filter { groupNumber == nil || $0.groupNumber == groupNumber }
    selectedActionIDs.formUnion(matchingTargets.map(\.id))
    if let first = matchingTargets.first { selectedTargetID = first.id }
    refreshOverlay()
  }

  func selectAnchorGroupActions() {
    guard let selectionAnchorGroupNumber else { return }
    selectAllActions(inGroup: selectionAnchorGroupNumber)
  }

  func clearActionSelection() {
    selectedActionIDs.removeAll()
    refreshOverlay()
  }

  func finishActionSelection() {
    selectedActionIDs.removeAll()
    isSelectingActions = false
    refreshOverlay()
  }

  func createGroup() {
    let selectedIDs = selectedActionIDs
    guard !isPlaying, !isTestingAction, !selectedIDs.isEmpty else { return }
    let grouped = SequenceGroupRules.creatingGroup(for: selectedIDs, in: targets)
    guard grouped != targets else {
      statusMessage = "Those actions are already in the same group. Select actions from other groups or choose Ungroup."
      return
    }
    targets = grouped
    persistTargets()
    let groupNumber = SequenceGroupRules.groups(in: grouped).last?.groupNumber ?? 1
    statusMessage = "Selected actions moved into Group \(groupNumber). Set its repeat count before playback."
    refreshOverlay()
  }

  func ungroupSelectedActions() {
    let selectedIDs = selectedActionIDs
    guard !isPlaying, !isTestingAction, !selectedIDs.isEmpty else { return }
    let ungrouped = SequenceGroupRules.movingToFirstGroup(selectedIDs, in: targets)
    guard ungrouped != targets else { return }
    targets = ungrouped
    persistTargets()
    statusMessage = "Selected actions moved to Group 1. Their positions and timing are saved."
    refreshOverlay()
  }

  func setGroupRepeatCount(_ repeatCount: Int, for groupNumber: Int) {
    guard !isPlaying, !isTestingAction else { return }
    let updated = SequenceGroupRules.settingRepeatCount(repeatCount, for: groupNumber, in: targets)
    guard updated != targets else { return }
    targets = updated
    persistTargets()
    statusMessage = "Group \(groupNumber) will run \(updated.first(where: { $0.groupNumber == groupNumber })?.groupRepeatCount ?? 1) times before the next group."
    refreshOverlay()
  }

  func setGroupEnabled(_ isEnabled: Bool, for groupNumbers: Set<Int>) {
    guard !isPlaying, !isTestingAction, !groupNumbers.isEmpty else { return }
    let updated = SequenceGroupRules.settingEnabled(isEnabled, for: groupNumbers, in: targets)
    guard updated != targets else { return }
    targets = updated
    persistTargets()
    let state = isEnabled ? "enabled" : "disabled"
    statusMessage = groupNumbers.sorted().map { "Group \($0) \(state)" }.joined(separator: " · ")
    refreshOverlay()
  }

  func toggleSelectedGroupsEnabled() {
    guard !selectedGroupNumbers.isEmpty else { return }
    setGroupEnabled(!selectedGroupsAreEnabled, for: selectedGroupNumbers)
  }

  func setSelectedAction(_ action: TapActionKind) {
    guard !isPlaying, let selectedTargetID,
          let index = targets.firstIndex(where: { $0.id == selectedTargetID }) else { return }
    targets[index].action = action
    persistTargets()
    statusMessage = action == .swipe
      ? "Swipe action selected. Drag its end marker to the destination."
      : "Tap action selected."
    refreshOverlay()
  }

  func moveSwipeEnd(_ id: UUID, x: Double, y: Double) {
    guard isEditing, !isPlaying, let index = targets.firstIndex(where: { $0.id == id }) else { return }
    targets[index].endX = TapSequenceRules.clampNormalized(x)
    targets[index].endY = TapSequenceRules.clampNormalized(y)
    persistTargets()
    refreshOverlay()
  }

  func adjustSelectedSwipeDuration(by delta: Int) {
    guard !isPlaying, let selectedTargetID,
          let index = targets.firstIndex(where: { $0.id == selectedTargetID }) else { return }
    targets[index].swipeDurationMs = TapSequenceRules.clampSwipeDuration(targets[index].swipeDurationMs + delta)
    persistTargets()
    refreshOverlay()
  }

  func selectTarget(_ id: UUID) {
    guard !isPlaying, targets.contains(where: { $0.id == id }) else { return }
    selectedTargetID = id
    refreshOverlay()
  }

  func moveTarget(_ id: UUID, x: Double, y: Double) {
    guard isEditing, !isPlaying, let index = targets.firstIndex(where: { $0.id == id }) else { return }
    targets[index].x = TapSequenceRules.clampNormalized(x)
    targets[index].y = TapSequenceRules.clampNormalized(y)
    persistTargets()
    refreshOverlay()
  }

  func nudgeTarget(_ id: UUID, horizontalSteps: Int, verticalSteps: Int) {
    guard !isPlaying, !isTestingAction, let index = targets.firstIndex(where: { $0.id == id }) else { return }
    let point = TargetPositionRules.nudged(
      CGPoint(x: targets[index].x, y: targets[index].y),
      horizontalSteps: horizontalSteps,
      verticalSteps: verticalSteps
    )
    targets[index].x = point.x
    targets[index].y = point.y
    persistTargets()
    refreshOverlay()
  }

  func nudgeSwipeDestination(_ id: UUID, horizontalSteps: Int, verticalSteps: Int) {
    guard !isPlaying, !isTestingAction,
          let index = targets.firstIndex(where: { $0.id == id && $0.action == .swipe }) else { return }
    let point = TargetPositionRules.nudged(
      CGPoint(x: targets[index].endX, y: targets[index].endY),
      horizontalSteps: horizontalSteps,
      verticalSteps: verticalSteps
    )
    targets[index].endX = point.x
    targets[index].endY = point.y
    persistTargets()
    refreshOverlay()
  }

  func moveAction(_ id: UUID, by offset: Int) {
    guard !isPlaying, !isTestingAction else { return }
    let reordered = SequenceActionOrdering.moving(id, by: offset, in: targets)
    guard reordered != targets else { return }
    targets = reordered
    persistTargets()
    statusMessage = "Action order updated. The new order is saved."
    refreshOverlay()
  }

  func adjustSelectedInterval(by delta: Int) {
    guard !isPlaying, let selectedTargetID,
          let index = targets.firstIndex(where: { $0.id == selectedTargetID }) else { return }
    targets[index].intervalMs = TapSequenceRules.clampInterval(targets[index].intervalMs + delta)
    persistTargets()
    refreshOverlay()
  }

  func setActionDelay(_ milliseconds: Int, for ids: Set<UUID>) {
    guard !isPlaying, !isTestingAction,
          !ids.isEmpty else { return }
    let updated = SequenceSelectionRules.applyingDelay(milliseconds, to: ids, in: targets)
    guard updated != targets else { return }
    targets = updated
    persistTargets()
    refreshOverlay()
  }

  func setSwipeDuration(_ milliseconds: Int, for ids: Set<UUID>) {
    guard !isPlaying, !isTestingAction,
          !ids.isEmpty else { return }
    let updated = SequenceSelectionRules.applyingSwipeDuration(milliseconds, to: ids, in: targets)
    guard updated != targets else { return }
    targets = updated
    persistTargets()
    refreshOverlay()
  }

  func adjustSelectedButtonSize(by delta: Double) {
    guard !isPlaying, let selectedTargetID,
          let index = targets.firstIndex(where: { $0.id == selectedTargetID }) else { return }
    targets[index].buttonSize = TapSequenceRules.clampButtonSize(targets[index].buttonSize + delta)
    persistTargets()
    statusMessage = "Target button size set to \(Int(targets[index].buttonSize)) points."
    refreshOverlay()
  }

  func togglePlayback() {
    guard !isTestingAction else { return }
    if isPlaying {
      stopPlayback(message: "Playback stopped. Targets are saved. You can click the phone or choose Edit.")
      refreshOverlay()
      return
    }

    guard !targets.isEmpty else {
      statusMessage = "Add a target before starting playback."
      return
    }
    guard hasEnabledActions else {
      statusMessage = "Enable at least one action group before starting playback."
      return
    }
    if !CGPreflightPostEventAccess() {
      requestClickPermission()
      guard CGPreflightPostEventAccess() else {
        hasClickPermission = false
        statusMessage = "Click access is required. Allow it in the main window, then press Play again. Your targets are saved."
        return
      }
    }
    guard hasMirroringAndSavedAlignment, controlFrameInQuartz != nil else {
      statusMessage = MirroringApp.isRunning
        ? "Align and save the screen frame, then confirm your iPhone is connected in Mirroring. Your targets are saved."
        : "Open iPhone Mirroring and connect your phone before starting. Your targets are saved."
      return
    }
    guard !eventDeliveryMode.requiresMirroringToBeFrontmost || MirroringApp.isFrontmost else {
      statusMessage = "Bring iPhone Mirroring to the front before starting. Your targets are saved."
      return
    }

    hasClickPermission = true
    isEditing = false
    isPlaying = true
    tapCount = 0
    cursor = TapSequenceCursor()
    activeTargetID = nil
    playbackID = UUID()
    statusMessage = eventDeliveryMode == .processTargeted
      ? "Starting experimental background delivery…"
      : "Starting on iPhone Mirroring…"
    if eventDeliveryMode.requiresMirroringToBeFrontmost {
      MirroringApp.activate()
    }
    let runID = playbackID
    pendingWork = DispatchWorkItem { [weak self] in self?.fireNext(runID: runID) }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: pendingWork!)
    refreshOverlay()
  }

  func testSelectedTargetOnce() {
    guard !isTestingAction else { return }
    refreshConnectionState()
    guard !isPlaying, let selectedTarget, controlFrameInQuartz != nil,
          MirroringApp.isRunning else {
      statusMessage = "Select a target, align the phone screen, and open iPhone Mirroring before testing a tap."
      return
    }
    guard CGPreflightPostEventAccess() else {
      hasClickPermission = false
      statusMessage = "Click access is needed before sending a test tap."
      return
    }
    let deliveryMode = eventDeliveryMode
    if deliveryMode.requiresMirroringToBeFrontmost {
      MirroringApp.activate()
    }
    let targetID = selectedTarget.id
    isTestingAction = true
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
      guard let self else { return }
      guard self.isTestingAction else { return }
      guard let currentFrame = self.controlFrameInQuartz,
            MirroringApp.isRunning,
            (!deliveryMode.requiresMirroringToBeFrontmost || MirroringApp.isFrontmost),
            let currentTarget = self.targets.first(where: { $0.id == targetID }) else {
        self.isTestingAction = false
        self.statusMessage = "iPhone Mirroring is not available for this test. Select the action and try again."
        return
      }
      let point = currentTarget.screenPoint(in: currentFrame)
      let endPoint = currentTarget.screenEndPoint(in: currentFrame)
      guard TapSequenceRules.containsSafeClickPoint(point, in: currentFrame),
            currentTarget.action == .tap || TapSequenceRules.containsSafeClickPoint(endPoint, in: currentFrame) else {
        self.isTestingAction = false
        self.statusMessage = "This target is too close to the aligned screen edge. Move it inward before testing."
        return
      }
      if currentTarget.action == .swipe {
        self.scheduleSwipe(from: point, to: endPoint, durationMs: currentTarget.swipeDurationMs, deliveryMode: deliveryMode, runID: nil) { [weak self] succeeded in
          self?.isTestingAction = false
          self?.statusMessage = succeeded
            ? "Test swipe sent from start to end."
            : "macOS did not accept the test swipe. Check the Accessibility permission and try again."
        }
      } else {
        guard self.postClick(at: point, deliveryMode: deliveryMode) else {
          self.isTestingAction = false
          self.statusMessage = "macOS did not accept the test tap. Check the Accessibility permission and try again."
          return
        }
        self.isTestingAction = false
        self.statusMessage = deliveryMode == .processTargeted
          ? "Background test event dispatched. Check whether it reached the selected iPhone target."
          : "Test tap sent to Target \(self.targets.firstIndex(where: { $0.id == targetID }).map { $0 + 1 } ?? 1)."
      }
    }
  }

  private func fireNext(runID: UUID) {
    guard isPlaying, playbackID == runID else { return }
    guard CGPreflightPostEventAccess() else {
      hasClickPermission = false
      stopPlayback(message: "Click permission was revoked. Playback stopped; targets are saved.")
      return
    }
    let deliveryMode = eventDeliveryMode
    guard let frame = controlFrameInQuartz,
          MirroringApp.isRunning,
          (!deliveryMode.requiresMirroringToBeFrontmost || MirroringApp.isFrontmost) else {
      stopPlayback(message: "iPhone Mirroring is no longer available. Playback stopped; targets are saved.")
      return
    }
    guard let step = cursor.next(in: targets),
          let target = targets.first(where: { $0.id == step.targetID }) else {
      stopPlayback(message: "The sequence is empty. Playback stopped.")
      return
    }

    let point = target.screenPoint(in: frame)
    let endPoint = target.screenEndPoint(in: frame)
    guard TapSequenceRules.containsSafeClickPoint(point, in: frame),
          target.action == .tap || TapSequenceRules.containsSafeClickPoint(endPoint, in: frame) else {
      stopPlayback(message: "Target \(step.ordinal) is too close to the aligned screen edge. Playback stopped; move it inward before restarting.")
      return
    }
    if target.action == .swipe {
      activeTargetID = target.id
      refreshOverlay()
      scheduleSwipe(from: point, to: endPoint, durationMs: target.swipeDurationMs, deliveryMode: deliveryMode, runID: runID) { [weak self] succeeded in
        guard let self, self.isPlaying, self.playbackID == runID else { return }
        guard succeeded else {
          self.stopPlayback(message: "macOS refused the swipe. Check Tap Sequence’s Accessibility permission.")
          return
        }
        self.tapCount += 1
        self.statusMessage = deliveryMode == .processTargeted
          ? "Group \(step.groupNumber) · pass \(step.groupIteration)/\(step.groupRepeatCount) · swipe dispatched · \(self.tapCount) actions"
          : "Group \(step.groupNumber) · pass \(step.groupIteration)/\(step.groupRepeatCount) · swipe \(self.tapCount)"
        self.refreshOverlay()
        self.scheduleNext(runID: runID, delayMs: step.delayAfterMs)
      }
      return
    }
    guard postClick(at: point, deliveryMode: deliveryMode) else {
      stopPlayback(message: "macOS refused the click. Check Tap Sequence’s Accessibility permission.")
      return
    }

    activeTargetID = target.id
    tapCount += 1
    statusMessage = deliveryMode == .processTargeted
      ? "Group \(step.groupNumber) · pass \(step.groupIteration)/\(step.groupRepeatCount) · event sent · \(tapCount) actions"
      : "Group \(step.groupNumber) · pass \(step.groupIteration)/\(step.groupRepeatCount) · target \(step.ordinal) · \(tapCount) actions"
    refreshOverlay()
    scheduleNext(runID: runID, delayMs: step.delayAfterMs)
  }

  private func scheduleNext(runID: UUID, delayMs: Int) {
    pendingWork = DispatchWorkItem { [weak self] in self?.fireNext(runID: runID) }
    DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(delayMs), execute: pendingWork!)
  }

  private func scheduleSwipe(
    from start: CGPoint,
    to end: CGPoint,
    durationMs: Int,
    deliveryMode: TapEventDeliveryMode,
    runID: UUID?,
    completion: @escaping (Bool) -> Void
  ) {
    guard postMouseEvent(.leftMouseDown, at: start, deliveryMode: deliveryMode) else {
      completion(false)
      return
    }
    swipeInProgress = true
    currentSwipePoint = start
    let points = TapSequenceRules.swipePoints(from: start, to: end, steps: max(2, durationMs / 16))
    postSwipePoint(points, index: 1, durationMs: durationMs, deliveryMode: deliveryMode, runID: runID, completion: completion)
  }

  private func postSwipePoint(
    _ points: [CGPoint],
    index: Int,
    durationMs: Int,
    deliveryMode: TapEventDeliveryMode,
    runID: UUID?,
    completion: @escaping (Bool) -> Void
  ) {
    guard runID == nil || (isPlaying && playbackID == runID) else { return }
    let intervalMs = max(1, durationMs / max(1, points.count - 1))
    pendingWork = DispatchWorkItem { [weak self] in
      guard let self else { return }
      guard runID == nil || (self.isPlaying && self.playbackID == runID) else { return }
      guard index < points.count else {
        let succeeded = self.postMouseEvent(.leftMouseUp, at: points.last ?? .zero, deliveryMode: deliveryMode)
        self.swipeInProgress = false
        self.currentSwipePoint = nil
        completion(succeeded)
        return
      }
      let point = points[index]
      guard self.postMouseEvent(.leftMouseDragged, at: point, deliveryMode: deliveryMode) else {
        self.releaseSwipeIfNeeded(deliveryMode: deliveryMode)
        completion(false)
        return
      }
      self.currentSwipePoint = point
      if index == points.count - 1 {
        let succeeded = self.postMouseEvent(.leftMouseUp, at: point, deliveryMode: deliveryMode)
        self.swipeInProgress = false
        self.currentSwipePoint = nil
        completion(succeeded)
        return
      }
      self.postSwipePoint(points, index: index + 1, durationMs: durationMs, deliveryMode: deliveryMode, runID: runID, completion: completion)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(intervalMs), execute: pendingWork!)
  }

  private func postMouseEvent(_ type: CGEventType, at point: CGPoint, deliveryMode: TapEventDeliveryMode) -> Bool {
    guard CGPreflightPostEventAccess(),
          let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left) else {
      return false
    }
    if deliveryMode == .processTargeted {
      guard let processIdentifier = MirroringApp.processIdentifier else { return false }
      event.postToPid(processIdentifier)
    } else {
      event.post(tap: .cghidEventTap)
    }
    return true
  }

  private func releaseSwipeIfNeeded(deliveryMode: TapEventDeliveryMode) {
    guard swipeInProgress, let currentSwipePoint else { return }
    _ = postMouseEvent(.leftMouseUp, at: currentSwipePoint, deliveryMode: deliveryMode)
    swipeInProgress = false
    self.currentSwipePoint = nil
  }

  private func postClick(at point: CGPoint, deliveryMode: TapEventDeliveryMode) -> Bool {
    guard CGPreflightPostEventAccess(),
          let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left),
          let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left) else {
      return false
    }
    down.setIntegerValueField(.mouseEventClickState, value: 1)
    up.setIntegerValueField(.mouseEventClickState, value: 1)
    if deliveryMode == .processTargeted {
      guard let processIdentifier = MirroringApp.processIdentifier else { return false }
      down.postToPid(processIdentifier)
      up.postToPid(processIdentifier)
    } else {
      down.post(tap: .cghidEventTap)
      up.post(tap: .cghidEventTap)
    }
    return true
  }

  private func stopPlayback(message: String) {
    releaseSwipeIfNeeded(deliveryMode: eventDeliveryMode)
    playbackID = UUID()
    pendingWork?.cancel()
    pendingWork = nil
    isPlaying = false
    activeTargetID = nil
    statusMessage = message
    refreshOverlay()
  }

  private func refreshConnectionState() {
    hasClickPermission = CGPreflightPostEventAccess()
    if isTestingAction,
       (!MirroringApp.isRunning || !hasClickPermission || (eventDeliveryMode.requiresMirroringToBeFrontmost && !MirroringApp.isFrontmost)) {
      pendingWork?.cancel()
      releaseSwipeIfNeeded(deliveryMode: eventDeliveryMode)
      isTestingAction = false
      statusMessage = "Test action stopped because iPhone Mirroring or click access is unavailable. Your actions are saved."
    }
    if isPlaying && (!MirroringApp.isRunning || (eventDeliveryMode.requiresMirroringToBeFrontmost && !MirroringApp.isFrontmost)) {
      stopPlayback(message: "iPhone Mirroring is no longer available. Playback stopped; targets are saved.")
    }
    if isOverlayVisible {
      if MirroringApp.isRunning, controlFrameInCocoa != nil {
        FloatingOverlayController.shared.update(model: self)
      } else {
        hideOverlay(message: "iPhone Mirroring closed. The controller stopped; targets are saved.")
      }
    }
  }

  private func refreshOverlay() {
    guard isOverlayVisible, controlFrameInCocoa != nil else { return }
    FloatingOverlayController.shared.update(model: self)
  }

  private func persistTargets() {
    guard let data = try? JSONEncoder().encode(targets) else { return }
    UserDefaults.standard.set(data, forKey: Self.targetListKey)
    undoAvailable = removedTarget != nil
  }

  private func hideOverlay(message: String) {
    stopPlayback(message: message)
    isOverlayVisible = false
    FloatingOverlayController.shared.hide()
  }
}
