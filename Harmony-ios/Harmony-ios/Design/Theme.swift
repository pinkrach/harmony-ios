import SwiftUI

// Colors live in Assets.xcassets (each one has a light and a dark version), so
// `Color.brand`, `.butter`, `.ink` and so on come from Xcode's generated asset symbols.
// The values were taken from the web prototype's CSS.

extension Color {
    /// For roommate colors, which are stored as data ("3BB2FF").
    init(hex: String) {
        let value = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

extension EventColor {
    var color: Color {
        switch self {
        case .brand: .brand
        case .butter: .butterDeep
        case .sky: .sky
        case .rose: .rose
        case .leaf: .leaf
        }
    }

    var title: String {
        switch self {
        case .brand: "Lavender"
        case .butter: "Butter"
        case .sky: "Sky"
        case .rose: "Rose"
        case .leaf: "Leaf"
        }
    }
}

extension Zone {
    var color: Color {
        switch self {
        case .needsLove: .rose
        case .gettingThere: .butterDeep
        case .thriving: .leaf
        }
    }
}

extension Decimal {
    var dollars: String { formatted(.currency(code: "USD")) }
}

// MARK: - Cards

struct CardModifier: ViewModifier {
    var tint: Color = .surface
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tint, in: .rect(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.hairline))
    }
}

extension View {
    func card(tint: Color = .surface, padding: CGFloat = 16) -> some View {
        modifier(CardModifier(tint: tint, padding: padding))
    }

    /// A soft fade behind bottom buttons so list rows don't show through them.
    func bottomBarFade() -> some View {
        padding(.top, 24)
            .background(
                LinearGradient(colors: [Color.canvas.opacity(0), Color.canvas.opacity(0.95), Color.canvas],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
            )
    }

    /// Big rounded headings, like Fredoka on the web.
    func headline(_ style: Font.TextStyle = .title2) -> some View {
        font(.system(style, design: .rounded, weight: .bold))
    }
}

// MARK: - Buttons

/// The web prototype's chunky button: a solid face sitting on a darker ledge that presses down.
struct ChunkyButtonStyle: ButtonStyle {
    var face: Color = .butter
    var ledge: Color = .butterDeep
    var text: Color = .black.opacity(0.85)
    var fullWidth = false

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .font(.system(.body, design: .rounded, weight: .bold))
            .foregroundStyle(text)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(face, in: .rect(cornerRadius: 16))
            .background(ledge, in: .rect(cornerRadius: 16).offset(y: pressed ? 1 : 4))
            .offset(y: pressed ? 3 : 0)
            .padding(.bottom, 4)
            .animation(.spring(duration: 0.18), value: pressed)
    }
}

extension ButtonStyle where Self == ChunkyButtonStyle {
    static var chunky: ChunkyButtonStyle { ChunkyButtonStyle() }
    static var chunkyBrand: ChunkyButtonStyle { ChunkyButtonStyle(face: .brand, ledge: .brandDeep, text: .white) }
    static var chunkyRose: ChunkyButtonStyle { ChunkyButtonStyle(face: .rose, ledge: .roseDeep, text: .white) }
}

/// The small pill buttons on notifications ("Accept", "Decline").
struct PillButtonStyle: ButtonStyle {
    var filled = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.subheadline, design: .rounded, weight: .bold))
            .foregroundStyle(filled ? Color.white : Color.brand)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(filled ? Color.brand : Color.brandSoft, in: .capsule)
            .overlay(Capsule().strokeBorder(Color.brand.opacity(filled ? 0 : 0.4)))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static var pill: PillButtonStyle { PillButtonStyle() }
    static var pillOutline: PillButtonStyle { PillButtonStyle(filled: false) }
}

// MARK: - Small pieces

struct SectionHeader: View {
    var title: String
    var count: Int? = nil

    var body: some View {
        HStack {
            Text(title).headline(.title3)
            Spacer()
            if let count, count > 0 {
                Text("\(count)")
                    .font(.system(.footnote, design: .rounded, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.brand, in: .capsule)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A chore's icon on a soft tile. Every chore and wheel chore uses this, so there's one icon style.
struct ChoreIcon: View {
    var symbol: String
    var tint: Color = .brand
    var size: CGFloat = 34

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.13), in: .rect(cornerRadius: size * 0.3))
            .accessibilityHidden(true)
    }
}

/// A small, calm marker for something late or overdue. The card around it stays white,
/// so a busy week doesn't turn the whole screen red.
struct LateTag: View {
    var text = "Late"

    var body: some View {
        Text(text)
            .font(.caption.weight(.heavy))
            .foregroundStyle(Color.roseDeep)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Color.roseSoft, in: .capsule)
    }
}

/// A thin progress bar.
struct ProgressRail: View {
    var value: Double
    var tint: Color = .leaf

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.hairline)
                Capsule().fill(tint).frame(width: max(8, geo.size.width * min(1, max(0, value))))
            }
        }
        .frame(height: 8)
        .accessibilityElement()
        .accessibilityValue("\(Int(value * 100)) percent")
    }
}

/// The round check used on chores, wheel chores and supplies.
struct CheckCircle: View {
    var isOn: Bool
    var tint: Color = .leaf

    var body: some View {
        ZStack {
            Circle().strokeBorder(isOn ? tint : Color.hairline, lineWidth: 2.5)
                .background(Circle().fill(isOn ? tint : Color.surface))
            if isOn {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(.white)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(width: 30, height: 30)
        .animation(.spring(duration: 0.25, bounce: 0.5), value: isOn)
    }
}

/// A rounded speech bubble with a tail pointing down-left, for Pip.
struct SpeechBubble: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.system(.subheadline, design: .rounded, weight: .semibold))
            .foregroundStyle(Color.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.surface, in: .rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.hairline))
            .shadow(color: .black.opacity(0.08), radius: 6, y: 3)
    }
}
