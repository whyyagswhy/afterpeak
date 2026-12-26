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
            Text(error?.heading ?? "Drop a screen recording here")
                .font(.custom("Baskerville", size: 42))
            Text(error?.message ?? "The parts that change last rise highest. Click a peak to see the frame when it happened.")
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
            Text(error == .export ? "Afterpeak didn't change your movie." :
                    "MOV, MP4 or M4V   ·   Up to 30 seconds   ·   Analyzed on this Mac")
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
                Text(session.loadingName == nil ? "Waiting for the movie" :
                        progress < 0.84 ? "Reading frames" : "Drawing the relief")
                    .font(.custom("Baskerville", size: 33))
                if let name = session.loadingName {
                    Text(name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(ink.secondary)
                        .lineLimit(1).truncationMode(.middle).frame(maxWidth: 330)
                }
            }
            if session.loadingName == nil {
                ProgressView().controlSize(.small).accessibilityLabel("Waiting for the movie")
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
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Ridge().foregroundStyle(ink.marker).frame(width: 30, height: 26)
                Text("Reading a relief").font(.custom("Baskerville", size: 33))
                Spacer()
            }
            Text("Click a peak to see when it settled. Higher points settled later. In Map or Movie, drag a box to measure just that area.")
            Text("A point settles once it stays close to its final color. If it stayed that close the whole time, the pin reads Still.")
            Text("Tall bars mean many points settled at once. Pale areas settle later. The percentage skips still points. Hover for the time, drag to scrub or click the ring to return to the pin.")
            Rule(ink: ink)
            GridShortcuts()
            HStack {
                Text("Each RGB channel runs from 0 to 255. Low ignores differences up to 48, Medium up to 24 and High up to 10.")
                    .font(.system(size: 12)).foregroundStyle(ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 16)
                Button("Done") { session.guide = false }
                    .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).tint(Color(rgb: 0xb83d14))
            }
        }
        .font(.system(size: 14)).lineSpacing(2)
        .padding(.horizontal, 27)
        .padding(.vertical, 20)
        .frame(width: 514)
        .background(ink.stock)
        .foregroundStyle(ink.primary)
        .onExitCommand { session.guide = false }
    }
}

private struct GridShortcuts: View {
    var body: some View {
        SwiftUI.Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 6) {
            GridRow { Text("1   2   3"); Text("Relief, Map, Movie") }
            GridRow { Text("Space   ←   →"); Text("Play, pause or step one frame") }
            GridRow { Text("⇧ + arrows"); Text("Move the pin one grid point") }
            GridRow { Text("⌥ + arrows"); Text("Turn or tilt the relief") }
            GridRow { Text("F"); Text("Focus around the pin or show the full frame") }
            GridRow { Text("↩    P    ⌘0"); Text("Go to the pin, find the last change, reset the relief") }
        }.font(.system(size: 13, weight: .medium))
    }
}
