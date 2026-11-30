import AppKit
import SwiftUI

@main
struct TapSequenceMacApp: App {
  @StateObject private var model: ControllerModel

  init() {
    NSApplication.shared.appearance = NSAppearance(named: .aqua)
    _model = StateObject(wrappedValue: ControllerModel())
  }

  var body: some Scene {
    WindowGroup("Tap Sequence") {
      MainView(model: model)
        .environment(\.colorScheme, .light)
    }
    .windowStyle(.hiddenTitleBar)
    .defaultSize(width: 650, height: 590)
    .windowResizability(.contentSize)
  }
}
