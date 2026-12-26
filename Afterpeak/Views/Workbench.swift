import SwiftUI

struct TopBar: View {
    @ObservedObject var session: Session
    let ink: Ink
    var body: some View {
        ZStack {
            HStack(spacing: 9) {
                Ridge().frame(width: 24, height: 21).foregroundStyle(ink.marker)
                Text("Afterpeak").font(.system(size: 17, weight: .bold)).tracking(-0.45)
                Spacer()
                Button(action: session.choose) {
                    Label("Open", systemImage: "folder").labelStyle(.titleAndIcon)
                }
                .help("Open a local movie (⌘O)")
                Button(action: session.exportPlate) {
                    Label(session.exporting ? "Saving…" : "Export", systemImage: "square.and.arrow.up")
                }
                .help("Export a PNG plate (⌘E)")
                .disabled(!session.canExport)
            }
            .buttonStyle(QuietButton(ink: ink))
            .padding(.leading, 90)
            .padding(.trailing, 16)
            if session.scene != nil {
                HStack(spacing: 1) {
                    ForEach(Projection.allCases) { mode in
                        let active = session.mode == mode
                        Button { session.setMode(mode) } label: {
                            Text(mode.label).font(.system(size: 13, weight: active ? .semibold : .medium))
                                .foregroundStyle(active ? ink.primary : ink.secondary)
                                .frame(width: 68, height: 26)
                                .background {
                                    if active {
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(ink.selection)
                                            .shadow(color: .black.opacity(0.12), radius: 1, y: 1)
                                    }
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(active ? .isSelected : [])
                        .help("Show \(mode.label.lowercased()) (\(mode.rawValue + 1))")
                    }
                }
                .padding(3)
                .background(RoundedRectangle(cornerRadius: 9).fill(ink.highlight))
                .disabled(!session.canInspect)
            }
        }
        .frame(height: 54)
    }
}

struct Details: View {
    @ObservedObject var session: Session
    let ink: Ink
    let survey: Survey
    let compact: Bool
    let preview: CGImage?
    private var movie: Movie { survey.movie }
    private var pinTime: Double { survey.time(session.pin) }
    private var atPeak: Bool { pinTime == survey.latest && survey.changed > 0 }

    private var aside: String {
        if survey.changed == 0 {
            return "All \(movie.frames.count) frames stayed within \(survey.sensitivity.rawValue) levels of the final color at every sample."
        }
        if !survey.focused {
            return movie.isSample ? "Drop a screen recording to find what settles last." :
                "Drag in Map or Movie to measure just one area."
        }
        if survey.wholeLatest == survey.latest { return "This area includes the last change." }
        return "\(milliseconds(survey.wholeLatest - survey.latest)) ms before the full frame settled."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 11 : 17) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Circle().fill(ink.marker).frame(width: 6, height: 6)
                    if survey.focused {
                        Text((movie.isSample ? "Sample area" : "Movie area") + "  \(survey.grid.width) × \(survey.grid.height)")
                            .captionType().lineLimit(1).minimumScaleFactor(0.78)
                    } else {
                        Text(movie.isSample ? "Sample movie" : "Local movie").captionType()
                    }
                }
                .foregroundStyle(ink.accent)
                Text(movie.name)
                    .font(.custom("Baskerville", size: compact ? 33 : 43))
                    .lineLimit(1).truncationMode(.middle).minimumScaleFactor(0.68)
                    .help(movie.name)
                Text("\(String(movie.original.width)) × \(String(movie.original.height))   ·   \(movie.frames.count) frames")
                    .font(.system(size: 12)).monospacedDigit()
                    .foregroundStyle(ink.secondary)
            }
            Button { session.setMode(session.mode == .movie ? .relief : .movie) } label: {
                FrameInset(movie: movie, frame: session.frame, pin: survey.fullIndex(session.pin),
                           area: survey.focused ? survey.area : nil, ink: ink, preview: preview)
                    .equatable()
                    .frame(height: compact ? 82 : 120)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(session.mode == .movie ? "Show relief" : "Show source movie")
            .help("Switch between the source and relief (3 or 1)")
            Spacer(minLength: 0).frame(maxHeight: compact ? 0 : 14)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(atPeak ? "Last to settle" : pinTime > 0 ? "Settled at pin" : "At this pin")
                        .font(.system(size: 14, weight: .medium))
                    Spacer()
                    Button(action: session.peak) {
                        Image(systemName: "scope").font(.system(size: 15, weight: .medium))
                            .foregroundStyle(ink.accent)
                    }
                    .buttonStyle(QuietButton(ink: ink, inset: 6))
                    .accessibilityLabel("Jump to last change")
                    .help("Jump to the last change (P)")
                    .disabled(survey.changed == 0)
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if pinTime > 0 {
                        Text(milliseconds(pinTime))
                            .font(.system(size: compact ? 31 : 40, weight: .medium)).monospacedDigit()
                            .tracking(-1.5)
                        Text("ms").font(.system(size: 17, weight: .medium)).foregroundStyle(ink.secondary)
                    } else {
                        Text("Still").font(.custom("Baskerville", size: 36))
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.72)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isStaticText)
                .accessibilityLabel(pinTime > 0 ? "\(milliseconds(pinTime)) milliseconds" : "Still")
                let grid = movie.grid
                let at = survey.fullIndex(session.pin)
                Text("Grid   \(String(at % grid.width + 1)), \(String(at / grid.width + 1))")
                    .font(.system(size: 12, design: .monospaced)).foregroundStyle(ink.secondary)
                    .help("Sample position on a \(grid.width) × \(grid.height) grid, starting at 1")
            }
            if survey.changed > 0 {
                VStack(spacing: 6) {
                    LinearGradient(colors: ink.ramp, startPoint: .leading, endPoint: .trailing)
                        .frame(height: 6)
                        .clipShape(RoundedRectangle(cornerRadius: 1.5))
                    HStack {
                        Text("0 ms")
                        Spacer()
                        Text("\(milliseconds(survey.latest)) ms")
                    }.font(.system(size: 11, weight: .medium, design: .monospaced))
                }
                .foregroundStyle(ink.secondary)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isStaticText)
                .accessibilityLabel("Earliest to latest change, zero to \(milliseconds(survey.latest)) milliseconds")
            }
            if !compact {
                if pinTime > 0 && pinTime < survey.latest {
                    Text("\(milliseconds(survey.latest - pinTime)) ms before the peak")
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(ink.secondary)
                } else {
                    Text(aside)
                        .font(.system(size: 13)).lineSpacing(2).foregroundStyle(ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 2)
            VStack(alignment: .leading, spacing: 9) {
                Rule(ink: ink)
                HStack(spacing: 4) {
                    Text("Sensitivity").font(.system(size: 13)).foregroundStyle(ink.secondary)
                    Spacer(minLength: 0)
                    Menu {
                        Picker("Sensitivity", selection: Binding(
                            get: { survey.sensitivity }, set: { session.changeSensitivity($0) }
                        )) {
                            ForEach(Sensitivity.allCases, id: \.self) { value in
                                Text(value.name).tag(value)
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    } label: {
                        HStack(spacing: 5) {
                            Text(survey.sensitivity.name).font(.system(size: 13, weight: .medium))
                            Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
                                .accessibilityHidden(true)
                        }.frame(height: 24)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("Sensitivity, \(survey.sensitivity.name)")
                    .help("Ignore color differences up to \(survey.sensitivity.rawValue) out of 255 per channel")
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
    }
}

// Present these pictures with the same drawing cadence as the timeline.
// Both the inset and Movie use the same CGImage during playback.
struct SourcePicture: View {
    let image: CGImage

    var body: some View {
        Canvas { context, size in
            context.draw(Image(decorative: image, scale: 1), in: CGRect(origin: .zero, size: size))
        }
    }
}

// Orbiting a still changes only the surface. Avoid copying an identical
// preview image into Core Graphics on every display refresh.
struct FrameInset: View, Equatable {
    static func == (lhs: FrameInset, rhs: FrameInset) -> Bool {
        lhs.movie.id == rhs.movie.id && lhs.frame == rhs.frame && lhs.pin == rhs.pin &&
        lhs.area == rhs.area && lhs.ink.dark == rhs.ink.dark
    }

    let movie: Movie
    let frame: Int
    let pin: Int
    let area: StudyArea?
    let ink: Ink
    let preview: CGImage?

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let scale = min(size.width / Double(movie.grid.width), size.height / Double(movie.grid.height))
            let w = Double(movie.grid.width) * scale
            let h = Double(movie.grid.height) * scale
            let p = movie.grid.center(pin)
            ZStack {
                Rectangle().fill(ink.highlight)
                if let cg = preview ?? movie.image(at: frame) {
                    SourcePicture(image: cg).frame(width: w, height: h)
                    if let area {
                        let r = area.unitRect(in: movie.grid)
                        Canvas { context, size in
                            let scope = CGRect(x: r.minX*w, y: r.minY*h, width: r.width*w, height: r.height*h)
                            var surround = Path(CGRect(origin: .zero, size: size))
                            surround.addRect(scope)
                            context.fill(surround, with: .color(.black.opacity(0.43)), style: FillStyle(eoFill: true))
                            context.stroke(Path(scope), with: .color(.black.opacity(0.7)), lineWidth: 2.5)
                            context.stroke(Path(scope), with: .color(.white), lineWidth: 1.25)
                        }.frame(width: w, height: h)
                    }
                }
            }
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(ink.rule, lineWidth: 0.7))
            .overlay {
                // The measured point can sit on the border. Draw the pin over
                // the frame so that the complete ring stays visible.
                Circle().strokeBorder(.black.opacity(0.7), lineWidth: 3)
                    .overlay(Circle().strokeBorder(.white, lineWidth: 1.6))
                    .frame(width: 11, height: 11)
                    .offset(x: (p.x - 0.5)*w, y: (p.y - 0.5)*h)
            }
        }
    }
}
