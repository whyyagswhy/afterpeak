import SwiftUI

struct Notice: View {
    @ObservedObject var session: Session
    let ink: Ink
    let error: Problem?

    var body: some View {
        VStack(spacing: 19) {
            if error != nil {
                Image(systemName: error == .export ? "square.and.arrow.up" : "film").font(.system(size: 36, weight: .light)).foregroundStyle(ink.accent)
                    .accessibilityHidden(true)
            } else {
                Ridge().foregroundStyle(ink.marker).frame(width: 53, height: 45)
            }
            Text(error?.heading ?? "What finished last?")
                .font(.custom("Baskerville", size: 42))
            Text(error?.message ?? "Drop a screen recording here. The parts that settle last will rise highest.")
                .font(.system(size: 16)).lineSpacing(4)
                .foregroundStyle(ink.secondary)
                .multilineTextAlignment(.center).frame(maxWidth: 402)
            HStack(spacing: 18) {
                if error == .export {
                    Button("Choose Folder…") {
                        session.cancel()
                        session.exportPlate()
                    }
                    .buttonStyle(.borderedProminent).tint(Color(rgb: 0xb83d14)).controlSize(.large)
                } else {
                    Button("Open Movie…", action: session.choose)
                        .buttonStyle(.borderedProminent).tint(Color(rgb: 0xb83d14)).controlSize(.large)
                }
                if session.scene != nil {
                    Button("Return to Movie", action: session.cancel).buttonStyle(.bordered).controlSize(.large)
                } else {
                    Button("Try Bloom", action: session.sample).buttonStyle(.bordered).controlSize(.large)
                }
            }
            .padding(.top, 8)
            Text(error == .export ? "Your movie is unchanged." :
                    "MOV, MP4 or M4V   ·   Up to 30 seconds   ·   Processed on this Mac")
                .font(.system(size: 12)).foregroundStyle(ink.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct Loading: View {
    @ObservedObject var session: Session
    let ink: Ink
    let progress: Double

    var body: some View {
        VStack(spacing: 18) {
            Ridge().foregroundStyle(ink.marker).frame(width: 46, height: 40)
            VStack(spacing: 7) {
                Text(session.loadingName == nil ? "Receiving movie" :
                        progress < 0.84 ? "Reading frames" : "Lifting the relief")
                    .font(.custom("Baskerville", size: 33))
                if let name = session.loadingName {
                    Text(name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(ink.secondary)
                        .lineLimit(1).truncationMode(.middle).frame(maxWidth: 330)
                }
            }
            if session.loadingName == nil {
                ProgressView().controlSize(.small).accessibilityLabel("Receiving movie")
            } else {
                HStack(spacing: 10) {
                    ProgressView(value: progress)
                        .progressViewStyle(ReadingProgress(ink: ink))
                        .accessibilityLabel("Analyzing movie")
                        .frame(width: 210)
                    Text(progress, format: .percent.precision(.fractionLength(0)))
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .frame(width: 34, alignment: .trailing)
                        .foregroundStyle(ink.secondary)
                        .accessibilityHidden(true)
                }
            }
            Button("Cancel", action: session.cancel).keyboardShortcut(.cancelAction)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The system progress bar eases toward its value. A fast read can finish
/// while that bar is still at the start, so draw the measured fraction directly.
private struct ReadingProgress: ProgressViewStyle {
    let ink: Ink

    func makeBody(configuration: Configuration) -> some View {
        GeometryReader { proxy in
            let progress = max(0, min(1, configuration.fractionCompleted ?? 0))
            Rectangle().fill(ink.highlight)
                .overlay(alignment: .leading) {
                    Rectangle().fill(ink.accent).frame(width: proxy.size.width * progress)
                }
                .clipShape(Capsule())
        }
        .frame(height: 6)
    }
}

struct Guide: View {
    @ObservedObject var session: Session
    let ink: Ink
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Ridge().foregroundStyle(ink.marker).frame(width: 30, height: 26)
                Text("Reading a relief").font(.custom("Baskerville", size: 33))
                Spacer()
            }
            Text("Higher means later. Click a point to see the frame where it settled. In Movie or Map, drag around a detail to measure it alone.")
            Text("A point settles when its color stays close to the final frame for the rest of the movie. Still means it was always in range.")
            Text("Taller bars mean more points settled. Hover to preview or drag to scrub. Click the ring to return to the pin’s time. Pale areas settle later. The percentage excludes points that stayed still.")
            Rule(ink: ink)
            GridShortcuts()
            HStack {
                Text("Low, Medium and High allow differences of 48, 24 and 10 out of 255 per RGB channel.")
                    .font(.system(size: 12)).foregroundStyle(ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 16)
                Button("Done") { session.guide = false }
                    .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).tint(Color(rgb: 0xb83d14))
            }
        }
        .font(.system(size: 14)).lineSpacing(2)
        .padding(27)
        .frame(width: 514)
        .background(ink.stock)
        .foregroundStyle(ink.primary)
        .onExitCommand { session.guide = false }
    }
}

private struct GridShortcuts: View {
    var body: some View {
        SwiftUI.Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 9) {
            GridRow { Text("1   2   3"); Text("Relief, map, movie") }
            GridRow { Text("Space   ←   →"); Text("Play, pause or step one frame") }
            GridRow { Text("⇧ + arrows"); Text("Move the pin one sample") }
            GridRow { Text("⌥ + arrows"); Text("Turn or tilt the relief") }
            GridRow { Text("F"); Text("Focus around the pin or show the full frame") }
            GridRow { Text("↩    P    ⌘0"); Text("Jump to pin, jump to peak, reset view") }
        }.font(.system(size: 13, weight: .medium))
    }
}
