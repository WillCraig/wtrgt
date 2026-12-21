import AVFoundation
import os
import VideoToolbox

/// Movie recording plus a sampled video-data output for live recognition.
/// Session work stays off the main thread. The preview layer is attached on
/// the main thread. Not compiled in the authoring environment.
final class CaptureSession: NSObject, @unchecked Sendable {
    let session = AVCaptureSession()
    private let movieOutput = AVCaptureMovieFileOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let sessionQueue = DispatchQueue(label: "com.willcraig.wtrgt.capture.session")
    private let sampleQueue = DispatchQueue(label: "com.willcraig.wtrgt.capture.samples")
    private let logger = Logger(subsystem: "com.willcraig.wtrgt", category: "capture")
    private var device: AVCaptureDevice?
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var rotationObservation: NSKeyValueObservation?
    private var captureRotationObservation: NSKeyValueObservation?
    private var captureAngle: CGFloat = 0
    private var observers: [NSObjectProtocol] = []
    private weak var previewLayer: AVCaptureVideoPreviewLayer?
    private weak var coordinatorPreviewLayer: AVCaptureVideoPreviewLayer?
    private var configured = false
    private var frameCounter = 0
    private let lock = NSLock()
    private var frameHandler: (@Sendable (LiveFrame) -> Void)?
    private var stateHandler: (@Sendable (Bool) -> Void)?
    private var finishHandler: (@Sendable (URL?, String?) -> Void)?
    private var failureHandler: (@Sendable (String) -> Void)?

    func setHandlers(
        frames: @escaping @Sendable (LiveFrame) -> Void,
        recording: @escaping @Sendable (Bool) -> Void,
        finished: @escaping @Sendable (URL?, String?) -> Void,
        failed: @escaping @Sendable (String) -> Void
    ) {
        lock.lock()
        frameHandler = frames
        stateHandler = recording
        finishHandler = finished
        failureHandler = failed
        lock.unlock()
    }

    func prepare() async -> String? {
        let authorized = await authorizationGranted()
        guard authorized else { return "Camera access is off." }
        return await withCheckedContinuation { continuation in
            sessionQueue.async {
                continuation.resume(returning: self.configureIfNeeded())
            }
        }
    }

    func start() {
        sessionQueue.async {
            guard !self.session.isRunning else { return }
            self.session.startRunning()
        }
    }

    func stop() {
        sessionQueue.async {
            if self.movieOutput.isRecording {
                self.movieOutput.stopRecording()
            }
            if self.session.isRunning {
                self.session.stopRunning()
            }
        }
    }

    func startRecording(to url: URL) {
        sessionQueue.async {
            guard !self.movieOutput.isRecording else { return }
            self.applyCaptureAngle()
            if FileManager.default.fileExists(atPath: url.path) {
                try? FileManager.default.removeItem(at: url)
            }
            self.movieOutput.startRecording(to: url, recordingDelegate: self)
        }
    }

    func stopRecording() {
        sessionQueue.async {
            guard self.movieOutput.isRecording else { return }
            self.movieOutput.stopRecording()
        }
    }

    func attach(preview: AVCaptureVideoPreviewLayer) {
        preview.session = session
        preview.videoGravity = .resizeAspectFill
        previewLayer = preview
        installRotationCoordinatorIfNeeded()
    }

    /// Creates the rotation coordinator once a device and preview layer both
    /// exist. `attach` can run before the session is configured on a cold
    /// start, so `configureIfNeeded` calls this again after setting `device`.
    private func installRotationCoordinatorIfNeeded() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.installRotationCoordinatorIfNeeded()
            }
            return
        }
        guard let device, let preview = previewLayer else { return }
        if rotationCoordinator != nil, coordinatorPreviewLayer === preview {
            return
        }
        rotationObservation?.invalidate()
        captureRotationObservation?.invalidate()
        let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: preview)
        rotationCoordinator = coordinator
        coordinatorPreviewLayer = preview
        lock.lock()
        captureAngle = coordinator.videoRotationAngleForHorizonLevelCapture
        lock.unlock()
        rotationObservation = coordinator.observe(
            \.videoRotationAngleForHorizonLevelPreview,
            options: [.initial, .new]
        ) { [weak self] coordinator, _ in
            let angle = coordinator.videoRotationAngleForHorizonLevelPreview
            DispatchQueue.main.async {
                self?.applyPreviewAngle(angle)
            }
        }
        captureRotationObservation = coordinator.observe(
            \.videoRotationAngleForHorizonLevelCapture,
            options: [.initial, .new]
        ) { [weak self] coordinator, _ in
            let angle = coordinator.videoRotationAngleForHorizonLevelCapture
            guard let self else { return }
            self.lock.lock()
            self.captureAngle = angle
            self.lock.unlock()
            self.sessionQueue.async {
                self.applyCaptureAngle()
            }
        }
        applyPreviewAngle(coordinator.videoRotationAngleForHorizonLevelPreview)
        sessionQueue.async {
            self.applyCaptureAngle()
        }
    }

    private func applyPreviewAngle(_ angle: CGFloat) {
        guard let connection = previewLayer?.connection,
              connection.isVideoRotationAngleSupported(angle) else { return }
        connection.videoRotationAngle = angle
    }

    private func authorizationGranted() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .video)
        case .denied, .restricted:
            return false
        @unknown default:
            return false
        }
    }

    private func configureIfNeeded() -> String? {
        if configured { return nil }
        session.beginConfiguration()
        session.sessionPreset = .high
        defer { session.commitConfiguration() }

        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: camera),
              session.canAddInput(input) else {
            return "This device has no camera wtrgt can use."
        }
        session.addInput(input)
        device = camera

        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ]
        videoOutput.setSampleBufferDelegate(self, queue: sampleQueue)
        guard session.canAddOutput(videoOutput) else {
            return "Live recognition could not be attached to the camera."
        }
        session.addOutput(videoOutput)

        guard session.canAddOutput(movieOutput) else {
            return "Video recording could not be started."
        }
        session.addOutput(movieOutput)
        configured = true
        observeInterruptions()
        DispatchQueue.main.async { [weak self] in
            self?.installRotationCoordinatorIfNeeded()
        }
        logger.info("Capture session configured")
        return nil
    }

    private func applyCaptureAngle() {
        lock.lock()
        let angle = captureAngle
        lock.unlock()
        for output in [movieOutput as AVCaptureOutput, videoOutput] {
            guard let connection = output.connection(with: .video),
                  connection.isVideoRotationAngleSupported(angle) else { continue }
            connection.videoRotationAngle = angle
        }
    }

    private func observeInterruptions() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: AVCaptureSession.wasInterruptedNotification,
            object: session,
            queue: nil
        ) { [weak self] _ in
            self?.sessionQueue.async { self?.emitFailure("The camera was interrupted.") }
        })
        observers.append(center.addObserver(
            forName: AVCaptureSession.interruptionEndedNotification,
            object: session,
            queue: nil
        ) { [weak self] _ in
            self?.sessionQueue.async { self?.logger.info("Capture interruption ended") }
        })
        observers.append(center.addObserver(
            forName: AVCaptureSession.runtimeErrorNotification,
            object: session,
            queue: nil
        ) { [weak self] notification in
            self?.sessionQueue.async {
                guard let self else { return }
                let error = notification.userInfo?[AVCaptureSessionErrorKey] as? AVError
                if error?.code == .mediaServicesWereReset {
                    self.session.startRunning()
                } else {
                    self.emitFailure("The camera stopped unexpectedly.")
                }
            }
        })
    }

    private func emitFailure(_ message: String) {
        lock.lock()
        let handler = failureHandler
        lock.unlock()
        handler?(message)
    }

    private func copiedImage(from sampleBuffer: CMSampleBuffer) -> CGImage? {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return nil }
        var image: CGImage?
        let status = VTCreateCGImageFromCVPixelBuffer(buffer, options: nil, imageOut: &image)
        guard status == noErr else { return nil }
        return image
    }
}

extension CaptureSession: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard movieOutput.isRecording else { return }
        frameCounter += 1
        guard frameCounter.isMultiple(of: 8) else { return }
        guard let image = copiedImage(from: sampleBuffer) else { return }
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        let frame = LiveFrame(image: image, time: time.isFinite ? time : 0)
        lock.lock()
        let handler = frameHandler
        lock.unlock()
        handler?(frame)
    }
}

final class LiveFrame: @unchecked Sendable {
    let image: CGImage
    let time: Double

    init(image: CGImage, time: Double) {
        self.image = image
        self.time = time
    }
}

extension CaptureSession: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(
        _ output: AVCaptureFileOutput,
        didStartRecordingTo fileURL: URL,
        from connections: [AVCaptureConnection]
    ) {
        lock.lock()
        let handler = stateHandler
        lock.unlock()
        handler?(true)
    }

    func fileOutput(
        _ output: AVCaptureFileOutput,
        didFinishRecordingTo outputFileURL: URL,
        from connections: [AVCaptureConnection],
        error: Error?
    ) {
        lock.lock()
        let state = stateHandler
        let finished = finishHandler
        lock.unlock()
        state?(false)
        if let error {
            let nsError = error as NSError
            let saved = nsError.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool == true
                || FileManager.default.fileExists(atPath: outputFileURL.path)
            if !saved {
                try? FileManager.default.removeItem(at: outputFileURL)
                finished?(nil, error.localizedDescription)
                return
            }
        }
        finished?(outputFileURL, nil)
    }
}
