import AppKit

enum MirroringApp {
  static let bundleIdentifier = "com.apple.ScreenContinuity"

  static var processIdentifier: pid_t? {
    runningApplication?.processIdentifier
  }

  static var isRunning: Bool {
    runningApplication != nil
  }

  static var isFrontmost: Bool {
    NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundleIdentifier
  }

  static func activate() {
    NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
      .first?.activate(options: [.activateIgnoringOtherApps])
  }

  static func open() {
    NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/iPhone Mirroring.app"))
  }

  private static var runningApplication: NSRunningApplication? {
    NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
      .first { !$0.isTerminated }
  }
}
