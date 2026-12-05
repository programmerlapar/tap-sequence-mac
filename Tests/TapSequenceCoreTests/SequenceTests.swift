import XCTest
import CoreGraphics
@testable import TapSequenceCore

final class SequenceTests: XCTestCase {
  func testIntervalIsClampedToSupportedRange() {
    XCTAssertEqual(TapSequenceRules.clampInterval(0), 50)
    XCTAssertEqual(TapSequenceRules.clampInterval(50), 50)
    XCTAssertEqual(TapSequenceRules.clampInterval(500), 500)
    XCTAssertEqual(TapSequenceRules.clampInterval(5_000), 5_000)
    XCTAssertEqual(TapSequenceRules.clampInterval(8_000), 5_000)
  }

  func testMillisecondsInputKeepsFallbackForInvalidTextAndClampsValidValues() {
    let intervalRange = TapSequenceRules.minimumIntervalMs...TapSequenceRules.maximumIntervalMs

    XCTAssertEqual(TapSequenceRules.normalizedMillisecondsInput(" 250 ", fallback: 500, within: intervalRange), 250)
    XCTAssertEqual(TapSequenceRules.normalizedMillisecondsInput("", fallback: 500, within: intervalRange), 500)
    XCTAssertEqual(TapSequenceRules.normalizedMillisecondsInput("invalid", fallback: 500, within: intervalRange), 500)
    XCTAssertEqual(TapSequenceRules.normalizedMillisecondsInput("10", fallback: 500, within: intervalRange), 50)
    XCTAssertEqual(TapSequenceRules.normalizedMillisecondsInput("9000", fallback: 500, within: intervalRange), 5_000)
  }

  func testCursorVisitsTargetsInOrderAndUsesEachTargetsOwnDelay() {
    let first = TapTarget(x: 0.2, y: 0.3, intervalMs: 120)
    let second = TapTarget(x: 0.8, y: 0.7, intervalMs: 350)
    var cursor = TapSequenceCursor()

    XCTAssertEqual(cursor.next(in: [first, second]), SequenceStep(targetID: first.id, ordinal: 1, delayAfterMs: 120))
    XCTAssertEqual(cursor.next(in: [first, second]), SequenceStep(targetID: second.id, ordinal: 2, delayAfterMs: 350))
    XCTAssertEqual(cursor.next(in: [first, second]), SequenceStep(targetID: first.id, ordinal: 1, delayAfterMs: 120))
  }

  func testCursorReturnsNoStepForAnEmptySequenceAndResetsWhenTargetsAreRemoved() {
    var cursor = TapSequenceCursor()
    XCTAssertNil(cursor.next(in: []))

    let first = TapTarget(x: 0.25, y: 0.25, intervalMs: 250)
    let second = TapTarget(x: 0.75, y: 0.75, intervalMs: 500)
    _ = cursor.next(in: [first, second])
    XCTAssertEqual(cursor.next(in: [first]), SequenceStep(targetID: first.id, ordinal: 1, delayAfterMs: 250))
  }

  func testCoordinateMappingUsesTheMirroredDisplayFrameAndClampsOutsidePoints() {
    let frame = CGRect(x: 200, y: 100, width: 400, height: 800)
    let target = TapTarget(x: 0.5, y: 0.25, intervalMs: 500)

    XCTAssertEqual(target.screenPoint(in: frame), CGPoint(x: 400, y: 300))
    let swipe = TapTarget(x: 0.5, y: 0.25, action: .swipe, endX: 0.75, endY: 0.8)
    XCTAssertEqual(swipe.screenEndPoint(in: frame), CGPoint(x: 500, y: 740))
    XCTAssertEqual(TapTarget.normalizedPoint(CGPoint(x: 800, y: -50), in: frame), CGPoint(x: 1, y: 0))
  }

  func testClickPointMustRemainInsideCalibratedScreenFrame() {
    let frame = CGRect(x: 200, y: 100, width: 400, height: 800)
    XCTAssertTrue(TapSequenceRules.containsSafeClickPoint(CGPoint(x: 300, y: 200), in: frame))
    XCTAssertFalse(TapSequenceRules.containsSafeClickPoint(CGPoint(x: 198, y: 200), in: frame))
  }

  func testDraggedTargetUsesTheGestureOriginAndClampsToTheFrame() {
    let frameSize = CGSize(width: 400, height: 800)

    XCTAssertEqual(
      TapSequenceRules.normalizedPoint(afterDragFrom: CGPoint(x: 0.5, y: 0.5), translation: CGSize(width: 80, height: -160), within: frameSize),
      CGPoint(x: 0.7, y: 0.3)
    )
    XCTAssertEqual(
      TapSequenceRules.normalizedPoint(afterDragFrom: CGPoint(x: 0.9, y: 0.9), translation: CGSize(width: 200, height: 200), within: frameSize),
      CGPoint(x: 1, y: 1)
    )
  }

  func testCalibrationResizeKeepsTheTopEdgeAnchoredAndEnforcesMinimumSize() {
    let initial = CGRect(x: 80, y: 100, width: 300, height: 500)

    XCTAssertEqual(
      CalibrationFrameRules.resizedFrame(initial, by: CGSize(width: 40, height: 60)),
      CGRect(x: 80, y: 40, width: 340, height: 560)
    )
    XCTAssertEqual(
      CalibrationFrameRules.resizedFrame(initial, by: CGSize(width: -200, height: -300)),
      CGRect(x: 80, y: 250, width: 240, height: 350)
    )
  }

  func testDockResizeKeepsItsTopEdgeInPlace() {
    let initial = CGRect(x: 40, y: 200, width: 286, height: 256)

    XCTAssertEqual(
      DockFrameRules.resizedFrame(initial, toHeight: 410),
      CGRect(x: 40, y: 46, width: 286, height: 410)
    )
  }

  func testTargetButtonSizeClampsAndLegacyTargetsUseTheDefaultSize() throws {
    XCTAssertEqual(TapSequenceRules.clampButtonSize(12), TapSequenceRules.minimumButtonSize)
    XCTAssertEqual(TapSequenceRules.clampButtonSize(120), TapSequenceRules.maximumButtonSize)
    XCTAssertEqual(TapSequenceRules.clampButtonSize(.infinity), TapSequenceRules.defaultButtonSize)

    let legacyJSON = #"{"id":"00000000-0000-0000-0000-000000000001","x":0.2,"y":0.4,"intervalMs":500}"#
    let target = try JSONDecoder().decode(TapTarget.self, from: Data(legacyJSON.utf8))

    XCTAssertEqual(target.buttonSize, TapSequenceRules.defaultButtonSize)
    XCTAssertEqual(target.groupNumber, 1)
    XCTAssertEqual(target.groupRepeatCount, 1)
    XCTAssertTrue(target.groupEnabled)

    let resizedTarget = TapTarget(x: 0.4, y: 0.6, buttonSize: 72)
    let encoded = try JSONEncoder().encode(resizedTarget)
    XCTAssertEqual(try JSONDecoder().decode(TapTarget.self, from: encoded).buttonSize, 72)
  }

  func testSwipeTargetsPreserveTheirEndPointAndDurationWhileLegacyTargetsRemainTaps() throws {
    let legacyJSON = #"{"id":"00000000-0000-0000-0000-000000000001","x":0.2,"y":0.4,"intervalMs":500}"#
    let legacyTarget = try JSONDecoder().decode(TapTarget.self, from: Data(legacyJSON.utf8))
    XCTAssertEqual(legacyTarget.action, .tap)
    XCTAssertEqual(legacyTarget.endPoint, CGPoint(x: 0.2, y: 0.4))

    let swipe = TapTarget(x: 0.2, y: 0.4, action: .swipe, endX: 0.8, endY: 0.6, swipeDurationMs: 900)
    let decoded = try JSONDecoder().decode(TapTarget.self, from: JSONEncoder().encode(swipe))
    XCTAssertEqual(decoded.action, .swipe)
    XCTAssertEqual(decoded.endPoint, CGPoint(x: 0.8, y: 0.6))
    XCTAssertEqual(decoded.swipeDurationMs, 900)
  }

  func testSwipeDurationIsClampedAndSwipePointsIncludeBothEndpoints() {
    XCTAssertEqual(TapSequenceRules.clampSwipeDuration(49), 50)
    XCTAssertEqual(TapSequenceRules.clampSwipeDuration(-10), TapSequenceRules.minimumSwipeDurationMs)
    XCTAssertEqual(TapSequenceRules.clampSwipeDuration(20_000), TapSequenceRules.maximumSwipeDurationMs)

    let points = TapSequenceRules.swipePoints(from: CGPoint(x: 10, y: 20), to: CGPoint(x: 40, y: 80), steps: 3)
    XCTAssertEqual(points, [CGPoint(x: 10, y: 20), CGPoint(x: 20, y: 40), CGPoint(x: 30, y: 60), CGPoint(x: 40, y: 80)])
  }

  func testMultiSelectionAppliesEditedTimingToSelectedActionsOnly() {
    let first = TapTarget(x: 0.2, y: 0.2)
    let selectedSwipe = TapTarget(x: 0.4, y: 0.4, action: .swipe, endX: 0.6, endY: 0.6)
    let unselectedSwipe = TapTarget(x: 0.8, y: 0.8, action: .swipe, endX: 0.9, endY: 0.9)
    let targets = [first, selectedSwipe, unselectedSwipe]
    let selectedIDs: Set<UUID> = [first.id, selectedSwipe.id]

    let delayed = SequenceSelectionRules.applyingDelay(275, to: selectedIDs, in: targets)
    XCTAssertEqual(delayed.map(\.intervalMs), [275, 275, 500])

    let resized = SequenceSelectionRules.applyingSwipeDuration(50, to: selectedIDs, in: targets)
    XCTAssertEqual(resized.map(\.swipeDurationMs), [500, 50, 500])
    XCTAssertEqual(resized.map(\.action), [.tap, .swipe, .swipe])
  }

  func testActionsCanBeReorderedWithinTheirGroupWithoutChangingOtherGroups() {
    let first = TapTarget(x: 0.2, y: 0.2, groupNumber: 1)
    let second = TapTarget(x: 0.4, y: 0.4, groupNumber: 1)
    let third = TapTarget(x: 0.6, y: 0.6, groupNumber: 2)
    let targets = [first, second, third]

    let movedUp = SequenceActionOrdering.moving(second.id, by: -1, in: targets)
    XCTAssertEqual(movedUp.map(\.id), [second.id, first.id, third.id])
    XCTAssertEqual(SequenceGroupRules.groups(in: movedUp).map { $0.targets.map(\.id) }, [[second.id, first.id], [third.id]])
    var cursor = TapSequenceCursor()
    XCTAssertEqual(cursor.next(in: movedUp)?.targetID, second.id)

    let movedDown = SequenceActionOrdering.moving(first.id, by: 1, in: targets)
    XCTAssertEqual(movedDown.map(\.id), [second.id, first.id, third.id])
    XCTAssertEqual(SequenceActionOrdering.moving(first.id, by: -1, in: targets), targets)
    XCTAssertEqual(SequenceActionOrdering.moving(third.id, by: 1, in: targets), targets)
    XCTAssertEqual(SequenceActionOrdering.moving(UUID(), by: 1, in: targets), targets)
  }

  func testPositionNudgesMoveOnePercentAndClampAtFrameEdges() {
    XCTAssertEqual(
      TargetPositionRules.nudged(CGPoint(x: 0.5, y: 0.5), horizontalSteps: 1, verticalSteps: -1),
      CGPoint(x: 0.51, y: 0.49)
    )
    XCTAssertEqual(
      TargetPositionRules.nudged(CGPoint(x: 0.995, y: 0.005), horizontalSteps: 1, verticalSteps: -1),
      CGPoint(x: 1, y: 0)
    )
  }

  func testSelectedActionsCanBeMovedIntoAndOutOfAGroup() throws {
    let first = TapTarget(x: 0.2, y: 0.2)
    let second = TapTarget(x: 0.4, y: 0.4)
    let third = TapTarget(x: 0.6, y: 0.6)
    let targets = [first, second, third]

    let grouped = SequenceGroupRules.creatingGroup(for: [second.id, third.id], in: targets)
    XCTAssertEqual(grouped.map(\.groupNumber), [1, 2, 2])
    XCTAssertEqual(SequenceGroupRules.groups(in: grouped).map { $0.targets.map(\.id) }, [[first.id], [second.id, third.id]])

    let repeated = SequenceGroupRules.settingRepeatCount(4, for: 2, in: grouped)
    XCTAssertEqual(repeated.map(\.groupRepeatCount), [1, 4, 4])
    XCTAssertEqual(repeated.map(\.groupEnabled), [true, true, true])

    let ungrouped = SequenceGroupRules.movingToFirstGroup([third.id], in: repeated)
    XCTAssertEqual(ungrouped.map(\.groupNumber), [1, 2, 1])

    let encoded = try JSONEncoder().encode(repeated)
    let decoded = try JSONDecoder().decode([TapTarget].self, from: encoded)
    XCTAssertEqual(decoded.map(\.groupNumber), [1, 2, 2])
    XCTAssertEqual(decoded.map(\.groupRepeatCount), [1, 4, 4])
  }

  func testDisabledGroupsAreSkippedAndCanBeEnabledAgain() throws {
    let disabledFirst = TapTarget(x: 0.2, y: 0.2, groupNumber: 1, groupRepeatCount: 4, groupEnabled: false)
    let enabledSecond = TapTarget(x: 0.8, y: 0.8, groupNumber: 2)
    var cursor = TapSequenceCursor()

    XCTAssertEqual(cursor.next(in: [disabledFirst, enabledSecond])?.targetID, enabledSecond.id)
    XCTAssertEqual(SequenceGroupRules.groups(in: [disabledFirst, enabledSecond]).map(\.isEnabled), [false, true])

    let enabled = SequenceGroupRules.settingEnabled(true, for: [1], in: [disabledFirst, enabledSecond])
    XCTAssertEqual(enabled.map(\.groupEnabled), [true, true])
    var reenabledCursor = TapSequenceCursor()
    XCTAssertEqual(reenabledCursor.next(in: enabled)?.targetID, disabledFirst.id)

    let allDisabled = SequenceGroupRules.settingEnabled(false, for: [1, 2], in: enabled)
    var disabledCursor = TapSequenceCursor()
    XCTAssertNil(disabledCursor.next(in: allDisabled))

    let encoded = try JSONEncoder().encode(disabledFirst)
    let restoredDisabledTarget = try JSONDecoder().decode(TapTarget.self, from: encoded)
    XCTAssertFalse(restoredDisabledTarget.groupEnabled)
  }

  func testCursorRepeatsEachGroupBeforeAdvancingAndThenLoopsTheWholeSequence() {
    let first = TapTarget(x: 0.2, y: 0.2, groupNumber: 1, groupRepeatCount: 4)
    let second = TapTarget(x: 0.4, y: 0.4, groupNumber: 1, groupRepeatCount: 4)
    let third = TapTarget(x: 0.6, y: 0.6, groupNumber: 2)
    var cursor = TapSequenceCursor()

    let steps = (0..<10).compactMap { _ in cursor.next(in: [first, second, third]) }
    XCTAssertEqual(steps.map(\.targetID), [first.id, second.id, first.id, second.id, first.id, second.id, first.id, second.id, third.id, first.id])
    XCTAssertEqual(steps.map(\.groupNumber), [1, 1, 1, 1, 1, 1, 1, 1, 2, 1])
    XCTAssertEqual(steps.map(\.groupIteration), [1, 1, 2, 2, 3, 3, 4, 4, 1, 1])
    XCTAssertEqual(steps.map(\.groupRepeatCount), [4, 4, 4, 4, 4, 4, 4, 4, 1, 4])
    XCTAssertEqual(TapSequenceRules.clampGroupRepeatCount(0), 1)
    XCTAssertEqual(TapSequenceRules.clampGroupRepeatCount(20_000), 9_999)
  }

  func testMarkerOverlayPassesClicksThroughInPhoneModeAndDuringPlayback() {
    XCTAssertTrue(TapSequenceRules.markerOverlayPassesThrough(isEditing: false, isPlaying: false, hasTargets: true))
    XCTAssertTrue(TapSequenceRules.markerOverlayPassesThrough(isEditing: true, isPlaying: true, hasTargets: true))
    XCTAssertTrue(TapSequenceRules.markerOverlayPassesThrough(isEditing: true, isPlaying: false, hasTargets: false))
    XCTAssertFalse(TapSequenceRules.markerOverlayPassesThrough(isEditing: true, isPlaying: false, hasTargets: true))
  }

  func testForegroundAndProcessTargetedDeliveryHaveDifferentFocusRequirements() {
    XCTAssertTrue(TapEventDeliveryMode.foreground.requiresMirroringToBeFrontmost)
    XCTAssertFalse(TapEventDeliveryMode.processTargeted.requiresMirroringToBeFrontmost)
  }
}
