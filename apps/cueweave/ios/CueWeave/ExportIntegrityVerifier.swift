import AVFoundation

struct VideoProbe {
    let videoTracks: Int
    let naturalSize: CGSize
    let duration: Double
    let nominalFrameRate: Float
    let audio: Bool
}

enum ExportIntegrityVerifier {
    static func verify(_ url: URL, sourceHadAudio: Bool, expectedFPS: Float? = nil) async throws -> VideoProbe {
        let asset = AVURLAsset(url: url)
        let videos = try await asset.loadTracks(withMediaType: .video)
        guard let track = videos.first else { throw StudioError.exportFailed }
        let (size, rate) = try await track.load(.naturalSize, .nominalFrameRate)
        let duration = try await asset.load(.duration).seconds
        let audio = try await asset.loadTracks(withMediaType: .audio)
        guard size.width > 0, size.height > 0, duration.isFinite, duration > 0.1,
              !sourceHadAudio || !audio.isEmpty else { throw StudioError.exportFailed }
        if let expectedFPS, abs(expectedFPS-rate) > 1 { throw StudioError.exportFailed }
        let decoder = AVAssetImageGenerator(asset: asset)
        _ = try await decoder.image(at: CMTime(seconds: duration/2, preferredTimescale: 600))
        return VideoProbe(videoTracks: videos.count, naturalSize: size, duration: duration,
                          nominalFrameRate: rate, audio: !audio.isEmpty)
    }
}
