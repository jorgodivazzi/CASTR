import SwiftUI
import UIKit

@MainActor
final class CASTRServices {
    static let shared = CASTRServices()
    let library = PodcastLibraryStore()
    let playback = PodcastPlaybackStore()
    let downloads = PodcastDownloads()
}

extension Notification.Name {
    static let castrDidResetLocalData = Notification.Name("castrDidResetLocalData")
}

@main
struct CASTRApp: App {
    @UIApplicationDelegateAdaptor(CASTRAppDelegate.self) private var appDelegate
    @StateObject private var library: PodcastLibraryStore
    @StateObject private var playback: PodcastPlaybackStore
    @StateObject private var downloads: PodcastDownloads
    @State private var resetIdentity = UUID()
    @State private var isShowingLaunchAnimation = true
    @State private var hasRecordedInitialAppOpen = false
    @Environment(\.scenePhase) private var scenePhase

    init() {
        LegacyCredentialPurge.runOnce()
        let services = CASTRServices.shared
        _library = StateObject(wrappedValue: services.library)
        _playback = StateObject(wrappedValue: services.playback)
        _downloads = StateObject(wrappedValue: services.downloads)
        PodcastEpisodeNotifications.shared.registerBackgroundRefresh()
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                CASTRTabView()
                    .id(resetIdentity)
                    .environmentObject(library)
                    .environmentObject(playback)
                    .environmentObject(downloads)
                    .tint(CASTRBrandPalette.lavender)
                    .preferredColorScheme(.dark)
                    .task {
                        guard !hasRecordedInitialAppOpen else { return }
                        playback.recordAppOpened()
                        hasRecordedInitialAppOpen = true
                    }
                    .onChange(of: scenePhase) { _, phase in
                        if phase == .background {
                            playback.savePlaybackState()
                            PodcastEpisodeNotifications.shared.scheduleNextBackgroundRefresh()
                        }
                        if phase == .active, hasRecordedInitialAppOpen { playback.recordAppOpened() }
                    }

                if isShowingLaunchAnimation {
                    CASTRLaunchAnimationView {
                        withAnimation(.easeOut(duration: 0.2)) {
                            isShowingLaunchAnimation = false
                        }
                    }
                    .transition(.opacity)
                    .zIndex(1)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .castrDidResetLocalData)) { _ in
                resetIdentity = UUID()
            }
        }
    }
}

private struct CASTRLaunchAnimationView: View {
    @State private var animationStartedAt: Date?

    let onFinished: () -> Void

    var body: some View {
        GeometryReader { geometry in
            let logoCanvasSize = min(geometry.size.width * 0.96, geometry.size.height * 0.7, 620)

            TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
                let elapsed = animationStartedAt.map { timeline.date.timeIntervalSince($0) } ?? 0
                let fillProgress = CGFloat(Self.ease(min(1, max(0, elapsed / 2.10))))
                let finalLogoOpacity = Self.ease((elapsed - 2.10) / 0.24)

                ZStack {
                    LinearGradient(
                        colors: [
                            Color(red: 0x24 / 255, green: 0x1C / 255, blue: 0x30 / 255),
                            Color(red: 0x19 / 255, green: 0x22 / 255, blue: 0x38 / 255),
                            Color(red: 0x08 / 255, green: 0x0F / 255, blue: 0x20 / 255)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    CASTRLaunchMark(progress: fillProgress)
                        .frame(width: logoCanvasSize, height: logoCanvasSize)
                        .opacity(1 - finalLogoOpacity)

                    Image("CASTRMark")
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: logoCanvasSize, height: logoCanvasSize)
                        .opacity(finalLogoOpacity)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .ignoresSafeArea()
        .task {
            animationStartedAt = Date()
            try? await Task.sleep(for: .milliseconds(2_900))
            guard !Task.isCancelled else { return }
            onFinished()
        }
    }

    private static func ease(_ value: Double) -> Double {
        let t = min(1, max(0, value))
        return t * t * (2 - t)
    }
}

private struct CASTRLaunchMark: View {
    let progress: CGFloat

    private let baseBlue = Color(red: 0x49 / 255, green: 0xB9 / 255, blue: 0xD0 / 255)
    private let signalPlum = Color(red: 0x5C / 255, green: 0x3B / 255, blue: 0x57 / 255)

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 1_024
            let groupTransform = CGAffineTransform(
                a: 1.2 * scale,
                b: 0,
                c: 0,
                d: 1.2 * scale,
                tx: -62.4 * scale,
                ty: -102.4 * scale
            )
            let cPath = Self.cPath.applying(groupTransform)
            let lineWidth = 64 * 1.2 * scale
            let lineStyle = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)

            context.stroke(cPath, with: .color(baseBlue), style: lineStyle)

            let finalGradient = Gradient(stops: [
                .init(color: Color(red: 0xC6 / 255, green: 0xA6 / 255, blue: 0xC2 / 255), location: 0),
                .init(color: signalPlum, location: 0.53),
                .init(color: baseBlue, location: 1)
            ])
            context.stroke(
                cPath.trimmedPath(from: 0, to: progress),
                with: .linearGradient(
                    finalGradient,
                    startPoint: CGPoint(x: 358.2 * scale, y: 291.2 * scale),
                    endPoint: CGPoint(x: 733.1 * scale, y: 732.8 * scale)
                ),
                style: lineStyle
            )

            var signal = Path()
            signal.move(to: CGPoint(x: 629, y: 512))
            signal.addLine(to: CGPoint(x: 711, y: 512))
            context.stroke(
                signal.applying(groupTransform),
                with: .color(signalPlum),
                style: StrokeStyle(lineWidth: 28 * 1.2 * scale, lineCap: .round)
            )
        }
    }

    private static let cPath: Path = {
        let radius = 230.0
        let halfChord = (675.0 - 349.0) / 2
        let center = CGPoint(
            x: 660 - sqrt(radius * radius - halfChord * halfChord),
            y: (349 + 675) / 2
        )
        let startAngle = atan2(349 - center.y, 660 - center.x)
        let endAngle = atan2(675 - center.y, 660 - center.x) - 2 * .pi
        let segmentAngle = (endAngle - startAngle) / 3
        let controlScale: Double = (4.0 / 3.0) * tan(Swift.abs(segmentAngle) / 4.0) * radius

        func point(at angle: Double) -> CGPoint {
            CGPoint(
                x: center.x + radius * cos(angle),
                y: center.y + radius * sin(angle)
            )
        }

        func tangent(at angle: Double) -> CGPoint {
            CGPoint(
                x: controlScale * sin(angle),
                y: -controlScale * cos(angle)
            )
        }

        var path = Path()
        path.move(to: CGPoint(x: 660, y: 349))

        for segment in 0..<3 {
            let a0 = startAngle + Double(segment) * segmentAngle
            let a1 = a0 + segmentAngle
            let p0 = point(at: a0)
            let p1 = point(at: a1)
            let t0 = tangent(at: a0)
            let t1 = tangent(at: a1)
            path.addCurve(
                to: p1,
                control1: CGPoint(x: p0.x + t0.x, y: p0.y + t0.y),
                control2: CGPoint(x: p1.x - t1.x, y: p1.y - t1.y)
            )
        }

        return path
    }()
}
