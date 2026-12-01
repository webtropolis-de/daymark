import AppKit
import ImageIO
import SwiftUI

enum DaymarkMotion: String, Equatable {
    case daylight, celebration

    var still: NSImage? {
        guard let url = resource(extension: "png") else { return nil }
        return NSImage(contentsOf: url)
    }

    func resource(extension fileExtension: String) -> URL? {
        Bundle.main.url(forResource: rawValue, withExtension: fileExtension, subdirectory: "Animations")
    }
}

struct DaymarkAnimation: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var playback: MotionPlayback?

    let motion: DaymarkMotion
    let playID: Int

    init(_ motion: DaymarkMotion, playID: Int = 0) {
        self.motion = motion
        self.playID = playID
    }

    var body: some View {
        let request = MotionRequest(motion: motion, playID: playID, reduceMotion: reduceMotion)

        Group {
            if let playback, playback.request == request, !reduceMotion {
                TimelineView(.animation(minimumInterval: playback.frameInterval)) { context in
                    if let frame = playback.frame(at: context.date) {
                        Image(decorative: frame, scale: 2)
                            .resizable()
                            .scaledToFit()
                    } else {
                        still
                    }
                }
            } else {
                still
            }
        }
        .task(id: request) {
            playback = nil
            guard !request.reduceMotion, let animation = MotionPlayback(request: request) else { return }
            playback = animation
            do {
                try await Task.sleep(for: .seconds(animation.duration))
                playback = nil
            } catch {
                // A new playback request or leaving the view cancels this animation.
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var still: some View {
        if let image = motion.still {
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
        }
    }
}

private struct MotionRequest: Equatable {
    let motion: DaymarkMotion
    let playID: Int
    let reduceMotion: Bool
}

private struct MotionPlayback {
    let request: MotionRequest
    let frameInterval: TimeInterval
    private let source: CGImageSource
    private let frameCount: Int
    private let startedAt: Date

    init?(request: MotionRequest) {
        guard let url = request.motion.resource(extension: "apng"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let frameCount = CGImageSourceGetCount(source)
        guard frameCount > 1 else { return nil }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let pngProperties = properties?[kCGImagePropertyPNGDictionary] as? [CFString: Any]
        let delay = pngProperties?[kCGImagePropertyAPNGUnclampedDelayTime] as? TimeInterval ?? 1.0 / 30

        self.request = request
        self.source = source
        self.frameCount = frameCount
        self.frameInterval = max(0.01, delay)
        startedAt = .now
    }

    var duration: TimeInterval { Double(frameCount) * frameInterval }

    func frame(at date: Date) -> CGImage? {
        let elapsed = date.timeIntervalSince(startedAt)
        let index = min(frameCount - 1, max(0, Int(elapsed / frameInterval)))
        return CGImageSourceCreateImageAtIndex(source, index, nil)
    }
}
