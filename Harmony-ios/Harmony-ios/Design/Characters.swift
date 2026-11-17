import SwiftUI

/// A roommate's colored circle with their initial.
struct AvatarView: View {
    var roommate: Roommate?
    var size: CGFloat = 36

    var body: some View {
        ZStack {
            Circle().fill(roommate.map { Color(hex: $0.colorHex) } ?? Color.hairline)
            Text(roommate?.initials ?? "?")
                .font(.system(size: size * 0.42, weight: .heavy, design: .rounded))
                .foregroundStyle(.black.opacity(0.7))
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(.white.opacity(0.8), lineWidth: size > 30 ? 2 : 1))
        .opacity(roommate?.isFormer == true ? 0.5 : 1)
        .accessibilityLabel(roommate?.name ?? "Nobody")
    }
}

/// Pip's mood follows the household's zone.
enum PipMood {
    case cheer, happy, grumpy

    init(_ zone: Zone) {
        switch zone {
        case .thriving: self = .cheer
        case .gettingThere: self = .happy
        case .needsLove: self = .grumpy
        }
    }

    var image: ImageResource {
        switch self {
        case .cheer: .pipWave
        case .happy: .pipFront
        case .grumpy: .pipGrumpy
        }
    }
}

/// Pip, Harmony's clay house mascot. Tap to make Pip hop.
struct PipView: View {
    var mood: PipMood = .happy
    var size: CGFloat = 80
    /// Change this to make Pip hop, for example when a chore gets done.
    var hopTrigger = 0
    var onTap: (() -> Void)? = nil

    @State private var hops = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let still = reduceMotion
        Image(mood.image)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size * 540 / 630)
            .keyframeAnimator(initialValue: 0.0, trigger: hops) { content, lift in
                content.offset(y: still ? 0 : -lift)
            } keyframes: { _ in
                KeyframeTrack {
                    SpringKeyframe(18, duration: 0.18)
                    SpringKeyframe(0, duration: 0.35, spring: .bouncy)
                }
            }
            .onTapGesture {
                hops += 1
                onTap?()
            }
            .onChange(of: hopTrigger) { hops += 1 }
            .accessibilityElement()
            .accessibilityLabel("Pip, the Harmony mascot")
            .accessibilityAddTraits(onTap == nil ? [] : .isButton)
    }
}

/// The living room photo that gets cleaner as chores get done, with Pip on the rug.
struct RoomSceneView: View {
    var done: Int
    var total: Int
    var phrase: String
    var onTapPip: () -> Void = {}

    private var left: Int { max(0, total - done) }

    /// Lived-in until most of your chores are done, then clean. The web's "dirty" photo (stains and clutter)
    /// was dropped: most people would see it most of the time, and it made the app feel grim.
    private var photo: ImageResource {
        guard total > 0, left > 0 else { return .roomClean }
        return Double(left) / Double(total) > 1.0 / 3.0 ? .roomMedium : .roomClean
    }

    private var mood: PipMood {
        guard total > 0 else { return .cheer }
        let progress = Double(done) / Double(total)
        if progress >= 1 { return .cheer }
        if progress < 0.35 { return .grumpy }
        return .happy
    }

    var body: some View {
        Image(photo)
            .resizable()
            .scaledToFill()
            .frame(minHeight: 180, maxHeight: 260)
            .clipped()
            .overlay(alignment: .bottomLeading) {
                HStack(alignment: .top, spacing: -6) {
                    PipView(mood: mood, size: 92, hopTrigger: done, onTap: onTapPip)
                    SpeechBubble(text: phrase)
                        .frame(maxWidth: 230, alignment: .leading)
                        .offset(y: 4)
                }
                .padding(12)
            }
            .clipShape(.rect(cornerRadius: 18))
            .animation(.easeInOut(duration: 0.4), value: photo)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Living room, \(done) of \(total) of your chores done")
    }
}

#Preview {
    VStack(spacing: 20) {
        RoomSceneView(done: 1, total: 6, phrase: "That trash is not going to take itself out, you know.")
        HStack { PipView(mood: .cheer); PipView(mood: .happy); PipView(mood: .grumpy) }
    }
    .padding()
    .background(Color.canvas)
}
