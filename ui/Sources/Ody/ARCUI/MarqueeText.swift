import SwiftUI

/// Arc's `MarqueeText` as its binary draws it (arc-mini-player-extras-static.md §C): one line that stands still
/// while it fits and otherwise, after a delay, runs left without a stop, coming round again after a gap, with its
/// ends faded. A round takes 20 s whatever the text's width. It runs while `isActive`, and the delay starts over
/// each time that begins.
struct MarqueeText: View {
    let text: Text
    var isActive = true
    var leftMaskingDistance: CGFloat = 4
    var rightMaskingDistance: CGFloat = 8
    var cycleSpacing: CGFloat = 32
    var scrollDelay: TimeInterval = 3
    var scrollSpeed = 1.0
    @State private var clock = Clock()

    private final class Clock {
        var startAt: Date?
    }

    var body: some View {
        text.lineLimit(1).hidden().overlay {
            TimelineView(.animation(paused: !isActive)) { timeline in
                Canvas { context, size in
                    let resolved = context.resolve(text)
                    let textSize = resolved.measure(in: CGSize(width: CGFloat.infinity, height: size.height))
                    let cycle = textSize.width + cycleSpacing
                    let y = (size.height - textSize.height) / 2
                    guard size.width - leftMaskingDistance - rightMaskingDistance < textSize.width else {
                        clock.startAt = timeline.date.addingTimeInterval(scrollDelay)
                        return context.draw(resolved, at: CGPoint(x: leftMaskingDistance, y: y), anchor: .topLeading)
                    }
                    let elapsed = clock.startAt.map { max(0, timeline.date.timeIntervalSince($0)) } ?? 0
                    let offset = (elapsed / 20 * scrollSpeed * cycle).truncatingRemainder(dividingBy: cycle)
                    for x in [leftMaskingDistance - offset, leftMaskingDistance + cycle - offset] {
                        context.draw(resolved, at: CGPoint(x: x, y: y), anchor: .topLeading)
                    }
                }
            }
            .mask {
                HStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                        .frame(width: leftMaskingDistance)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: rightMaskingDistance)
                }
            }
            .padding(.leading, -leftMaskingDistance)
            .padding(.trailing, -rightMaskingDistance)
        }
        .onChange(of: isActive, initial: true) {
            if isActive { clock.startAt = Date.now.addingTimeInterval(scrollDelay) }
        }
    }
}
