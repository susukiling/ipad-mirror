import CoreImage
import CoreMedia
import ImageIO
import ReplayKit
import UniformTypeIdentifiers

/// Broadcast Upload Extension: receives the whole iPad screen from ReplayKit,
/// downscales it, JPEG-encodes it and POSTs each frame to the receiver PC.
///
/// Prototype v0 uses MJPEG (simple, works in every browser, no audio).
/// The extension has a hard ~50 MB memory limit, so keep frames small:
/// max width 1280, ~10 fps, and never queue frames - drop them instead.
final class SampleHandler: RPBroadcastSampleHandler {
    private let maxWidth: CGFloat = 1280
    private let minFrameInterval: TimeInterval = 0.1  // ~10 fps
    private let jpegQuality = 0.6

    private let ciContext = CIContext(options: [.cacheIntermediates: false])
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 2
        config.timeoutIntervalForResource = 3
        return URLSession(configuration: config)
    }()

    private let lock = NSLock()
    private var frameURL: URL?
    private var lastSentAt: TimeInterval = 0
    private var inFlight = false

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        guard let url = SharedConfig.frameURL else {
            let error = NSError(
                domain: "com.example.ipadmirror", code: 1,
                userInfo: [NSLocalizedDescriptionKey:
                    "先にiPad Mirrorアプリで受信PCのIPアドレスとキーを保存してください"])
            finishBroadcastWithError(error)
            return
        }
        lock.lock()
        frameURL = url
        lock.unlock()
    }

    override func broadcastFinished() {
        lock.lock()
        frameURL = nil
        lock.unlock()
    }

    override func processSampleBuffer(
        _ sampleBuffer: CMSampleBuffer,
        with sampleBufferType: RPSampleBufferType
    ) {
        guard sampleBufferType == .video,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer)
        else { return }  // audio is not sent in v0

        let now = Date().timeIntervalSince1970
        lock.lock()
        let shouldSend = frameURL != nil && !inFlight
            && now - lastSentAt >= minFrameInterval
        if shouldSend {
            inFlight = true
            lastSentAt = now
        }
        let url = frameURL
        lock.unlock()
        guard shouldSend, let url else { return }

        guard let jpeg = encodeJPEG(pixelBuffer: pixelBuffer, sampleBuffer: sampleBuffer)
        else {
            markDone()
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        session.uploadTask(with: request, from: jpeg) { [weak self] _, _, _ in
            self?.markDone()
        }.resume()
    }

    private func markDone() {
        lock.lock()
        inFlight = false
        lock.unlock()
    }

    private func encodeJPEG(
        pixelBuffer: CVPixelBuffer,
        sampleBuffer: CMSampleBuffer
    ) -> Data? {
        var image = CIImage(cvPixelBuffer: pixelBuffer)

        if let orientation = CMSampleBufferGetAttachment(
            sampleBuffer,
            key: RPVideoSampleOrientationKey as CFString,
            attachmentModeOut: nil) as? NSNumber,
           let cgOrientation = CGImagePropertyOrientation(rawValue: orientation.uint32Value) {
            image = image.oriented(cgOrientation)
        }

        let width = image.extent.width
        if width > maxWidth {
            let scale = maxWidth / width
            image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        }

        guard let cgImage = ciContext.createCGImage(image, from: image.extent)
        else { return nil }

        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(
            destination, cgImage,
            [kCGImageDestinationLossyCompressionQuality: jpegQuality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }
}
