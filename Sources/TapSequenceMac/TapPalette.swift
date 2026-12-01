import SwiftUI

enum TapPalette {
  static let accent = Color(red: 0.388, green: 0.357, blue: 0.933)
  static let onAccent = Color.white
  static let success = Color(nsColor: .systemGreen)
  static let warning = Color(nsColor: .systemOrange)
  static let surface = Color(nsColor: .controlBackgroundColor)
  static let border = Color(nsColor: .separatorColor).opacity(0.35)
  static let subtleControl = Color.primary.opacity(0.07)
  static let selectedSurface = accent.opacity(0.08)
  static let markerInk = Color(red: 0.16, green: 0.15, blue: 0.31)
}

enum TapMetrics {
  static let cardCornerRadius: CGFloat = 16
  static let compactCardCornerRadius: CGFloat = 14
  static let dockCornerRadius: CGFloat = 20
  static let controlCornerRadius: CGFloat = 8
  static let smallSpacing: CGFloat = 8
  static let mediumSpacing: CGFloat = 12
  static let largeSpacing: CGFloat = 16
  static let sectionSpacing: CGFloat = 22
  static let cardPadding: CGFloat = 16
  static let dockWidth: CGFloat = 286
  static let dockPadding: CGFloat = cardPadding
  static let floatingControlSize: CGFloat = 42
  static let primaryButtonHeight: CGFloat = 42
}

enum TapTypography {
  static let display = Font.system(size: 30, weight: .bold, design: .rounded)
  static let sectionTitle = Font.system(size: 18, weight: .semibold)
  static let cardTitle = Font.system(size: 16, weight: .semibold)
  static let body = Font.system(size: 14)
  static let detail = Font.system(size: 12)
  static let compact = Font.system(size: 11)
  static let caption = Font.system(size: 10)
  static let measurement = Font.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit()
}

struct TapSurfaceModifier: ViewModifier {
  var cornerRadius: CGFloat = TapMetrics.cardCornerRadius

  func body(content: Content) -> some View {
    content
      .background(TapPalette.surface, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .strokeBorder(TapPalette.border, lineWidth: 1)
      }
  }
}

extension View {
  func tapSurface(cornerRadius: CGFloat = TapMetrics.cardCornerRadius) -> some View {
    modifier(TapSurfaceModifier(cornerRadius: cornerRadius))
  }
}

struct TapDockControlButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled

  var cornerRadius: CGFloat = TapMetrics.controlCornerRadius
  var isCircular = false

  func makeBody(configuration: Configuration) -> some View {
    Group {
      if isCircular {
        configuration.label
          .background(TapPalette.subtleControl, in: Circle())
          .contentShape(Circle())
      } else {
        configuration.label
          .background(TapPalette.subtleControl, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
          .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
      }
    }
    .opacity(configuration.isPressed ? 0.72 : (isEnabled ? 1 : 0.45))
  }
}
