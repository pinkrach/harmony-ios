import SwiftUI

// The app's layers, matching how iOS uses Liquid Glass:
// - Glass for controls that float over content (tab bar, bottom actions, toggles, toolbar chips).
// - Clean white cards for content.
// - Chunky 3D buttons only for the one main action on a screen.
// - Pip, haptics and motion for the fun.

// MARK: - Background

/// A soft lavender wash with two blurred color blobs, so glass has something to show through.
struct HarmonyBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color.brandSoft, Color.canvas, Color.canvas], startPoint: .top, endPoint: .bottom)
            Circle()
                .fill(Color.butter.opacity(0.22))
                .frame(width: 320, height: 320)
                .blur(radius: 90)
                .offset(x: 160, y: -260)
            Circle()
                .fill(Color.sky.opacity(0.14))
                .frame(width: 360, height: 360)
                .blur(radius: 110)
                .offset(x: -170, y: 320)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

// MARK: - Glass buttons

/// A floating glass capsule button. Give it a tint for the main action in a bar.
struct GlassPillButtonStyle: ButtonStyle {
    var tint: Color? = nil
    var label: Color = .ink
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(compact ? .subheadline : .body, design: .rounded, weight: .bold))
            .foregroundStyle(label)
            .padding(.horizontal, compact ? 14 : 20)
            .padding(.vertical, compact ? 8 : 13)
            .glassEffect(tint.map { Glass.regular.tint($0).interactive() } ?? Glass.regular.interactive(), in: .capsule)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(duration: 0.22, bounce: 0.5), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == GlassPillButtonStyle {
    /// Clear glass, for secondary actions.
    static var glassPill: GlassPillButtonStyle { GlassPillButtonStyle(label: .brand) }
    /// Butter-tinted glass, for the main action in a floating bar.
    static var glassPillPrimary: GlassPillButtonStyle { GlassPillButtonStyle(tint: Color.butter.opacity(0.9), label: .black.opacity(0.85)) }
    /// Rose-tinted glass, for complaints.
    static var glassPillRose: GlassPillButtonStyle { GlassPillButtonStyle(tint: Color.rose.opacity(0.85), label: .white) }
}

/// Floating buttons at the bottom of a screen, sitting on glass like the tab bar.
struct GlassActionBar<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        GlassEffectContainer(spacing: 14) {
            HStack(spacing: 12) { content }
        }
        .padding(.horizontal)
        .padding(.bottom, 6)
    }
}

// MARK: - Glass segmented control

struct SegmentOption<Value: Hashable>: Identifiable {
    var value: Value
    var title: String
    var id: Value { value }
}

/// A glass capsule with a highlight that slides to the chosen option.
struct GlassSegmented<Value: Hashable>: View {
    @Binding var selection: Value
    var options: [SegmentOption<Value>]
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options) { option in
                let selected = option.value == selection
                Button {
                    withAnimation(.bouncy(duration: 0.35)) { selection = option.value }
                } label: {
                    Text(option.title)
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(selected ? Color.brand : Color.inkMuted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(Color.surface)
                                    .shadow(color: Color.brandDeep.opacity(0.12), radius: 6, y: 2)
                                    .matchedGeometryEffect(id: "highlight", in: highlight)
                            }
                        }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .glassEffect(.regular, in: .capsule)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

// MARK: - Streak

/// "🔥 3" in the toolbar: how many turns in a row you finished your slice of the wheel.
struct StreakChip: View {
    var count: Int
    var unit: String

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "flame.fill")
                .foregroundStyle(count > 0 ? Color.peach : Color.inkMuted)
                .symbolEffect(.bounce, value: count)
            Text("\(count)")
                .font(.system(.subheadline, design: .rounded, weight: .heavy))
                .foregroundStyle(Color.ink)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(count)-\(unit) streak")
    }
}

// MARK: - Celebration

/// A short burst of confetti in the household's colors. Change `trigger` to fire it.
struct ConfettiBurst: View {
    var trigger: Int

    @State private var start: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let colors: [Color] = [.brand, .butter, .rose, .sky, .leaf, .peach]
    private let pieces = 70
    private let duration = 2.4

    var body: some View {
        TimelineView(.animation(paused: start == nil)) { timeline in
            Canvas { context, size in
                guard let start else { return }
                let t = timeline.date.timeIntervalSince(start)
                guard t < duration else { return }
                for i in 0..<pieces {
                    // Stable pseudo-random values per piece.
                    let seed = Double(i) * 12.9898
                    let r1 = abs(sin(seed) * 43758.5453).truncatingRemainder(dividingBy: 1)
                    let r2 = abs(sin(seed * 1.7) * 24634.6345).truncatingRemainder(dividingBy: 1)
                    let r3 = abs(sin(seed * 2.3) * 11234.1234).truncatingRemainder(dividingBy: 1)
                    let x = size.width * r1 + sin(t * 3 + seed) * 18
                    let y = -20 + (size.height * 0.9) * (t / duration) * (0.6 + r2 * 0.8) + 60 * r3
                    let angle = Angle.radians(t * (2 + r2 * 4) + seed)
                    var piece = context
                    piece.opacity = 1 - max(0, t - duration + 0.6) / 0.6
                    piece.translateBy(x: x, y: y)
                    piece.rotate(by: angle)
                    let rect = CGRect(x: -4, y: -7, width: 8, height: 14 * (0.5 + r3 * 0.5))
                    piece.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(colors[i % colors.count]))
                }
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
        .onChange(of: trigger) {
            guard !reduceMotion else { return }
            start = .now
            Task {
                try? await Task.sleep(for: .seconds(duration))
                start = nil
            }
        }
        .accessibilityHidden(true)
    }
}
