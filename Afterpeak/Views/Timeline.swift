import SwiftUI

struct Timeline: View {
    @ObservedObject var session: Session
    let survey: Survey
    let ink: Ink
    @ViewState private var hover: CGPoint?
    private var movie: Movie { survey.movie }
    private var reading: TimeReading {
        TimeReading(time: session.currentTime, frame: session.frame, ink: ink)
    }

    var body: some View {
        HStack(spacing: TrackLayout.gap) {
            Button(action: session.togglePlay) {
                Image(systemName: session.playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .offset(x: session.playing ? 0 : 1).foregroundStyle(ink.stock)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(ink.primary))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Play or pause (Space)")
            .accessibilityLabel(session.playing ? "Pause" : "Play")
            GeometryReader { proxy in
                let width = max(1, proxy.size.width - TrackLayout.gap - TrackLayout.controlWidth)
                let scale = TimelineScale(width: width, duration: movie.duration, frames: movie.frames.count)
                // Draw the number and the playhead on one surface. Keep the
                // scrub target and native step controls separate above it.
                ZStack {
                    ArrivalTrack(survey: survey, scale: scale, pin: session.pin, ink: ink, reading: reading)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    HStack(spacing: TrackLayout.gap) {
                        scrubber(scale, size: CGSize(width: width, height: proxy.size.height))
                        controls
                    }
                }
            }
            .frame(height: 48)
        }
        .padding(.horizontal, 30).frame(height: 88)
    }

    private func scrubber(_ scale: TimelineScale, size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    // SwiftUI can stop sending hover events while the mouse
                    // is down. The playhead owns the reading until the next move.
                    if hover != nil { hover = nil }
                    let hit = scale.hitsPin(value.location, pinTime: survey.time(session.pin), height: size.height)
                    if hit { session.jumpToPin() }
                    else { session.seek(movie.frame(at: scale.seconds(at: value.location.x))) }
                })
                .onContinuousHover { phase in
                    if case let .active(location) = phase {
                        hover = location
                    } else { hover = nil }
                }
            if let hover, !session.playing {
                let atPin = scale.hitsPin(hover, pinTime: survey.time(session.pin), height: size.height)
                let frame = atPin ? Int(survey.arrival[session.pin]) : movie.frame(at: scale.seconds(at: hover.x))
                let at = scale.x(for: movie.times[frame])
                let detail = atPin ? "Jump to pin" : survey.changed == 0 ? "Still" : survey.completion(at: frame) + " settled"
                Group {
                    Path { path in
                        path.move(to: CGPoint(x: at, y: 3))
                        path.addLine(to: CGPoint(x: at, y: 40))
                    }
                    .stroke(ink.primary.opacity(0.82), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                    Text("\(milliseconds(movie.times[frame])) ms  ·  \(detail)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(ink.stock)
                        .fixedSize()
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(ink.primary, in: RoundedRectangle(cornerRadius: 5))
                        .position(x: max(93, min(size.width - 93, at)), y: -8)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .frame(width: size.width, height: size.height)
        .focusable(interactions: .edit)
        .accessibilityRepresentation {
            Slider(value: Binding(get: { Double(session.frame + 1) },
                                  set: { session.seek(Int($0.rounded()) - 1) }),
                   in: 1...Double(movie.frames.count), step: 1) {
                Text("Timeline")
            }
            .accessibilityValue("Frame \(session.frame + 1) of \(movie.frames.count), \(milliseconds(reading.time)) milliseconds")
        }
        .accessibilityHint("Taller bars mean more points settled at the same time. Press the left or right arrow to step one frame.")
    }

    private var controls: some View {
        HStack(spacing: TrackLayout.controlGap) {
            Button { session.seek(session.frame - 1) } label: {
                Image(systemName: "backward.end.fill").frame(width: TrackLayout.symbolWidth)
            }
            .disabled(session.frame == 0).help("Previous frame (←)").accessibilityLabel("Previous frame")
            // The canvas draws the visible numbers at this location.
            // Preserve their place in the reading order between the buttons.
            Color.clear
                .frame(width: TrackLayout.readingWidth, height: 40)
                .accessibilityRepresentation {
                    VStack {
                        reading.stamp
                        reading.number
                    }
                }
            Button { session.seek(session.frame + 1) } label: {
                Image(systemName: "forward.end.fill").frame(width: TrackLayout.symbolWidth)
            }
            .disabled(session.frame == movie.end).help("Next frame (→)").accessibilityLabel("Next frame")
        }
        .buttonStyle(QuietButton(ink: ink, inset: TrackLayout.inset))
    }
}

private enum TrackLayout {
    static let gap: CGFloat = 22
    static let controlGap: CGFloat = 6
    static let symbolWidth: CGFloat = 16
    static let inset: CGFloat = 6
    static let readingWidth: CGFloat = 81
    static let controlWidth = readingWidth + 2 * (controlGap + symbolWidth + 2 * inset)
}

private struct TimeReading {
    let time: Double
    let frame: Int
    let ink: Ink
    var stamp: Text {
        Text("\(milliseconds(time)) ms")
            .font(.system(size: 14, weight: .semibold, design: .monospaced))
            .foregroundStyle(ink.primary)
    }
    var number: Text {
        Text("Frame \(frame + 1)")
            .font(.system(size: 12)).monospacedDigit().foregroundStyle(ink.secondary)
    }
}

private struct ArrivalTrack: View {
    let survey: Survey
    let scale: TimelineScale
    let pin: Int
    let ink: Ink
    let reading: TimeReading

    var body: some View {
        Canvas { ctx, size in
            let cx = size.width - TrackLayout.controlWidth / 2
            let time = reading.time
            ctx.draw(reading.stamp, at: CGPoint(x: cx, y: size.height / 2 - 9))
            ctx.draw(reading.number, at: CGPoint(x: cx, y: size.height / 2 + 10))
            let step = scale.step
            let counts = scale.bars(times: survey.movie.times, counts: survey.histogram)
            let gradient = GraphicsContext.Shading.linearGradient(Gradient(colors: ink.ramp),
                startPoint: CGPoint(x: scale.start, y: 0),
                endPoint: CGPoint(x: max(scale.start + 0.01, scale.x(for: survey.latest)), y: 0))
            let peak = Double(counts.max() ?? 1)
            for (i, count) in counts.enumerated() {
                let fraction = Double(count) / max(1, peak)
                let height = max(2, sqrt(fraction) * 32)
                let x = scale.start + Double(i) * step - scale.barWidth / 2
                let shape = Path(CGRect(x: x, y: size.height - 9 - height,
                                        width: scale.barWidth, height: height))
                if count == 0 { ctx.fill(shape, with: .color(ink.rule)) }
                else {
                    ctx.opacity = i > scale.index(at: time) ? 0.43 : 1
                    ctx.fill(shape, with: gradient)
                    ctx.opacity = 1
                }
            }
            let x = scale.x(for: time)
            var playhead = Path()
            playhead.move(to: CGPoint(x: x-4, y: 0))
            playhead.addLine(to: CGPoint(x: x+4, y: 0))
            playhead.addLine(to: CGPoint(x: x+1, y: 6))
            playhead.addLine(to: CGPoint(x: x+1, y: size.height))
            playhead.addLine(to: CGPoint(x: x-1, y: size.height))
            playhead.addLine(to: CGPoint(x: x-1, y: 6))
            playhead.closeSubpath()
            ctx.fill(playhead, with: .color(ink.primary))
            if survey.arrival[pin] > 0 {
                let marker = scale.x(for: survey.time(pin))
                let dot = Path(ellipseIn: CGRect(x: marker-4, y: size.height-8, width: 8, height: 8))
                ctx.fill(dot, with: .color(ink.stock))
                ctx.stroke(dot, with: .color(ink.primary), lineWidth: 1.8)
            }
        }
    }
}
