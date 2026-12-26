import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @ObservedObject var session: Session
    @Environment(\.colorScheme) var scheme
    @ViewState private var dropping = false
    @ViewState private var marquee: CGRect?

    private var ink: Ink { Ink(dark: scheme == .dark) }
    var body: some View {
        ZStack {
            ink.stock
            VStack(spacing: 0) {
                TopBar(session: session, ink: ink)
                Rule(ink: ink)
                if let problem = session.error {
                    Notice(session: session, ink: ink, error: problem)
                } else if let progress = session.loading {
                    Loading(session: session, ink: ink, progress: progress)
                } else if let scene = session.scene {
                    workspace(scene)
                    Rule(ink: ink)
                    Timeline(session: session, survey: scene.survey, ink: ink)
                } else {
                    Notice(session: session, ink: ink, error: nil)
                }
                if session.scene == nil || session.loading != nil || session.error != nil,
                   let source = session.unsavedSource {
                    exportWarning(source).padding(.horizontal, 30).padding(.bottom, 12)
                }
            }
            if dropping {
                RoundedRectangle(cornerRadius: 14).fill(ink.stock.opacity(0.92)).padding(10)
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(ink.marker, style: .init(lineWidth: 2, dash: [7,5])).padding(10)
                Text("Drop to see what changed last").font(.custom("Baskerville", size: 40))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(ink.primary)
        .tint(ink.accent)
        .onDrop(of: [UTType.fileURL], isTargeted: $dropping) { session.drop($0) }
        .task(id: session.stillKey) { await session.sharpen(session.stillKey) }
        .sheet(isPresented: $session.guide) { Guide(session: session, ink: ink) }
    }

    private func workspace(_ scene: Relief) -> some View {
        // A level source and its locator share a single image during playback.
        // Keep the same layer when playback stops. Its contents can sharpen
        // without exposing a stale drawable from before the movie started.
        let preview = session.camera == .movie ? scene.survey.movie.image(at: session.frame) : nil
        return GeometryReader { proxy in
            let small = proxy.size.height < 515
            HStack(spacing: 15) {
                Details(session: session, ink: ink, survey: scene.survey, compact: small, preview: preview)
                    .frame(width: small || proxy.size.width < 930 ? 172 : 196)
                    .padding(.leading, small ? 25 : 34)
                    .padding(.top, small ? 20 : 33)
                    .padding(.bottom, small ? 14 : 24)
                VStack(spacing: 0) {
                    GeometryReader { field in
                        let g = Geometry(grid: scene.survey.grid, size: field.size, camera: session.camera)
                        ZStack {
                            Stage(scene: scene, revision: session.displayRevision, camera: session.camera, frame: session.frame,
                                  dark: ink.dark, level: session.level, mode: session.mode,
                                  playingSource: preview != nil && session.playing && session.mode == .movie,
                                  onMeasure: session.suspendPlayback, onPick: session.select, onFocus: session.focus,
                                  onMarquee: { marquee = $0 }, onTurn: session.turn,
                                  onEnd: session.coast, failure: session.fail)
                                .focusable(interactions: .edit)
                                .accessibilityLabel("\(session.mode.label), \(scene.survey.movie.name)")
                                .accessibilityValue(scene.survey.spokenReading(at: session.pin))
                                .accessibilityHint(scene.survey.changed == 0
                                    ? "Hold Shift and press an arrow key to move the pin. Change sensitivity in the Inspect menu."
                                    : "Hold Shift and press an arrow key to move the pin. Press P to find the last change.")
                            if let preview {
                                let still = !session.playing && scene.detail?.index == session.frame
                                    ? scene.detail?.image : nil
                                if let image = scene.survey.imageInArea(still ?? preview) {
                                    SourcePicture(image: image)
                                        .frame(width: g.sx * g.scale, height: g.sy * g.scale)
                                        .allowsHitTesting(false)
                                        .accessibilityHidden(true)
                                }
                            }
                            Pin(ink: ink, geometry: g, survey: scene.survey, index: session.pin)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                            if let marquee, session.mode != .relief {
                                AreaOutline(rect: marquee, geometry: g, ink: ink)
                                    .allowsHitTesting(false)
                                    .accessibilityHidden(true)
                            }
                        }
                        .onChange(of: session.mode) { _, _ in marquee = nil }
                        .onChange(of: scene.survey.sensitivity) { _, _ in marquee = nil }
                        .onDisappear { marquee = nil }
                    }
                    .padding(.top, small ? 3 : 10)
                    stageFoot(scene.survey, narrow: proxy.size.width < 922)
                }
                .padding(.trailing, 20)
            }
        }
    }

    private func exportWarning(_ source: String) -> some View {
        HStack(spacing: 4) {
            Label("Couldn't save the PNG for " + source, systemImage: "exclamationmark.triangle")
                .lineLimit(1).truncationMode(.middle)
                .foregroundStyle(ink.accent)
                .help("Couldn't save the PNG for " + source + ". Try a different folder.")
            Button { session.unsavedSource = nil } label: { Image(systemName: "xmark") }
                .buttonStyle(QuietButton(ink: ink))
                .accessibilityLabel("Dismiss export warning")
                .help("Dismiss export warning")
        }
        .font(.system(size: 13))
    }

    private func stageFoot(_ survey: Survey, narrow: Bool) -> some View {
        HStack(spacing: 10) {
            Button {
                session.pause()
                session.guide = true
            } label: { Image(systemName: "questionmark.circle").font(.system(size: 16)) }
            .help("How to read a relief (⌘/)")
            .accessibilityLabel("How to read a relief")
            Spacer(minLength: 0)
            if let source = session.unsavedSource {
                exportWarning(source)
            } else if let name = session.receipt {
                Label("Saved " + name, systemImage: "checkmark.circle.fill").foregroundStyle(ink.accent)
                    .lineLimit(1).truncationMode(.middle)
            } else if survey.changed == 0 {
                Text(survey.focused ? "No change here. Press F for the full frame." :
                     session.sensitivity == .high ? "No change even at High sensitivity." :
                     "No change here. Try High sensitivity.")
            } else if session.level < 1 && session.mode != .movie {
                Text("\(survey.completion(at: session.frame)) settled" + "   ·   Pale areas settle later")
                    .monospacedDigit()
            } else if session.mode == .flat {
                Text("Click a point   ·   Drag to select an area")
            } else if session.mode == .relief {
                Text(narrow ? "Drag to rotate   ·   Click to see a frame" : "Drag to rotate   ·   Click to see a frame   ·   Higher means later")
            } else {
                Text("Space to play or pause   ·   Drag to select an area")
            }
            Spacer(minLength: 0)
            Button(action: session.toggleArea) {
                if survey.focused {
                    Label("Full Frame", systemImage: "arrow.up.left.and.arrow.down.right")
                        .foregroundStyle(ink.accent)
                } else {
                    Label("Focus", systemImage: "viewfinder")
                }
            }
            .disabled(!session.canFocus)
            .accessibilityLabel(session.areaTitle)
            .help(session.areaTitle + " (F)")
            Button { session.setMode(.relief, reset: true) } label: {
                Image(systemName: "arrow.counterclockwise").font(.system(size: 14, weight: .medium))
            }
            .help("Reset the view and rotation (⌘0)")
            .accessibilityLabel("Reset relief")
        }
        .buttonStyle(QuietButton(ink: ink))
        .foregroundStyle(ink.secondary)
        .font(.system(size: 13, weight: .regular))
        .lineLimit(2)
        .multilineTextAlignment(.center)
        .padding(.bottom, 18)
        .padding(.horizontal, 10)
    }
}

struct Pin: View {
    let ink: Ink
    let geometry: Geometry
    let survey: Survey
    let index: Int

    var body: some View {
        Canvas { ctx, size in
            let z = survey.height(index)
            let at = geometry.project(geometry.grid.center(index), height: z)
            let lift = min(52, max(0, at.y - 27)) * geometry.camera.raised
            var leader = Path()
            leader.move(to: at)
            leader.addLine(to: CGPoint(x: at.x, y: at.y - lift))
            ctx.stroke(leader, with: .color(.black.opacity(0.5)), lineWidth: 3)
            ctx.stroke(leader, with: .color(.white), lineWidth: 1.4)
            let ring = Path(ellipseIn: CGRect(x: at.x - 6, y: at.y - 6, width: 12, height: 12))
            ctx.fill(ring, with: .color(.black.opacity(0.68)))
            ctx.stroke(ring, with: .color(.white), lineWidth: 2.5)
            ctx.stroke(ring, with: .color(.black.opacity(0.46)), lineWidth: 0.75)
            if lift > 12 {
                ctx.opacity = max(0, min(1, (lift - 12) / 19))
                let text = survey.arrival[index] == 0 ? "Still" : milliseconds(survey.time(index)) + " ms"
                let pos = CGPoint(x: max(55, min(size.width - 55, at.x)), y: max(14, at.y - lift - 8))
                let caption = Text(text).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundColor(ink.stock)
                let label = ctx.resolve(caption)
                let w = label.measure(in: size).width + 18
                let bg = Path(roundedRect: CGRect(x: pos.x - w/2, y: pos.y-12, width: w, height: 24), cornerRadius: 5)
                ctx.fill(bg, with: .color(ink.primary))
                ctx.draw(label, at: pos)
            }
        }
    }
}
