import AVFoundation
import SwiftUI
import UIKit

/// December 13, 2026 in Denver. McKenna and Leon only.
enum BirthdayShowGate {
    private static let seenKey = "birthdayShow.2026-12-13.seen"
    private static let encoreKey = "birthdayShow.2026-12-13.encore"
    private static let audience: Set<String> = [
        "mckenna@sadiemarie.co",
        "lj.buchmiller@gmail.com",
    ]

    static func isAudience(_ email: String?) -> Bool {
        guard let email else { return false }
        let normalized = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return audience.contains(normalized)
    }

    static func isBirthday(_ date: Date = Date()) -> Bool {
        #if DEBUG
        // A local developer run can preview the show tonight. Release
        // builds still wait for December 13, 2026 in Denver.
        return true
        #else
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Denver") ?? .current
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return parts.year == 2026 && parts.month == 12 && parts.day == 13
        #endif
    }

    static var hasPlayed: Bool {
        UserDefaults.standard.bool(forKey: seenKey)
    }

    static func markPlayed() {
        UserDefaults.standard.set(true, forKey: seenKey)
    }

    static var hasSeenEncore: Bool {
        UserDefaults.standard.bool(forKey: encoreKey)
    }

    static func markEncoreSeen() {
        UserDefaults.standard.set(true, forKey: encoreKey)
    }
}

enum BirthdayMoment {
    case main
    case awaitingTap
    case encore
}

enum BirthdayPart {
    case main
    case encore

    var resource: String {
        switch self {
        case .main: return "BirthdayChorus"
        case .encore: return "BirthdayEncore"
        }
    }

    var length: TimeInterval {
        switch self {
        case .main: return 31.06
        case .encore: return 8.18
        }
    }

    /// Fade the last stretch so the clip does not stop cold.
    var fadeLast: TimeInterval {
        switch self {
        case .main: return 1.35
        case .encore: return 0.85
        }
    }

    /// The first song eases in. The surprise starts at full volume.
    var fadeIn: TimeInterval {
        switch self {
        case .main: return 3.2
        case .encore: return 0
        }
    }
}

/// Plays even when the mute switch is on, then fades the ending.
@MainActor
private enum BirthdayTrack {
    private static var player: AVAudioPlayer?
    private static var fadeTask: Task<Void, Never>?

    static func start(_ part: BirthdayPart) {
        stop()
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
        guard let url = Bundle.main.url(forResource: part.resource, withExtension: "mp3") else {
            return
        }
        guard let player = try? AVAudioPlayer(contentsOf: url) else { return }
        player.volume = part.fadeIn > 0 ? 0 : 1
        player.prepareToPlay()
        player.play()
        self.player = player
        let fadeIn = part.fadeIn
        let fadeLast = part.fadeLast
        let duration = player.duration
        fadeTask = Task { @MainActor in
            if fadeIn > 0 {
                let steps = 24
                let step = fadeIn / Double(steps)
                for index in 1...steps {
                    try? await Task.sleep(for: .seconds(step))
                    guard !Task.isCancelled else { return }
                    self.player?.volume = Float(Double(index) / Double(steps))
                }
            }
            let fadeAt = max(0, duration - fadeLast - fadeIn)
            try? await Task.sleep(for: .seconds(fadeAt))
            guard !Task.isCancelled else { return }
            let steps = 24
            let step = fadeLast / Double(steps)
            for index in 1...steps {
                try? await Task.sleep(for: .seconds(step))
                guard !Task.isCancelled else { return }
                self.player?.volume = Float(max(0, 1 - Double(index) / Double(steps)))
            }
        }
    }

    static func stop() {
        fadeTask?.cancel()
        fadeTask = nil
        player?.stop()
        player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }
}

/// About thirty seconds of fireworks, balloons, and confetti on the chorus beat.
/// The first play cannot be skipped. Later plays end on one tap.
struct BirthdayShow: View {
    var part: BirthdayPart
    var canSkip: Bool
    var onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startedAt = Date()

    /// Measured from the chorus clip: a kick every 0.48s, starting at 0.16s.
    private static let beatStart: TimeInterval = 0.16
    private static let beatInterval: TimeInterval = 0.48

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let elapsed = timeline.date.timeIntervalSince(startedAt)
            let lead: TimeInterval = part == .encore ? 1.4 : 0
            let intensity = buildup(elapsed)
            ZStack {
                Color.black.opacity(0.72)
                    .ignoresSafeArea()

                if !reduceMotion {
                    Canvas { context, size in
                        let clock = elapsed + lead
                        drawBalloons(in: context, size: size, elapsed: clock, intensity: intensity)
                        drawConfetti(in: context, size: size, elapsed: clock, intensity: intensity)
                        drawFireworks(in: context, size: size, elapsed: clock, intensity: intensity)
                    }
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                }

                nameFireworks(elapsed: elapsed + (part == .encore ? 0.55 : 0))
                    .allowsHitTesting(false)

                if canSkip {
                    VStack {
                        Spacer()
                        Text("Tap to continue")
                            .font(AdminTheme.fontAdminSans(size: 13, weight: .medium))
                            .foregroundStyle(Color(red: 0.99, green: 0.96, blue: 0.91).opacity(0.82))
                            .padding(.bottom, 36)
                    }
                    .allowsHitTesting(false)
                }
            }
            .opacity(curtain(elapsed))
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard canSkip else { return }
            BirthdayTrack.stop()
            onFinished()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Happy birthday, McKenna")
        .accessibilityAddTraits(canSkip ? .isButton : AccessibilityTraits())
        .accessibilityHint(canSkip ? "Tap to continue" : "")
        .onAppear {
            BirthdayTrack.start(part)
            if part == .encore {
                UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            }
        }
        .onDisappear { BirthdayTrack.stop() }
        .task {
            try? await Task.sleep(for: .seconds(part.length))
            guard !Task.isCancelled else { return }
            onFinished()
        }
        .task {
            guard !reduceMotion else { return }
            let clock = Date()
            var beat = part == .encore ? -1 : 0
            while true {
                let time = Self.beatStart + Double(beat) * Self.beatInterval
                if time > part.length { return }
                let wait = time - Date().timeIntervalSince(clock)
                if wait > 0 {
                    try? await Task.sleep(for: .seconds(wait))
                }
                guard !Task.isCancelled else { return }
                let style: UIImpactFeedbackGenerator.FeedbackStyle = beat.isMultiple(of: 4) ? .heavy : .light
                UIImpactFeedbackGenerator(style: style).impactOccurred()
                beat += 1
            }
        }
    }

    /// Names keep bursting on the downbeat until the song itself is over.
    private var burstCount: Int {
        let spacing = Self.beatInterval * 4
        return max(Int(((part.length - Self.beatStart) / spacing).rounded(.up)) + 1, 1)
    }

    /// The first show fills in. The surprise is already at full strength.
    private func buildup(_ elapsed: TimeInterval) -> Double {
        guard part == .main else { return 1 }
        let rise = min(1, max(0, elapsed / part.fadeIn))
        return rise * rise * (3 - 2 * rise)
    }

    private func curtain(_ elapsed: TimeInterval) -> Double {
        let fadeIn = part == .encore ? 1.0 : buildup(elapsed)
        let fadeStart = part.length - part.fadeLast
        let fadeOut = elapsed <= fadeStart ? 1.0 : max(0, 1 - (elapsed - fadeStart) / part.fadeLast)
        return fadeIn * fadeOut
    }

    private func nameFireworks(elapsed: TimeInterval) -> some View {
        ZStack {
            ForEach(0..<burstCount, id: \.self) { burst in
                let start = Self.beatStart + Double(burst * 4) * Self.beatInterval
                let age = elapsed - start
                let visible = age >= 0 && age < 1.6
                let color = Self.palette[burst % Self.palette.count]
                if burst % 3 == 2 {
                    VStack(spacing: -6) {
                        Text("HAPPY")
                        Text("BIRTHDAY")
                    }
                    .font(AdminTheme.fontAdminSerif(size: 78))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(color)
                    .shadow(color: color.opacity(0.55), radius: 16)
                    .scaleEffect(visible ? 0.22 + min(age, 1.6) / 1.6 * 2.6 : 0.15)
                    .opacity(visible ? 1 - age / 1.6 : 0)
                } else {
                    ForEach(0..<3, id: \.self) { copy in
                        let slot = burst * 3 + copy
                        let wordColor = mckennaColor(burst: burst, copy: copy)
                        Text("McKenna")
                            .font(AdminTheme.fontAdminSerif(size: 52 + CGFloat(unit(slot + 2) * 26)))
                            .foregroundStyle(wordColor)
                            .shadow(color: wordColor.opacity(0.55), radius: 12)
                            .rotationEffect(.degrees(nameAngle(slot)))
                            .scaleEffect(visible ? 0.28 + min(age, 1.6) / 1.6 * 2.3 : 0.2)
                            .opacity(visible ? 1 - age / 1.6 : 0)
                            .offset(x: nameX(slot), y: nameY(slot))
                    }
                }
            }
        }
    }

    private func mckennaColor(burst: Int, copy: Int) -> Color {
        let start = Int(unit(burst + 40) * Double(Self.palette.count))
        return Self.palette[(start + copy * 3) % Self.palette.count]
    }

    private func nameAngle(_ slot: Int) -> Double {
        let tilt = (unit(slot + 21) - 0.5) * 150
        let flip = unit(slot + 9)
        let lean = (unit(slot + 30) - 0.5) * 36
        if flip > 0.86 { return 180 + lean }
        if flip < 0.10 { return -180 + lean }
        return tilt
    }

    private func nameX(_ slot: Int) -> CGFloat {
        CGFloat((unit(slot + 4) - 0.5) * 200)
    }

    private func nameY(_ slot: Int) -> CGFloat {
        CGFloat((unit(slot + 8) - 0.5) * 320)
    }

    private static let palette: [Color] = [
        Color(red: 1.0, green: 0.82, blue: 0.18),
        Color(red: 1.0, green: 0.28, blue: 0.55),
        Color(red: 0.48, green: 0.32, blue: 0.98),
        Color(red: 0.15, green: 0.78, blue: 0.98),
        Color(red: 0.42, green: 0.88, blue: 0.34),
        Color(red: 1.0, green: 0.48, blue: 0.12),
        Color(red: 0.96, green: 0.22, blue: 0.32),
        Color(red: 0.70, green: 0.38, blue: 0.98),
    ]

    private func drawBalloons(in context: GraphicsContext, size: CGSize, elapsed: TimeInterval, intensity: Double) {
        let pulse = 1 + 0.1 * sin(elapsed / Self.beatInterval * Double.pi * 2)
        for index in 0..<40 {
            if unit(index + 19) > intensity { continue }
            let span = 2.8 + unit(index) * 4.4
            let delay = unit(index + 3) * 1.6
            let age = elapsed - delay
            guard age > 0 else { continue }
            let local = age.truncatingRemainder(dividingBy: span)
            let rise = local / span
            let sway = sin(local * (3.2 + unit(index + 7) * 5) + Double(index))
            let drift = (unit(index + 11) - 0.5) * local * 55
            let x = size.width * CGFloat(unit(index + 2))
                + CGFloat(sway * (28 + unit(index + 5) * 70) + drift)
            let y = size.height + 80 - CGFloat(rise) * (size.height + 200)
            let scale = (0.45 + unit(index + 6) * 1.5) * pulse
            let width = CGFloat(26 * scale)
            let height = CGFloat(34 * scale)
            let rect = CGRect(x: x, y: y, width: width, height: height)
            let color = Self.palette[index % Self.palette.count]
            context.fill(Path(ellipseIn: rect), with: .color(color))
            let shine = CGRect(x: x + width * 0.22, y: y + height * 0.16, width: width * 0.22, height: height * 0.28)
            context.fill(Path(ellipseIn: shine), with: .color(.white.opacity(0.5)))
            var string = Path()
            string.move(to: CGPoint(x: x + width / 2, y: y + height))
            string.addQuadCurve(
                to: CGPoint(x: x + width / 2 + CGFloat(sin(local * 8) * 10), y: y + height + 26),
                control: CGPoint(x: x + width / 2 + 8, y: y + height + 12)
            )
            context.stroke(string, with: .color(.white.opacity(0.8)), lineWidth: 1.2)
        }
    }

    private func drawConfetti(in context: GraphicsContext, size: CGSize, elapsed: TimeInterval, intensity: Double) {
        let beatPhase = max(0, elapsed - Self.beatStart) / Self.beatInterval
        let kick = max(0, 1 - (beatPhase - floor(beatPhase)) / 0.18)
        for index in 0..<150 {
            if unit(index + 23) > max(intensity, 0.08) { continue }
            let cycle = 2.6
            let offset = unit(index) * cycle
            let local = (elapsed + offset).truncatingRemainder(dividingBy: cycle)
            let drift = sin(local * 6 + Double(index)) * (18 + 10 * kick)
            let x = size.width * CGFloat(unit(index + 17)) + CGFloat(drift)
            let y = CGFloat(-20) + CGFloat(local / cycle) * (size.height + 50)
            let color = Self.palette[index % Self.palette.count]
            context.drawLayer { layer in
                layer.translateBy(x: x, y: y)
                layer.rotate(by: .radians(local * 8 + Double(index)))
                let piece = CGRect(x: -6, y: -2.5, width: 12, height: 5)
                layer.fill(Path(piece), with: .color(color))
            }
        }
    }

    private func drawFireworks(in context: GraphicsContext, size: CGSize, elapsed: TimeInterval, intensity: Double) {
        let spots: [(x: CGFloat, y: CGFloat)] = [
            (0.50, 0.46), (0.32, 0.42), (0.68, 0.50),
            (0.50, 0.58), (0.24, 0.52), (0.76, 0.40),
            (0.42, 0.36), (0.58, 0.54),
        ]
        guard elapsed >= Self.beatStart - 0.5 else { return }
        let latest = Int((elapsed - Self.beatStart) / Self.beatInterval)
        let first = max(-2, latest - 8)
        if first > latest { return }
        for beat in first...latest {
            let burst = Self.beatStart + Double(beat) * Self.beatInterval
            let age = elapsed - burst
            let downbeat = beat.isMultiple(of: 4)
            let life = downbeat ? 1.25 : 0.62
            guard age >= 0, age < life else { continue }
            let spot = spots[abs(beat) % spots.count]
            let origin = CGPoint(x: size.width * spot.x, y: size.height * spot.y)
            let fade = 1 - age / life
            let color = Self.palette[abs(beat) % Self.palette.count]
            if age < 0.14 {
                let flash = CGRect(x: origin.x - 22, y: origin.y - 22, width: 44, height: 44)
                context.fill(Path(ellipseIn: flash), with: .color(.white.opacity(0.92)))
            }
            let count = Int(Double(downbeat ? 96 : 44) * (0.4 + 0.6 * intensity))
            let dotSize: CGFloat = (downbeat ? 11 : 7.5) * (0.45 + 0.55 * intensity)
            for spark in 0..<count {
                let angle = (Double(spark) / Double(max(count, 1))) * Double.pi * 2 + Double(beat) * 0.35
                let speed = ((downbeat ? 260.0 : 150.0) + unit(spark + beat * 5) * (downbeat ? 220 : 110)) * (0.45 + 0.55 * intensity)
                let x = origin.x + CGFloat(cos(angle) * speed * age)
                let y = origin.y + CGFloat(sin(angle) * speed * age + (downbeat ? 36 : 18) * age * age)
                let dot = CGRect(x: x - dotSize / 2, y: y - dotSize / 2, width: dotSize, height: dotSize)
                context.fill(Path(ellipseIn: dot), with: .color(color.opacity(fade)))
            }
        }
    }

    private func unit(_ index: Int) -> Double {
        let value = sin(Double(index) * 12.9898) * 43758.5453
        return value - floor(value)
    }
}
