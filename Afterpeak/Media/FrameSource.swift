import AVFoundation
import Foundation

/// Only the exact still being examined needs to be sharp. Keep measured
/// samples available as a fallback if the file moves or no longer matches.
struct FrameSource: Sendable {
    private struct Identity: Equatable, Sendable {
        let size: Int
        let modified: Date
        let fileID: UInt64

        init?(_ url: URL) {
            guard let a = try? FileManager.default.attributesOfItem(atPath: url.path),
                  let size = a[.size] as? NSNumber,
                  let date = a[.modificationDate] as? Date,
                  let number = a[.systemFileNumber] as? NSNumber else { return nil }
            self.size = size.intValue
            modified = date
            fileID = number.uint64Value
        }
    }

    private let url: URL
    private let file: Identity
    private let points: [CMTime]

    init?(url: URL, points: [CMTime]) {
        guard let file = Identity(url) else { return nil }
        self.url = url
        self.file = file
        self.points = points
    }

    func still(at frame: Int) async -> CGImage? {
        guard points.indices.contains(frame), !Task.isCancelled else { return nil }
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        guard Identity(url) == file else { return nil }
        let asset = AVURLAsset(url: url, options: [
            AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue
        ])
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let requested = points[frame]
        guard let result = try? await generator.image(at: requested),
              !Task.isCancelled, abs(result.actualTime.seconds - requested.seconds) < 0.00001,
              Identity(url) == file else { return nil }
        return result.image
    }
}
