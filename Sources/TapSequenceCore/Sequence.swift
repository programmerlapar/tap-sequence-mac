import CoreGraphics
import Foundation

public enum TapEventDeliveryMode: String, Codable, CaseIterable, Sendable {
  case foreground
  case processTargeted

  public var requiresMirroringToBeFrontmost: Bool {
    self == .foreground
  }
}

public enum TapSequenceRules {
  public static let minimumIntervalMs = 50
  public static let maximumIntervalMs = 5_000
  public static let defaultIntervalMs = 500
  public static let minimumButtonSize = 32.0
  public static let maximumButtonSize = 96.0
  public static let defaultButtonSize = 48.0
  public static let minimumSwipeDurationMs = 50
  public static let maximumSwipeDurationMs = 5_000
  public static let defaultSwipeDurationMs = 500
  public static let minimumGroupRepeatCount = 1
  public static let maximumGroupRepeatCount = 9_999

  public static func clampInterval(_ milliseconds: Int) -> Int {
    min(maximumIntervalMs, max(minimumIntervalMs, milliseconds))
  }

  public static func clampNormalized(_ value: Double) -> Double {
    guard value.isFinite else { return 0.5 }
    return min(1, max(0, value))
  }

  public static func clampButtonSize(_ size: Double) -> Double {
    guard size.isFinite else { return defaultButtonSize }
    return min(maximumButtonSize, max(minimumButtonSize, size))
  }

  public static func clampSwipeDuration(_ milliseconds: Int) -> Int {
    min(maximumSwipeDurationMs, max(minimumSwipeDurationMs, milliseconds))
  }

  public static func clampGroupRepeatCount(_ repeatCount: Int) -> Int {
    min(maximumGroupRepeatCount, max(minimumGroupRepeatCount, repeatCount))
  }

  public static func normalizedMillisecondsInput(
    _ input: String,
    fallback: Int,
    within range: ClosedRange<Int>
  ) -> Int {
    let parsed = Int(input.trimmingCharacters(in: .whitespacesAndNewlines)) ?? fallback
    return min(range.upperBound, max(range.lowerBound, parsed))
  }

  public static func swipePoints(from start: CGPoint, to end: CGPoint, steps: Int) -> [CGPoint] {
    let safeSteps = max(1, steps)
    return (0...safeSteps).map { index in
      let progress = CGFloat(index) / CGFloat(safeSteps)
      return CGPoint(
        x: start.x + (end.x - start.x) * progress,
        y: start.y + (end.y - start.y) * progress
      )
    }
  }

  public static func markerOverlayPassesThrough(isEditing: Bool, isPlaying: Bool, hasTargets: Bool) -> Bool {
    !isEditing || isPlaying || !hasTargets
  }

  public static func normalizedPoint(
    afterDragFrom origin: CGPoint,
    translation: CGSize,
    within frameSize: CGSize
  ) -> CGPoint {
    guard frameSize.width > 0, frameSize.height > 0 else {
      return CGPoint(x: clampNormalized(origin.x), y: clampNormalized(origin.y))
    }
    return CGPoint(
      x: clampNormalized(Double(origin.x + translation.width / frameSize.width)),
      y: clampNormalized(Double(origin.y + translation.height / frameSize.height))
    )
  }

  public static func containsSafeClickPoint(_ point: CGPoint, in frame: CGRect) -> Bool {
    frame.insetBy(dx: 6, dy: 6).contains(point)
  }
}

public enum TapActionKind: String, Codable, CaseIterable, Sendable {
  case tap
  case swipe
}

public enum CalibrationFrameRules {
  public static func resizedFrame(
    _ frame: CGRect,
    by translation: CGSize,
    minimumSize: CGSize = CGSize(width: 240, height: 350)
  ) -> CGRect {
    let width = max(minimumSize.width, frame.width + translation.width)
    let height = max(minimumSize.height, frame.height + translation.height)
    return CGRect(
      x: frame.minX,
      y: frame.minY - (height - frame.height),
      width: width,
      height: height
    )
  }
}

public enum DockFrameRules {
  public static func resizedFrame(_ frame: CGRect, toHeight height: CGFloat) -> CGRect {
    CGRect(x: frame.minX, y: frame.maxY - height, width: frame.width, height: height)
  }
}

public struct TapTarget: Codable, Identifiable, Equatable, Sendable {
  public let id: UUID
  public var x: Double
  public var y: Double
  public var intervalMs: Int
  public var buttonSize: Double
  public var action: TapActionKind
  public var endX: Double
  public var endY: Double
  public var swipeDurationMs: Int
  public var groupNumber: Int
  public var groupRepeatCount: Int
  public var groupEnabled: Bool

  private enum CodingKeys: String, CodingKey {
    case id
    case x
    case y
    case intervalMs
    case buttonSize
    case action
    case endX
    case endY
    case swipeDurationMs
    case groupNumber
    case groupRepeatCount
    case groupEnabled
  }

  public init(
    id: UUID = UUID(),
    x: Double,
    y: Double,
    intervalMs: Int = TapSequenceRules.defaultIntervalMs,
    buttonSize: Double = TapSequenceRules.defaultButtonSize,
    action: TapActionKind = .tap,
    endX: Double? = nil,
    endY: Double? = nil,
    swipeDurationMs: Int = TapSequenceRules.defaultSwipeDurationMs,
    groupNumber: Int = 1,
    groupRepeatCount: Int = TapSequenceRules.minimumGroupRepeatCount,
    groupEnabled: Bool = true
  ) {
    self.id = id
    self.x = TapSequenceRules.clampNormalized(x)
    self.y = TapSequenceRules.clampNormalized(y)
    self.intervalMs = TapSequenceRules.clampInterval(intervalMs)
    self.buttonSize = TapSequenceRules.clampButtonSize(buttonSize)
    self.action = action
    self.endX = TapSequenceRules.clampNormalized(endX ?? x)
    self.endY = TapSequenceRules.clampNormalized(endY ?? y)
    self.swipeDurationMs = TapSequenceRules.clampSwipeDuration(swipeDurationMs)
    self.groupNumber = max(1, groupNumber)
    self.groupRepeatCount = TapSequenceRules.clampGroupRepeatCount(groupRepeatCount)
    self.groupEnabled = groupEnabled
  }

  public init(from decoder: Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    id = try values.decode(UUID.self, forKey: .id)
    x = TapSequenceRules.clampNormalized(try values.decode(Double.self, forKey: .x))
    y = TapSequenceRules.clampNormalized(try values.decode(Double.self, forKey: .y))
    intervalMs = TapSequenceRules.clampInterval(try values.decodeIfPresent(Int.self, forKey: .intervalMs) ?? TapSequenceRules.defaultIntervalMs)
    buttonSize = TapSequenceRules.clampButtonSize(try values.decodeIfPresent(Double.self, forKey: .buttonSize) ?? TapSequenceRules.defaultButtonSize)
    action = try values.decodeIfPresent(TapActionKind.self, forKey: .action) ?? .tap
    endX = TapSequenceRules.clampNormalized(try values.decodeIfPresent(Double.self, forKey: .endX) ?? x)
    endY = TapSequenceRules.clampNormalized(try values.decodeIfPresent(Double.self, forKey: .endY) ?? y)
    swipeDurationMs = TapSequenceRules.clampSwipeDuration(try values.decodeIfPresent(Int.self, forKey: .swipeDurationMs) ?? TapSequenceRules.defaultSwipeDurationMs)
    groupNumber = max(1, try values.decodeIfPresent(Int.self, forKey: .groupNumber) ?? 1)
    groupRepeatCount = TapSequenceRules.clampGroupRepeatCount(try values.decodeIfPresent(Int.self, forKey: .groupRepeatCount) ?? TapSequenceRules.minimumGroupRepeatCount)
    groupEnabled = try values.decodeIfPresent(Bool.self, forKey: .groupEnabled) ?? true
  }

  public func screenPoint(in frame: CGRect) -> CGPoint {
    CGPoint(
      x: frame.minX + CGFloat(TapSequenceRules.clampNormalized(x)) * frame.width,
      y: frame.minY + CGFloat(TapSequenceRules.clampNormalized(y)) * frame.height
    )
  }

  public var endPoint: CGPoint {
    CGPoint(x: endX, y: endY)
  }

  public func screenEndPoint(in frame: CGRect) -> CGPoint {
    CGPoint(
      x: frame.minX + CGFloat(TapSequenceRules.clampNormalized(endX)) * frame.width,
      y: frame.minY + CGFloat(TapSequenceRules.clampNormalized(endY)) * frame.height
    )
  }

  public static func normalizedPoint(_ point: CGPoint, in frame: CGRect) -> CGPoint {
    guard frame.width > 0, frame.height > 0 else { return CGPoint(x: 0.5, y: 0.5) }
    return CGPoint(
      x: TapSequenceRules.clampNormalized(Double((point.x - frame.minX) / frame.width)),
      y: TapSequenceRules.clampNormalized(Double((point.y - frame.minY) / frame.height))
    )
  }
}

public struct SequenceActionGroup: Equatable, Identifiable, Sendable {
  public let groupNumber: Int
  public let repeatCount: Int
  public let isEnabled: Bool
  public let targets: [TapTarget]

  public var id: Int { groupNumber }
}

public enum SequenceGroupRules {
  public static func groups(in targets: [TapTarget]) -> [SequenceActionGroup] {
    let groupNumbers = Set(targets.map(\.groupNumber)).sorted()
    return groupNumbers.compactMap { groupNumber in
      let members = targets.filter { $0.groupNumber == groupNumber }
      guard let first = members.first else { return nil }
      return SequenceActionGroup(
        groupNumber: groupNumber,
        repeatCount: first.groupRepeatCount,
        isEnabled: first.groupEnabled,
        targets: members
      )
    }
  }

  public static func creatingGroup(for selectedIDs: Set<UUID>, in targets: [TapTarget]) -> [TapTarget] {
    let selectedTargets = targets.filter { selectedIDs.contains($0.id) }
    guard !selectedTargets.isEmpty else { return targets }
    let selectedGroupNumbers = Set(selectedTargets.map(\.groupNumber))
    if selectedGroupNumbers.count == 1,
       let groupNumber = selectedGroupNumbers.first,
       targets.filter({ $0.groupNumber == groupNumber }).allSatisfy({ selectedIDs.contains($0.id) }) {
      return targets
    }

    let newGroupNumber = (targets.map(\.groupNumber).max() ?? 0) + 1
    let grouped = targets.map { target in
      guard selectedIDs.contains(target.id) else { return target }
      var updated = target
      updated.groupNumber = newGroupNumber
      updated.groupRepeatCount = TapSequenceRules.minimumGroupRepeatCount
      updated.groupEnabled = true
      return updated
    }
    return normalizedGroupNumbers(in: grouped)
  }

  public static func movingToFirstGroup(_ selectedIDs: Set<UUID>, in targets: [TapTarget]) -> [TapTarget] {
    guard !selectedIDs.isEmpty else { return targets }
    let firstGroupRepeatCount = groups(in: targets).first(where: { $0.groupNumber == 1 })?.repeatCount
      ?? TapSequenceRules.minimumGroupRepeatCount
    let firstGroupEnabled = groups(in: targets).first(where: { $0.groupNumber == 1 })?.isEnabled ?? true
    let updated = targets.map { target in
      guard selectedIDs.contains(target.id) else { return target }
      var target = target
      target.groupNumber = 1
      target.groupRepeatCount = firstGroupRepeatCount
      target.groupEnabled = firstGroupEnabled
      return target
    }
    return normalizedGroupNumbers(in: updated)
  }

  public static func settingRepeatCount(_ repeatCount: Int, for groupNumber: Int, in targets: [TapTarget]) -> [TapTarget] {
    let clamped = TapSequenceRules.clampGroupRepeatCount(repeatCount)
    return targets.map { target in
      guard target.groupNumber == groupNumber else { return target }
      var updated = target
      updated.groupRepeatCount = clamped
      return updated
    }
  }

  public static func settingEnabled(_ isEnabled: Bool, for groupNumbers: Set<Int>, in targets: [TapTarget]) -> [TapTarget] {
    targets.map { target in
      guard groupNumbers.contains(target.groupNumber) else { return target }
      var updated = target
      updated.groupEnabled = isEnabled
      return updated
    }
  }

  private static func normalizedGroupNumbers(in targets: [TapTarget]) -> [TapTarget] {
    let groupNumbers = Set(targets.map(\.groupNumber)).sorted()
    let renumbered = Dictionary(uniqueKeysWithValues: groupNumbers.enumerated().map { ($0.element, $0.offset + 1) })
    return targets.map { target in
      guard let groupNumber = renumbered[target.groupNumber] else { return target }
      var updated = target
      updated.groupNumber = groupNumber
      return updated
    }
  }
}

public enum SequenceActionOrdering {
  public static func moving(_ id: UUID, by offset: Int, in targets: [TapTarget]) -> [TapTarget] {
    guard offset == -1 || offset == 1,
          let sourceIndex = targets.firstIndex(where: { $0.id == id }) else { return targets }

    let groupIndexes = targets.indices.filter { targets[$0].groupNumber == targets[sourceIndex].groupNumber }
    guard let groupPosition = groupIndexes.firstIndex(of: sourceIndex) else { return targets }
    let destinationPosition = groupPosition + offset
    guard groupIndexes.indices.contains(destinationPosition) else { return targets }

    var reordered = targets
    reordered.swapAt(sourceIndex, groupIndexes[destinationPosition])
    return reordered
  }
}

public enum TargetPositionRules {
  public static let nudgeStep = 0.01

  public static func nudged(
    _ point: CGPoint,
    horizontalSteps: Int,
    verticalSteps: Int
  ) -> CGPoint {
    CGPoint(
      x: TapSequenceRules.clampNormalized(Double(point.x) + Double(horizontalSteps) * nudgeStep),
      y: TapSequenceRules.clampNormalized(Double(point.y) + Double(verticalSteps) * nudgeStep)
    )
  }
}

public struct SequenceStep: Equatable, Sendable {
  public let targetID: UUID
  public let ordinal: Int
  public let delayAfterMs: Int
  public let groupNumber: Int
  public let groupIteration: Int
  public let groupRepeatCount: Int

  public init(
    targetID: UUID,
    ordinal: Int,
    delayAfterMs: Int,
    groupNumber: Int = 1,
    groupIteration: Int = 1,
    groupRepeatCount: Int = 1
  ) {
    self.targetID = targetID
    self.ordinal = ordinal
    self.delayAfterMs = TapSequenceRules.clampInterval(delayAfterMs)
    self.groupNumber = max(1, groupNumber)
    self.groupIteration = TapSequenceRules.clampGroupRepeatCount(groupIteration)
    self.groupRepeatCount = TapSequenceRules.clampGroupRepeatCount(groupRepeatCount)
  }
}

public enum SequenceSelectionRules {
  public static func applyingDelay(_ milliseconds: Int, to selectedIDs: Set<UUID>, in targets: [TapTarget]) -> [TapTarget] {
    targets.map { target in
      guard selectedIDs.contains(target.id) else { return target }
      var updated = target
      updated.intervalMs = TapSequenceRules.clampInterval(milliseconds)
      return updated
    }
  }

  public static func applyingSwipeDuration(_ milliseconds: Int, to selectedIDs: Set<UUID>, in targets: [TapTarget]) -> [TapTarget] {
    targets.map { target in
      guard selectedIDs.contains(target.id), target.action == .swipe else { return target }
      var updated = target
      updated.swipeDurationMs = TapSequenceRules.clampSwipeDuration(milliseconds)
      return updated
    }
  }
}

public struct TapSequenceCursor: Sendable {
  private var nextGroupIndex = 0
  private var nextTargetIndex = 0
  private var groupIteration = 1

  public init() {}

  public mutating func next(in targets: [TapTarget]) -> SequenceStep? {
    let groups = SequenceGroupRules.groups(in: targets).filter(\.isEnabled)
    guard !groups.isEmpty else {
      nextGroupIndex = 0
      nextTargetIndex = 0
      groupIteration = 1
      return nil
    }

    if nextGroupIndex >= groups.count {
      nextGroupIndex = 0
      nextTargetIndex = 0
      groupIteration = 1
    }
    let group = groups[nextGroupIndex]
    if nextTargetIndex >= group.targets.count {
      nextTargetIndex = 0
      groupIteration = 1
    }

    let target = group.targets[nextTargetIndex]
    let ordinal = groups.prefix(nextGroupIndex).reduce(0) { $0 + $1.targets.count } + nextTargetIndex + 1
    let step = SequenceStep(
      targetID: target.id,
      ordinal: ordinal,
      delayAfterMs: target.intervalMs,
      groupNumber: group.groupNumber,
      groupIteration: groupIteration,
      groupRepeatCount: group.repeatCount
    )

    nextTargetIndex += 1
    if nextTargetIndex == group.targets.count {
      nextTargetIndex = 0
      if groupIteration < group.repeatCount {
        groupIteration += 1
      } else {
        groupIteration = 1
        nextGroupIndex = (nextGroupIndex + 1) % groups.count
      }
    }
    return step
  }
}
