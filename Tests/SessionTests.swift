import AppKit
import UniformTypeIdentifiers
import XCTest

final class SessionTests: XCTestCase {
    private final class Lifetime {
        weak var study: Relief?
        init(_ study: Relief) { self.study = study }
    }

    @MainActor
    private func waitForMovie(_ session: Session) async throws -> Relief {
        let limit = Date().addingTimeInterval(14)
        while (session.loading != nil || session.reframing) && Date() < limit {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertNil(session.loading)
        XCTAssertNil(session.error)
        return try XCTUnwrap(session.scene)
    }

    private func source() throws -> URL {
        try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Bloom", withExtension: "mp4"))
    }

    @MainActor
    func testWorkspaceNotificationsInIsolation() async throws {
        let session = Session()
        let center = NotificationCenter()
        var wakes = 0
        let events = StudioEvents(session: session, center: center) { wakes += 1 }
        defer { withExtendedLifetime(events) {}; session.clear() }
        session.sample()
        XCTAssertTrue(session.loadingName?.contains("Bloom") == true)
        let scene = try await waitForMovie(session)
        XCTAssertNil(session.loadingName)
        session.togglePlay()
        XCTAssertTrue(session.playing)
        center.post(name: NSWorkspace.willSleepNotification, object: nil)
        let atSleep = session.frame
        XCTAssertFalse(session.playing)
        XCTAssertEqual(session.camera, .home)
        try await Task.sleep(for: .milliseconds(100))
        center.post(name: NSWorkspace.didWakeNotification, object: nil)
        XCTAssertEqual(wakes, 1)
        XCTAssertTrue(session.scene === scene)
        XCTAssertEqual(session.frame, atSleep)
        XCTAssertFalse(session.playing)
        session.setMode(.movie)
        session.preferReducedMotion = true
        center.post(name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        XCTAssertEqual(session.camera, .movie)
        session.setMode(.relief)
        XCTAssertEqual(session.camera, .home)
        session.coast(12)
        try await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(session.camera, .home)
    }

    @MainActor
    func testDropFromFileURLAndCancelLateProvider() async throws {
        let session = Session()
        defer { session.clear() }
        let url = try source()
        let provider = NSItemProvider(object: url as NSURL)
        XCTAssertTrue(session.drop([provider]))
        let scene = try await waitForMovie(session)
        XCTAssertFalse(scene.survey.movie.isSample)
        XCTAssertEqual(scene.survey.movie.name, "Bloom")
        XCTAssertEqual(session.sourceDirectory?.standardizedFileURL, url.deletingLastPathComponent().standardizedFileURL)
        let slow = NSItemProvider()
        slow.registerDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier, visibility: .all) { completion in
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.15) {
                completion(url.dataRepresentation, nil)
            }
            return nil
        }
        XCTAssertTrue(session.drop([slow]))
        XCTAssertNotNil(session.loading)
        session.clear()
        try await Task.sleep(for: .milliseconds(320))
        XCTAssertNil(session.scene)
        XCTAssertNil(session.loading)
        XCTAssertNil(session.error)
    }

    @MainActor
    func testBadOpenPreservesPreviousAndExportHasRecovery() async throws {
        let session = Session()
        defer { session.clear() }
        session.sample()
        let old = try await waitForMovie(session)
        let url = try source()
        session.openMovies([url,url])
        XCTAssertEqual(session.error, .movie(FilmError.multiple.localizedDescription))
        XCTAssertTrue(session.scene === old)
        XCTAssertFalse(session.canInspect)
        session.cancel()
        XCTAssertTrue(session.canInspect)
        session.reportExportFailure()
        XCTAssertEqual(session.error?.heading, "Couldn't save the PNG")
        XCTAssertTrue(session.scene === old)
        session.cancel()
        let provider = NSItemProvider(object: url as NSURL)
        XCTAssertTrue(session.drop([provider, provider]))
        XCTAssertEqual(session.error?.message, FilmError.multiple.localizedDescription)
        session.cancel()
        session.guide = true
        XCTAssertFalse(session.drop([provider]))
        XCTAssertNil(session.loading)
    }

    @MainActor
    func testNewFileReplacesGuideAndExposesErrors() async throws {
        let session = Session()
        defer { session.clear() }
        let url = try source()
        session.guide = true
        session.openMovies([url])
        XCTAssertFalse(session.guide)
        let previous = try await waitForMovie(session)
        XCTAssertTrue(session.canInspect)
        session.guide = true
        session.openMovies([url, url])
        XCTAssertFalse(session.guide)
        XCTAssertEqual(session.error, .movie(FilmError.multiple.localizedDescription))
        session.cancel()
        XCTAssertTrue(session.canInspect)
        XCTAssertTrue(session.scene === previous)
    }

    @MainActor
    func testNewestReadWinsAndTransportIsBounded() async throws {
        let session = Session()
        defer { session.clear() }
        let url = try source()
        session.sample()
        session.open(url)
        session.sample()
        let scene = try await waitForMovie(session)
        let movie = scene.survey.movie
        XCTAssertTrue(movie.isSample)
        XCTAssertNil(session.sourceDirectory)
        session.seek(-300)
        XCTAssertEqual(session.frame, 0)
        session.seek(40_000)
        XCTAssertEqual(session.frame, movie.end)
        session.peak()
        XCTAssertEqual(session.frame, scene.survey.peakFrame)
        let old = session.pin
        session.nudge(1,0)
        XCTAssertNotEqual(session.pin, old)
        session.undoInspection()
        XCTAssertEqual(session.pin, old)
        session.redoInspection()
        XCTAssertEqual(session.pin, old + 1)
        session.changeSensitivity(.high)
        let updated = try await waitForMovie(session)
        XCTAssertEqual(updated.survey.sensitivity, .high)
        XCTAssertTrue(updated.engine === scene.engine)
        XCTAssertFalse(session.history.canUndo)
        XCTAssertNil(session.sourceDirectory)
    }

    @MainActor
    func testSensitivityReusesFullMeasurementsAcrossAreas() async throws {
        let session = Session()
        defer { session.clear() }
        session.preferReducedMotion = true
        session.sample()
        let medium = try await waitForMovie(session).survey
        let first = Lifetime(try XCTUnwrap(session.scene))
        session.changeSensitivity(.high)
        let high = try await waitForMovie(session).survey
        XCTAssertNil(first.study)
        session.toggleArea()
        let area = try await waitForMovie(session).survey.area
        XCTAssertNotEqual(area, medium.area)
        session.changeSensitivity(.low)
        _ = try await waitForMovie(session)
        session.select(0)
        session.seek(1)

        session.changeSensitivity(.balanced)
        let focused = try await waitForMovie(session).survey
        let reference = try Survey.measure(medium.movie, sensitivity: .balanced, area: area)
        XCTAssertEqual(focused.sensitivity, .balanced)
        XCTAssertEqual(focused.area, area)
        XCTAssertEqual(focused.arrival, reference.arrival)
        XCTAssertEqual(focused.histogram, reference.histogram)
        XCTAssertEqual(focused.wholeFramePeak, reference.wholeFramePeak)
        XCTAssertEqual(session.frame, medium.movie.end)
        XCTAssertEqual(session.pin, reference.peak)
        XCTAssertFalse(session.history.canUndo)

        session.toggleArea()
        let whole = try await waitForMovie(session).survey
        session.changeSensitivity(.high)
        let repeated = try await waitForMovie(session).survey
        for (original, revisit) in [(medium, whole), (high, repeated)] {
            // Crops and sensitivity switches should keep the original timing grid.
            original.arrival.withUnsafeBufferPointer { a in
                revisit.arrival.withUnsafeBufferPointer { b in XCTAssertEqual(a.baseAddress, b.baseAddress) }
            }
        }
    }

    @MainActor
    func testCachedSensitivityCannotSurviveReplacementOrClear() async throws {
        let session = Session()
        defer { session.clear() }
        session.preferReducedMotion = true
        session.sample()
        let first = try await waitForMovie(session).survey
        session.changeSensitivity(.high)
        let high = try await waitForMovie(session).survey
        session.changeSensitivity(.balanced)
        session.open(try source())
        let reopened = try await waitForMovie(session).survey
        XCTAssertNotEqual(first.movie.id, reopened.movie.id)
        XCTAssertEqual(reopened.sensitivity, .balanced)
        session.changeSensitivity(.high)
        let replacement = try await waitForMovie(session).survey
        XCTAssertEqual(reopened.movie.id, replacement.movie.id)
        high.arrival.withUnsafeBufferPointer { a in
            replacement.arrival.withUnsafeBufferPointer { b in XCTAssertNotEqual(a.baseAddress, b.baseAddress) }
        }
        session.changeSensitivity(.balanced)
        session.clear()
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertNil(session.scene)
        XCTAssertNil(session.error)
        XCTAssertFalse(session.reframing)
    }

    @MainActor
    func testRealMetalExportForAllViews() async throws {
        let session = Session()
        defer { session.clear() }
        session.preferReducedMotion = true
        session.sample()
        let scene = try await waitForMovie(session)
        var plates = [Data]()
        for (index, mode) in Projection.allCases.enumerated() {
            session.setMode(mode)
            let png = try PrintPlate.png(scene: scene, camera: session.camera, pin: session.pin,
                                         frame: session.frame, level: session.level, dark: index == 1)
            let bitmap = try XCTUnwrap(NSBitmapImageRep(data: png))
            XCTAssertEqual(bitmap.pixelsWide, 2400)
            XCTAssertEqual(bitmap.pixelsHigh, 1680)
            XCTAssertNotEqual(bitmap.colorAt(x: 1200, y: 800), bitmap.colorAt(x: 30, y: 800))
            XCTAssertFalse(plates.contains(png))
            plates.append(png)
        }
    }

    @MainActor
    func testAreaAndPinUndoRetainTimelineAndSelection() async throws {
        let session = Session()
        defer { session.clear() }
        session.preferReducedMotion = true
        session.sample()
        let whole = try await waitForMovie(session)
        session.setMode(.flat)
        session.seek(24)
        let originalPin = session.pin
        session.toggleArea()
        let cropped = try await waitForMovie(session)
        XCTAssertTrue(cropped.survey.focused)
        XCTAssertEqual(session.mode, .relief)
        XCTAssertEqual(session.undoLabel, "Undo Area")
        session.seek(10)
        let a = session.pin
        session.select(a == 0 ? 1 : 0)
        session.undoInspection()
        XCTAssertEqual(session.frame, 10)
        XCTAssertEqual(session.pin, a)
        session.undoInspection()
        let back = try await waitForMovie(session)
        XCTAssertFalse(back.survey.focused)
        XCTAssertEqual(session.frame, 24)
        XCTAssertEqual(session.mode, .flat)
        XCTAssertEqual(session.pin, originalPin)
        XCTAssertEqual(back.survey.arrival, whole.survey.arrival)
        XCTAssertEqual(session.redoLabel, "Redo Area")
        session.redoInspection()
        let next = try await waitForMovie(session)
        XCTAssertEqual(session.frame, 10)
        XCTAssertEqual(next.survey.area, cropped.survey.area)
        session.changeSensitivity(.low)
        XCTAssertNil(session.loading, "A cached selection should return without flashing the loading screen.")
        XCTAssertTrue(session.reframing)
        let changed = try await waitForMovie(session)
        XCTAssertEqual(changed.survey.area, cropped.survey.area)
        XCTAssertFalse(session.history.canUndo)
        session.toggleArea()
        let restored = try await waitForMovie(session)
        XCTAssertFalse(restored.survey.focused)
        XCTAssertEqual(restored.survey.sensitivity, .low)
    }

    @MainActor
    func testAreaReturnReusesTwoRecentGeometries() async throws {
        let session = Session()
        defer { session.clear() }
        session.preferReducedMotion = true
        session.sample()
        let whole = try await waitForMovie(session)
        let area = whole.survey.area.around(whole.survey.peak)
        let tiny = try XCTUnwrap(area.enclosing(.zero, .zero))

        session.setMode(.movie)
        session.seek(77)
        await session.sharpen(session.stillKey)
        XCTAssertNotNil(whole.detail)
        let photo = try whole.colors(at: 77, device: whole.engine.device)
        session.toggleArea()
        let crop = try await waitForMovie(session)
        session.undoInspection()
        let restored = try await waitForMovie(session)
        XCTAssertFalse(restored === whole)
        XCTAssertTrue(restored.field === whole.field)
        XCTAssertTrue(restored.indices === whole.indices)
        XCTAssertEqual(restored.indexCount, whole.indexCount)
        XCTAssertNil(restored.detail)
        XCTAssertFalse(try restored.colors(at: 77, device: restored.engine.device) === photo)
        XCTAssertEqual(session.frame, 77)
        XCTAssertEqual(session.mode, .movie)
        session.redoInspection()
        let redone = try await waitForMovie(session)
        XCTAssertTrue(redone.field === crop.field)

        session.focus(tiny)
        let nested = try await waitForMovie(session)
        XCTAssertEqual(nested.survey.area, tiny)
        session.undoInspection()
        let parent = try await waitForMovie(session)
        XCTAssertTrue(parent.field === crop.field)
        session.undoInspection()
        let outer = try await waitForMovie(session)
        XCTAssertTrue(outer.field === whole.field, "Undo should reuse the full view after two small nested selections.")
        XCTAssertEqual(outer.survey.arrival, whole.survey.arrival)
        session.redoInspection()
        let again = try await waitForMovie(session)
        XCTAssertTrue(again.indices === crop.indices)
        session.toggleArea()
        let full = try await waitForMovie(session)
        XCTAssertTrue(full.field === outer.field)
        XCTAssertEqual(session.frame, whole.survey.movie.end)
        XCTAssertEqual(session.mode, .relief)
    }

    @MainActor
    func testAreaReturnEvictsByBytesAndRecency() async throws {
        let session = Session()
        defer { session.clear() }
        session.preferReducedMotion = true
        session.sample()
        let full = try await waitForMovie(session)
        let origin = full.survey.area
        let large = try XCTUnwrap(origin.enclosing(.zero, CGPoint(x: 0.95, y: 0.95)))
        let small = try XCTUnwrap(origin.enclosing(.zero, CGPoint(x: 0.10, y: 0.10)))
        let other = try XCTUnwrap(origin.enclosing(CGPoint(x: 0.40, y: 0.40), CGPoint(x: 0.50, y: 0.50)))
        let third = try XCTUnwrap(origin.enclosing(CGPoint(x: 0.70, y: 0.70), CGPoint(x: 0.80, y: 0.80)))
        session.focus(large)
        let wide = try await waitForMovie(session)
        XCTAssertGreaterThan(full.areaSnapshot.bufferBytes + wide.areaSnapshot.bufferBytes, Session.areaBufferBudget)
        session.focus(small)
        let first = try await waitForMovie(session)
        session.focus(origin)
        let rebuilt = try await waitForMovie(session)
        XCTAssertFalse(rebuilt.field === full.field)
        XCTAssertEqual(rebuilt.survey.arrival, full.survey.arrival)

        session.focus(small)
        let returned = try await waitForMovie(session)
        XCTAssertTrue(returned.indices === first.indices)
        session.focus(other)
        let middle = try await waitForMovie(session)
        session.focus(third)
        let last = try await waitForMovie(session)
        XCTAssertLessThan(first.areaSnapshot.bufferBytes + middle.areaSnapshot.bufferBytes +
                          last.areaSnapshot.bufferBytes, Session.areaBufferBudget)
        session.focus(origin)
        _ = try await waitForMovie(session)
        session.focus(small)
        let expired = try await waitForMovie(session)
        XCTAssertFalse(expired.field === first.field)
        XCTAssertEqual(expired.survey.arrival, first.survey.arrival)
    }

    @MainActor
    func testAreaBuffersReleaseOnSensitivityReplacementAndClear() async throws {
        final class Buffer {
            weak var value: AnyObject?
            init(_ buffer: AnyObject?) { value = buffer }
        }
        let session = Session()
        defer { session.clear() }
        session.preferReducedMotion = true
        session.sample()
        _ = try await waitForMovie(session)
        let original = Buffer(session.scene?.field)
        session.toggleArea()
        _ = try await waitForMovie(session)
        XCTAssertNotNil(original.value)
        let detail = Buffer(session.scene?.indices)
        session.changeSensitivity(.high)
        _ = try await waitForMovie(session)
        XCTAssertNil(original.value)
        XCTAssertNil(detail.value)
        let changed = Buffer(session.scene?.field)
        session.toggleArea()
        _ = try await waitForMovie(session)
        XCTAssertNotNil(changed.value)
        session.sample()
        _ = try await waitForMovie(session)
        XCTAssertNil(changed.value)
        let replaced = Buffer(session.scene?.indices)
        session.toggleArea()
        _ = try await waitForMovie(session)
        XCTAssertNotNil(replaced.value)
        session.clear()
        XCTAssertNil(replaced.value)
    }

    @MainActor
    func testAreaReturnSurvivesCancellationAndInvalidatesOnReplace() async throws {
        let session = Session()
        defer { session.clear() }
        session.preferReducedMotion = true
        session.sample()
        let first = try await waitForMovie(session)
        session.toggleArea()
        let cropped = try await waitForMovie(session)
        session.undoInspection()
        session.cancel()
        await Task.yield()
        XCTAssertTrue(session.scene === cropped)
        XCTAssertTrue(session.history.canUndo)
        XCTAssertFalse(session.history.canRedo)
        session.open(FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov"))
        for _ in 0..<100 where session.loading != nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNotNil(session.error)
        session.cancel()
        session.toggleArea()
        let full = try await waitForMovie(session)
        XCTAssertTrue(full.field === first.field)
        session.toggleArea()
        _ = try await waitForMovie(session)
        session.changeSensitivity(.low)
        _ = try await waitForMovie(session)
        session.toggleArea()
        let lower = try await waitForMovie(session)
        XCTAssertFalse(lower.field === full.field)
        XCTAssertEqual(lower.survey.sensitivity, .low)
        XCTAssertEqual(lower.survey.arrival, try Survey.measure(first.survey.movie, sensitivity: .low).arrival)
        session.toggleArea()
        _ = try await waitForMovie(session)
        session.undoInspection()
        session.sample()
        let next = try await waitForMovie(session)
        XCTAssertNotEqual(next.survey.movie.id, first.survey.movie.id)
        session.toggleArea()
        let newCrop = try await waitForMovie(session)
        XCTAssertEqual(newCrop.survey.movie.id, next.survey.movie.id)
        XCTAssertFalse(newCrop.indices === cropped.indices)
        session.undoInspection()
        session.clear()
        await Task.yield()
        XCTAssertNil(session.scene)
        XCTAssertFalse(session.history.canUndo)
    }

    @MainActor
    func testSharpFrameFollowsExactTimeAndOrientation() async throws {
        let session = Session()
        defer { session.clear() }
        session.preferReducedMotion = true
        session.sample()
        let scene = try await waitForMovie(session)
        let movie = scene.survey.movie
        session.setMode(.movie)
        session.seek(78)
        let old = session.stillKey
        session.seek(81)
        await session.sharpen(old)
        XCTAssertNil(scene.detail)
        await session.sharpen(session.stillKey)
        let photo = try XCTUnwrap(scene.detail)
        XCTAssertEqual(photo.index,81)
        XCTAssertEqual(photo.image.colorSpace?.name, CGColorSpace.sRGB)
        XCTAssertEqual(photo.image.width, photo.texture.width)
        XCTAssertEqual(photo.texture.width,movie.original.width)
        XCTAssertEqual(photo.texture.height,movie.original.height)
        let g = Geometry(grid:movie.grid, size:.init(width:620,height:395), camera:.movie)
        let image = try scene.engine.printImage(scene:scene,geometry:g,frame:81,level:1,dark:true)
        let bytes = try XCTUnwrap(image.dataProvider?.data)
        let ptr = try XCTUnwrap(CFDataGetBytePtr(bytes))
        var sum = 0
        var n = 0
        for y in stride(from:10,to:movie.grid.height-10,by:19) {
            for x in stride(from:10,to:movie.grid.width-10,by:17) {
                let i = movie.grid.index(x,y)
                let point = g.project(movie.grid.center(i),height:0)
                let offset = Int(point.y*2)*image.bytesPerRow + Int(point.x*2)*4
                let color = movie.frames[81][i]
                for k in 0..<3 {
                    sum += abs(Int(ptr[offset + k]) - Int((color >> (8*k)) & 255))
                    n += 1
                }
            }
        }
        XCTAssertLessThan(Double(sum) / Double(n), 10, "The paused frame and the decoded BGRA image should face the same way.")
        session.togglePlay()
        XCTAssertNil(session.stillKey)
    }

    func testAChangedFileCannotSupplyAnotherStill() async throws {
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        try FileManager.default.copyItem(at:source(), to:temporary)
        defer { try? FileManager.default.removeItem(at: temporary) }
        let result = try await Reader.read(temporary)
        let reference = try XCTUnwrap(result.reference)
        let initial = await reference.still(at:result.end)
        XCTAssertNotNil(initial)
        // Only replace the temporary copy created by this test.
        try Data("Changed file".utf8).write(to:temporary,options:.atomic)
        let stale = await reference.still(at:result.end)
        XCTAssertNil(stale)
    }

    @MainActor
    func testUndoAndSupersededLoadsReleaseTheOldStudy() async throws {
        let session = Session()
        session.preferReducedMotion = true
        session.sample()
        let first = Lifetime(try await waitForMovie(session))
        XCTAssertNotNil(first.study)
        session.nudge(2, 0)
        session.toggleArea()
        let region = Lifetime(try await waitForMovie(session))
        XCTAssertNotNil(region.study)
        XCTAssertTrue(session.history.canUndo)
        XCTAssertNil(first.study)
        session.undoInspection()
        let restored = Lifetime(try await waitForMovie(session))
        XCTAssertNotNil(restored.study)
        XCTAssertNil(region.study)
        session.togglePlay()
        session.toggleArea()
        session.clear()
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertNil(restored.study)
        XCTAssertNil(session.scene)
        XCTAssertFalse(session.history.canUndo)
        XCTAssertFalse(session.history.canRedo)
        XCTAssertFalse(session.playing)
    }

    @MainActor
    private func waitForPrint(_ session: Session) async throws {
        let limit = Date().addingTimeInterval(8)
        while session.exporting && Date() < limit {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertFalse(session.exporting)
    }

    @MainActor
    func testPrintOwnsItsSelectedFrameAndAcceptsOneSaveAtATime() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let session = Session()
        defer { session.clear() }
        session.preferReducedMotion = true
        session.sample()
        let scene = try await waitForMovie(session)
        session.setMode(.movie)
        session.seek(14)
        await session.sharpen(session.stillKey)
        XCTAssertEqual(scene.detail?.index, 14)
        let original = try PrintPlate.png(scene: scene, camera: session.camera, pin: session.pin,
                                         frame: session.frame, level: session.level, dark: false)
        session.printPlate(to: folder, chosen: true)
        XCTAssertFalse(session.canExport)
        XCTAssertTrue(session.canInspect)
        session.printPlate(to: folder)
        session.seek(0)
        session.setMode(.flat)
        scene.detail = nil
        _ = try scene.colors(at: 0, device: scene.engine.device)
        try await waitForPrint(session)
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        XCTAssertEqual(files.count, 1)
        let file = try XCTUnwrap(files.first)
        XCTAssertEqual(session.receipt, file.lastPathComponent)
        XCTAssertEqual(try Data(contentsOf: file), original)
        XCTAssertTrue(session.canExport)
        XCTAssertEqual(session.frame, 0)
    }

    @MainActor
    func testAcceptedPrintSurvivesClearWithoutStaleFeedbackAndReleasesQuit() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let session = Session()
        defer { session.clear() }
        session.sample()
        _ = try await waitForMovie(session)
        session.printPlate(to: folder)
        try await waitForPrint(session)
        XCTAssertEqual(session.error, .export)
        session.cancel()
        XCTAssertTrue(session.canExport)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        session.printPlate(to: folder)
        var replies = [Bool]()
        session.onExportFinished = { replies.append($0) }
        session.clear()
        XCTAssertTrue(session.exporting)
        try await waitForPrint(session)
        XCTAssertEqual(replies, [true])
        XCTAssertNil(session.onExportFinished)
        XCTAssertNil(session.receipt)
        XCTAssertNil(session.error)
        XCTAssertNil(session.scene)
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        XCTAssertEqual(files.count, 1)
        let file = try XCTUnwrap(files.first)
        XCTAssertNotNil(NSBitmapImageRep(data: try Data(contentsOf: file)))
    }

    @MainActor
    func testFailedPrintVetoesQuitAndRespectsNewerImportsAndErrors() async throws {
        let session = Session()
        defer { session.clear() }
        session.sample()
        let source = try await waitForMovie(session)
        let name = source.survey.movie.name
        var answers = [Bool]()
        session.writePlate { throw RenderIssue.render }
        session.onExportFinished = { answers.append($0) }
        session.sample()
        try await waitForPrint(session)
        let replacement = try await waitForMovie(session)
        XCTAssertTrue(replacement !== source)
        XCTAssertEqual(answers, [false])
        XCTAssertEqual(session.unsavedSource, name)
        XCTAssertNil(session.receipt)
        XCTAssertTrue(session.canInspect)

        session.unsavedSource = nil
        session.writePlate { throw CocoaError(.fileWriteNoPermission) }
        session.fail("Newer failure")
        try await waitForPrint(session)
        XCTAssertEqual(session.error, .movie("Newer failure"))
        XCTAssertEqual(session.unsavedSource, name)
    }

    func testRejectRemoteFileHostBeforeDecode() async throws {
        let url = try XCTUnwrap(URL(string: "file://example.invalid/fake.mp4"))
        do {
            _ = try await Reader.read(url)
            XCTFail("The reader accepted a file URL with a remote host.")
        } catch let error as FilmError { XCTAssertEqual(error,.notLocal) }
    }
}
