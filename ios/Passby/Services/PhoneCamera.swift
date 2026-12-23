import AVFoundation
import CoreImage
import Foundation

/// Capture and encode on one serial queue. Drop frames while Wi-Fi is busy.
nonisolated final class PhoneCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "passby.front-camera")
    private let capture = AVCaptureSession()
    private let context = CIContext()
    private let output = AVCaptureVideoDataOutput()
    private var upload: URLSessionDataTask?
    private var endpoint: URLRequest?
    private var lastFrame: TimeInterval = 0
    private var failures = 0
    private var generation = UUID()
    private var onFailure: (@Sendable () -> Void)?

    func start(base: URL, sessionID: String, key: String, failed: @escaping @Sendable () -> Void) {
        queue.async { [self] in
            guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
                  let input = try? AVCaptureDeviceInput(device: camera) else { failed(); return }
            if capture.inputs.isEmpty {
                capture.sessionPreset = .vga640x480
                guard capture.canAddInput(input) else { failed(); return }
                capture.addInput(input)
                guard capture.canAddOutput(output) else {
                    capture.removeInput(input)
                    failed()
                    return
                }
                capture.addOutput(output)
                output.alwaysDiscardsLateVideoFrames = true
                output.setSampleBufferDelegate(self, queue: queue)
                if let connection = output.connection(with: .video) {
                    if connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
                    if connection.isVideoMirroringSupported {
                        connection.automaticallyAdjustsVideoMirroring = false
                        connection.isVideoMirrored = false
                    }
                }
            }
            let url = base.appending(path: "api/camera").appending(queryItems: [URLQueryItem(name: "sessionId", value: sessionID)])
            var request = URLRequest(url: url, timeoutInterval: 3)
            request.httpMethod = "POST"
            request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
            request.setValue(key, forHTTPHeaderField: "X-Passby-Camera")
            endpoint = request
            onFailure = failed
            failures = 0
            capture.startRunning()
            if !capture.isRunning { close(); failed() }
        }
    }

    func stop() {
        queue.async { self.close() }
    }

    private func close() {
        generation = UUID()
        endpoint = nil
        upload?.cancel()
        upload = nil
        onFailure = nil
        if capture.isRunning { capture.stopRunning() }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        let now = ProcessInfo.processInfo.systemUptime
        guard var request = endpoint, upload == nil, now - lastFrame >= 0.09,
              let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastFrame = now
        guard let data = context.jpegRepresentation(of: CIImage(cvPixelBuffer: buffer),
            colorSpace: CGColorSpaceCreateDeviceRGB(),
            options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.58]) else { return }
        request.httpBody = data
        let token = generation
        upload = URLSession.shared.dataTask(with: request) { [weak self] _, response, _ in
            guard let self else { return }
            let status = (response as? HTTPURLResponse)?.statusCode
            self.queue.async {
                guard token == self.generation else { return }
                self.upload = nil
                self.failures = status == 204 ? 0 : self.failures + 1
                if status == 410 || status == 403 || self.failures >= 3 {
                    let failed = self.onFailure
                    self.close()
                    failed?()
                }
            }
        }
        upload?.resume()
    }
}
