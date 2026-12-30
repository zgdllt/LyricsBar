import AppKit
import LyricCore

/// A template image lets AppKit handle light/dark menus and selection contrast.
/// Shape each line once; animation frames only composite the two cached glyph runs.
@MainActor final class LyricStrip {
    struct Cue: Equatable {
        let text: String
        let index: Int?
        let interval: Range<Double>?
    }
    private struct Row {
        let cue: Cue
        let ink: NSImage
        init(_ cue: Cue) {
            self.cue = cue
            let string = NSAttributedString(string: String(cue.text.prefix(512)), attributes: [
                .font: NSFont.systemFont(ofSize: 13.5, weight: .semibold), .foregroundColor: NSColor.black
            ])
            let size = string.size()
            ink = NSImage(size: NSSize(width: ceil(size.width) + 2, height: 20))
            ink.lockFocus()
            string.draw(at: NSPoint(x: 1, y: ((20 - size.height) * 0.5).rounded()))
            ink.unlockFocus()
        }
    }

    private weak var button: NSStatusBarButton?
    private var current: Row?
    private var previous: Row?
    private var player: Playback?
    private var start: TimeInterval = 0
    private var timer: Timer?
    private var width: CGFloat = 0
    private var controls = false
    private let note = symbol("music.note.list", 14)
    private let back = symbol("backward.end.fill", 11)
    private let pause = symbol("pause.fill", 13)
    private let play = symbol("play.fill", 13)
    private let next = symbol("forward.end.fill", 11)
    private static func symbol(_ name: String, _ size: Double) -> NSImage {
        let config = NSImage.SymbolConfiguration(pointSize: size, weight: .semibold)
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)!.withSymbolConfiguration(config)!
    }

    init(_ button: NSStatusBarButton) {
        self.button = button
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleNone
    }

    func update(_ item: Playback?, cue: Cue, width: Int, controls: Bool) {
        if button?.image != nil, item == player, (item == nil || current?.cue == cue),
           self.width == CGFloat(width), self.controls == controls { return }
        let changed = current?.cue.text != cue.text || current?.cue.index != cue.index
        if item == nil { current = nil; previous = nil }
        else if changed {
            previous = current
            current = Row(cue)
            start = ProcessInfo.processInfo.systemUptime
        } else if current?.cue != cue { current = Row(cue) }
        self.width = CGFloat(width)
        self.controls = controls
        player = item
        button?.setAccessibilityLabel(item == nil ? "LyricsBar" : "LyricsBar，" + cue.text)
        draw()
    }

    // Response of a damped spring, with a brief delay between outgoing and incoming lines.
    private static func travel(_ elapsed: Double) -> Double {
        if elapsed <= 0 { return 0 }
        if elapsed >= 0.62 { return 1 }
        let t = elapsed * 1.23, w = sqrt(19.0)
        return 1 - exp(-9*t) * (cos(w*t) + 9 / w * sin(w*t))
    }
    private func draw() {
        timer?.invalidate()
        timer = nil
        guard let current, let player else { button?.image = note; return }
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        if elapsed > 0.655 || reduce { previous = nil }
        let position = player.position()
        var delay: Double?
        let size = NSSize(width: 20 + width + (controls ? 66 : 0), height: 20)
        let image = NSImage(size: size)
        image.lockFocus()
        func icon(_ glyph: NSImage, center: CGFloat) {
            let origin = NSPoint(x: (center - glyph.size.width / 2).rounded(), y: (10 - glyph.size.height / 2).rounded())
            glyph.draw(at: origin, from: .zero, operation: .sourceOver, fraction: 1)
        }
        icon(note, center: 9)
        if controls {
            icon(back, center: width + 31)
            icon(player.playing ? pause : play, center: width + 53)
            icon(next, center: width + 75)
        }
        NSGraphicsContext.saveGraphicsState()
        NSRect(x: 20, y: 0, width: width, height: 20).clip()
        func paint(_ row: Row, _ distance: Double, active: Bool) {
            let soft = min(1, abs(distance))
            let fit = min(1, max(0.9, (width - 8) / row.ink.size.width))
            let overflow = max(0, row.ink.size.width * fit - width + 8)
            var pan = 0.0
            if overflow > 0, let range = row.cue.interval, !reduce {
                let duration = range.upperBound - range.lowerBound
                let hold = min(0.65, duration * 0.2)
                let from = range.lowerBound + hold
                let to = range.upperBound - hold
                pan = min(1, max(0, (position - from) / (to - from)))
                if active && player.playing && position < to && (player.duration <= 0 || position < player.duration) {
                    delay = position < from ? (from - position) / player.speed : 1.0 / 30
                }
            }
            let scale = fit * (1 - 0.075 * soft)
            let widthPx = row.ink.size.width * scale
            let center = 20 + width / 2 + (0.5 - pan) * overflow
            let rect = NSRect(x: center - widthPx / 2, y: 10 - 10 * scale + 20.5 * distance,
                              width: widthPx, height: 20 * scale)
            let alpha = 1 - 0.88 * soft
            if soft > 0.04 {
                // The blurred shadow is the entire soft layer. Keep the source outside the clip.
                NSGraphicsContext.saveGraphicsState()
                let shadow = NSShadow()
                shadow.shadowColor = .black
                shadow.shadowOffset = NSSize(width: 0, height: -48)
                shadow.shadowBlurRadius = 2.2 * soft
                shadow.set()
                row.ink.draw(in: rect.offsetBy(dx: 0, dy: 48), from: .zero, operation: .sourceOver, fraction: alpha)
                NSGraphicsContext.restoreGraphicsState()
            } else {
                row.ink.draw(in: rect, from: .zero, operation: .sourceOver, fraction: alpha)
            }
        }
        if let previous {
            let direction: Double = (current.cue.index ?? 0) < (previous.cue.index ?? 0) ? -1 : 1
            paint(previous, direction * Self.travel(elapsed), active: false)
            paint(current, -direction * (1 - Self.travel(elapsed - 0.035)), active: true)
            delay = 1.0 / 60
        } else { paint(current, 0, active: true) }
        NSGraphicsContext.restoreGraphicsState()
        image.unlockFocus()
        image.isTemplate = true
        button?.image = image
        if let delay {
            let tick = Timer(timeInterval: max(delay, 1.0 / 60), repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.draw() }
            }
            timer = tick
            RunLoop.main.add(tick, forMode: .common)
        }
    }
}
