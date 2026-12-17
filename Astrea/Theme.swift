import SwiftUI

enum C {
    static let bg = Color(red: 2 / 255, green: 3 / 255, blue: 5 / 255)
    static let ink = Color(red: 0.957, green: 0.961, blue: 0.969)
    static let mute = Color(red: 0.584, green: 0.608, blue: 0.655)
    static let dim = Color(red: 0.49, green: 0.514, blue: 0.565)
    static let cream = Color(red: 0.953, green: 0.925, blue: 0.851)
    static let spectrum: [Color] = [
        Color(red: 1, green: 0.5, blue: 0.63), Color(red: 1, green: 0.81, blue: 0.47), Color(red: 0.59, green: 1, blue: 0.69),
        Color(red: 0.43, green: 0.84, blue: 1), Color(red: 0.59, green: 0.55, blue: 1), Color(red: 0.94, green: 0.55, blue: 1),
        Color(red: 1, green: 0.5, blue: 0.63),
    ]
    static let prism = LinearGradient(colors: [Color(red: 0.76, green: 0.72, blue: 1), Color(red: 0.56, green: 0.82, blue: 1),
                                                Color(red: 0.7, green: 0.95, blue: 0.83), Color(red: 1, green: 0.89, blue: 0.65)],
                                       startPoint: .leading, endPoint: .trailing)
}

enum F {
    static func plex(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let name: String
        switch weight {
        case .light, .thin, .ultraLight: name = "IBMPlexSansThai-Light"
        case .medium: name = "IBMPlexSansThai-Medium"
        case .semibold, .bold, .heavy, .black: name = "IBMPlexSansThai-SemiBold"
        default: name = "IBMPlexSansThai-Regular"
        }
        return .custom(name, size: size, relativeTo: .body)
    }
    static func trirong(_ size: CGFloat) -> Font { .custom("Trirong-LightItalic", size: size) }
}

/// Frosted glass with a thin prism-light rim.
struct Glass: ViewModifier {
    var radius: CGFloat = 16
    var rim: Double = 0.5
    var on = false
    func body(content: Content) -> some View {
        content
            .background(.ultraThinMaterial.opacity(0.9), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .background((on ? Color(red: 0.66, green: 0.72, blue: 1).opacity(0.2) : Color.black.opacity(0.35)), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(AngularGradient(colors: C.spectrum, center: .center).opacity(on ? 0.9 : rim), lineWidth: 1))
    }
}

struct Panel: ViewModifier {
    var radius: CGFloat = 22
    func body(content: Content) -> some View {
        content
            .background(LinearGradient(colors: [.white.opacity(0.045), .white.opacity(0.012)], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.white.opacity(0.085), lineWidth: 1))
    }
}

extension View {
    func glass(_ radius: CGFloat = 16, rim: Double = 0.5, on: Bool = false) -> some View { modifier(Glass(radius: radius, rim: rim, on: on)) }
    func panel(_ radius: CGFloat = 22) -> some View { modifier(Panel(radius: radius)) }
    func small(_ size: CGFloat = 13, _ color: Color = C.mute) -> some View { font(F.plex(size)).foregroundStyle(color) }
}

extension Double {
    var grouped: String { let f = NumberFormatter(); f.numberStyle = .decimal; f.maximumFractionDigits = 0; return f.string(from: NSNumber(value: self)) ?? "\(Int(self))" }
}
