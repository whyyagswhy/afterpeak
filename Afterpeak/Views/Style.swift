import SwiftUI

// Use the property wrapper with both compilers. The standalone Command Line
// Tools can include SwiftUI without Xcode's State macro plugin.
typealias ViewState<Value> = SwiftUI.State<Value>

extension Color {
    init(rgb value: Int) {
        self.init(.sRGB, red: Double(value >> 16) / 255,
                  green: Double((value >> 8) & 255) / 255,
                  blue: Double(value & 255) / 255, opacity: 1)
    }
}

struct Ink {
    let dark: Bool
    var stock: Color { Color(rgb: dark ? 0x1a1d1e : 0xf7f5ed) }
    var primary: Color { Color(rgb: dark ? 0xf5f2e7 : 0x202b2c) }
    var secondary: Color { Color(rgb: dark ? 0xb1bab8 : 0x52615e) }
    var accent: Color { Color(rgb: dark ? 0xff9465 : 0xb93a14) }
    var marker: Color { Color(rgb: dark ? 0xff8550 : 0xd84414) }
    var rule: Color { primary.opacity(dark ? 0.20 : 0.19) }
    var highlight: Color { primary.opacity(dark ? 0.09 : 0.065) }
    var selection: Color { Color(rgb: dark ? 0x484e4e : 0xfffefa) }
    var ramp: [Color] { [0x114a4f,0x1f8677,0x88b069,0xfdc743,0xf55c22,0xd62d12].map(Color.init(rgb:)) }
}

struct Ridge: View {
    var body: some View {
        Canvas { context, size in
            for i in 0...2 {
                let y = size.height * Double(i) * 0.238 + 1.5
                var path = Path()
                path.move(to: CGPoint(x: 1.5, y: y + 0.44 * size.height))
                path.addLine(to: CGPoint(x: 0.495 * size.width, y: y))
                path.addLine(to: CGPoint(x: size.width - 1.5, y: y + size.height * 0.29))
                context.stroke(path, with: .foreground, style: .init(lineWidth: size.height * 0.118,
                                                                      lineCap: .round, lineJoin: .round))
            }
        }
        .accessibilityHidden(true)
    }
}

struct LabelType: ViewModifier {
    func body(content: Content) -> some View {
        content.font(.system(size: 11, weight: .semibold, design: .monospaced)).tracking(1.15).textCase(.uppercase)
    }
}

extension View {
    func captionType() -> some View { modifier(LabelType()) }
}

struct QuietButton: ButtonStyle {
    let ink: Ink
    var inset: CGFloat = 9
    func makeBody(configuration: Configuration) -> some View {
        HoverButton(configuration: configuration, ink: ink, inset: inset)
    }
    struct HoverButton: View {
        let configuration: ButtonStyleConfiguration
        let ink: Ink
        let inset: CGFloat
        @ViewState private var hover = false
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .font(.system(size: 13, weight: .medium))
                .padding(.horizontal, inset)
                .frame(minHeight: 30)
                .background(RoundedRectangle(cornerRadius: 7)
                    .fill(ink.primary.opacity(configuration.isPressed ? 0.16 : hover && enabled ? 0.08 : 0)))
                .contentShape(Rectangle())
                .opacity(enabled ? 1 : 0.43)
                .onHover { hover = $0 }
        }
    }
}

struct Rule: View {
    let ink: Ink
    var body: some View { ink.rule.frame(height: 1).accessibilityHidden(true) }
}
