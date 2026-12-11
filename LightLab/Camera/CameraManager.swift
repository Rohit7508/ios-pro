import AVFoundation
import Combine
import Foundation

/// Requests camera access before creating a session and serializes all session work off the UI thread.
final class CameraManager: ObservableObject {
    @Published private(set) var permissionState: CameraPermissionState
    @Published private(set) var errorMessage: String?
    @Published private(set) var isStarting = false
    @Published private(set) var session: AVCaptureSession?
    @Published private(set) var capabilities: CaptureCapabilities?
    @Published private(set) var isRecording = false
    @Published private(set) var statusMessage: String?

    private let sessionQueue = DispatchQueue(label: "com.lightlab.camera.session")
    private let photoService: PhotoCaptureService
    private let videoService: VideoRecordingService
    private var captureSession: AVCaptureSession?
    private var activeDevice: AVCaptureDevice?
    private var isConfigured = false
    private var photoCaptureAvailable = false
    private var videoRecordingAvailable = false
    @MainActor private var shouldRun = false
    @MainActor private var sessionStartQueued = false
    @MainActor private var restartAfterCurrentStart = false

    init() {
        let saver = MediaLibrarySaver()
        photoService = PhotoCaptureService(saver: saver)
        videoService = VideoRecordingService(saver: saver)
        permissionState = CameraPermissionState(
            authorizationStatus: AVCaptureDevice.authorizationStatus(for: .video)
        )
        videoService.recordingStateChanged = { [weak self] recording in
            Task { @MainActor in
                self?.isRecording = recording
            }
        }
    }

    /// Gets permission first, then creates, configures, and starts the preview on the session queue.
    @MainActor
    func start() async {
        if isStarting {
            if !shouldRun, sessionStartQueued {
                restartAfterCurrentStart = true
            }
            shouldRun = true
            return
        }

        restartAfterCurrentStart = false
        shouldRun = true
        isStarting = true
        errorMessage = nil
        defer {
            isStarting = false
            if restartAfterCurrentStart, shouldRun {
                restartAfterCurrentStart = false
                Task { await start() }
            }
        }

        var status = AVCaptureDevice.authorizationStatus(for: .video)
        if status == .notDetermined {
            let granted = await withCheckedContinuation { continuation in
                AVCaptureDevice.requestAccess(for: .video) { granted in
                    continuation.resume(returning: granted)
                }
            }
            status = granted ? .authorized : .denied
        }

        permissionState = CameraPermissionState(authorizationStatus: status)
        guard status == .authorized else {
            errorMessage = permissionState.guidance
            return
        }
        guard shouldRun else { return }

        sessionStartQueued = true
        let result: CameraStartResult = await withCheckedContinuation { continuation in
            sessionQueue.async { [weak self] in
                guard let self else {
                    continuation.resume(
                        returning: CameraStartResult(
                            session: nil,
                            errorMessage: "The camera could not be started.",
                            capabilities: nil
                        )
                    )
                    return
                }

                do {
                    let session = try self.configureAndStart()
                    continuation.resume(
                        returning: CameraStartResult(
                            session: session,
                            errorMessage: nil,
                            capabilities: self.buildCapabilities()
                        )
                    )
                } catch {
                    continuation.resume(
                        returning: CameraStartResult(
                            session: nil,
                            errorMessage: error.localizedDescription,
                            capabilities: nil
                        )
                    )
                }
            }
        }
        sessionStartQueued = false

        guard shouldRun else { return }
        session = result.session
        errorMessage = result.errorMessage
        if let capabilities = result.capabilities {
            self.capabilities = capabilities
        }
    }

    /// Stops capture on the same queue as configuration and clears the displayed preview.
    @MainActor
    func stop() {
        shouldRun = false
        session = nil
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.videoService.isRecording {
                self.videoService.stopRecording()
            }
            guard let session = self.captureSession, session.isRunning else { return }
            session.stopRunning()
        }
    }

    /// Captures an original still and reports capture or Photos authorization errors in the UI.
    @MainActor
    func capturePhoto() {
        guard session != nil, photoCaptureAvailable else { return }
        statusMessage = nil
        sessionQueue.async { [weak self] in
            guard let self else { return }
            guard self.captureSession?.isRunning == true else {
                self.reportCaptureError(CameraOperationError.sessionNotRunning)
                return
            }
            self.photoService.capturePhoto(preferProRAW: false, orientation: .portrait) { [weak self] result in
                self?.reportCaptureResult(result, successMessage: "Photo saved to your library.")
            }
        }
    }

    /// Starts or stops original video recording when the active camera supports it.
    @MainActor
    func toggleRecording() {
        guard session != nil else { return }
        guard videoRecordingAvailable else {
            statusMessage = "Video recording isn't available in this configuration."
            return
        }
        statusMessage = nil
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.videoService.isRecording {
                self.videoService.stopRecording()
                return
            }
            guard self.captureSession?.isRunning == true else {
                self.reportCaptureError(CameraOperationError.sessionNotRunning)
                return
            }
            self.videoService.startRecording(
                preferProRes: true,
                orientation: .portrait
            ) { [weak self] result in
                self?.reportCaptureResult(result, successMessage: "Video saved to your library.")
            }
        }
    }

    /// Runs only on sessionQueue; the selected format comes directly from this device's formats.
    private func configureAndStart() throws -> AVCaptureSession {
        if captureSession == nil {
            captureSession = AVCaptureSession()
        }
        guard let session = captureSession else {
            throw CameraStartupError.sessionUnavailable
        }

        if !isConfigured {
            guard let device = AVCaptureDevice.default(
                .builtInWideAngleCamera,
                for: .video,
                position: .back
            ) else {
                throw CameraStartupError.noCameraAvailable
            }
            guard let supportedFormat = device.formats.first else {
                throw CameraStartupError.noSupportedFormat
            }

            let input: AVCaptureDeviceInput
            do {
                input = try AVCaptureDeviceInput(device: device)
            } catch {
                throw CameraStartupError.inputCreationFailed(error.localizedDescription)
            }

            session.beginConfiguration()
            defer { session.commitConfiguration() }

            do {
                try device.lockForConfiguration()
            } catch {
                throw CameraStartupError.deviceConfigurationFailed(error.localizedDescription)
            }
            defer { device.unlockForConfiguration() }

            guard session.canAddInput(input) else {
                throw CameraStartupError.cannotAddCameraInput
            }
            session.addInput(input)

            guard session.canSetSessionPreset(.inputPriority) else {
                session.removeInput(input)
                throw CameraStartupError.inputPriorityUnavailable
            }
            session.sessionPreset = .inputPriority
            device.activeFormat = supportedFormat

            photoCaptureAvailable = photoService.attach(to: session)
            if photoCaptureAvailable {
                photoService.applyMaxPhotoDimensions(for: device.activeFormat)
            }
            videoRecordingAvailable = videoService.attach(to: session)

            activeDevice = device
            isConfigured = true
        }

        if !session.isRunning {
            session.startRunning()
        }
        guard session.isRunning else {
            throw CameraStartupError.failedToStart
        }
        return session
    }

    /// Builds a capability snapshot from the configured device and attached outputs.
    private func buildCapabilities() -> CaptureCapabilities? {
        guard let device = activeDevice else { return nil }
        let format = device.activeFormat

        let maxDimensions: PhotoPixelDimensions?
        let outputDimensions = photoService.output.maxPhotoDimensions
        if outputDimensions.width > 0 && outputDimensions.height > 0 {
            maxDimensions = PhotoPixelDimensions(
                width: Int(outputDimensions.width),
                height: Int(outputDimensions.height)
            )
        } else {
            let supported = format.supportedMaxPhotoDimensions.map {
                PhotoPixelDimensions(width: Int($0.width), height: Int($0.height))
            }
            maxDimensions = MediaCapturePlanner.highestPhotoDimensions(from: supported)
        }

        let heifSupported = photoCaptureAvailable && photoService.isHEIFSupported
        let proRAWSupported = photoCaptureAvailable && photoService.output.isAppleProRAWSupported
        let availableVideoCodecs = videoRecordingAvailable ? videoService.availableVideoCodecTypes : []
        let proResAvailable = availableVideoCodecs.contains(.proRes422)

        return CaptureCapabilities(
            photoCaptureAvailable: photoCaptureAvailable,
            supportsHEIF: heifSupported,
            supportsProRAW: proRAWSupported,
            supportsProRes: proResAvailable,
            maxPhotoDimensions: photoCaptureAvailable ? maxDimensions : nil,
            photoCodec: MediaCapturePlanner.photoCodec(
                proRAWRequested: false,
                proRAWSupported: proRAWSupported,
                heifSupported: heifSupported
            ),
            videoCodec: MediaCapturePlanner.videoCodec(
                proResRequested: true,
                proResAvailable: proResAvailable,
                hevcAvailable: availableVideoCodecs.contains(.hevc)
            ),
            videoRecordingAvailable: videoRecordingAvailable
        )
    }

    private func reportCaptureResult(
        _ result: Result<Void, Error>,
        successMessage: String
    ) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            switch result {
            case .success:
                self.statusMessage = successMessage
            case .failure(let error):
                self.errorMessage = error.localizedDescription
            }
        }
    }

    private func reportCaptureError(_ error: Error) {
        Task { @MainActor [weak self] in
            self?.errorMessage = error.localizedDescription
        }
    }
}

/// Carries queue startup results back to the main thread.
private struct CameraStartResult {
    let session: AVCaptureSession?
    let errorMessage: String?
    let capabilities: CaptureCapabilities?
}

private enum CameraOperationError: LocalizedError {
    case sessionNotRunning

    var errorDescription: String? {
        "The camera session is not running."
    }
}

/// Describes camera setup failures surfaced by the SwiftUI screen.
private enum CameraStartupError: LocalizedError {
    case sessionUnavailable
    case noCameraAvailable
    case noSupportedFormat
    case inputCreationFailed(String)
    case deviceConfigurationFailed(String)
    case cannotAddCameraInput
    case inputPriorityUnavailable
    case failedToStart

    var errorDescription: String? {
        switch self {
        case .sessionUnavailable:
            return "The camera session could not be created."
        case .noCameraAvailable:
            return "No rear camera is available on this device."
        case .noSupportedFormat:
            return "The rear camera has no supported video formats."
        case .inputCreationFailed(let detail):
            return "The camera could not be prepared: \(detail)"
        case .deviceConfigurationFailed(let detail):
            return "The camera could not be configured: \(detail)"
        case .cannotAddCameraInput:
            return "The camera input could not be added to the preview session."
        case .inputPriorityUnavailable:
            return "The camera cannot use its selected supported format."
        case .failedToStart:
            return "The camera session did not start."
        }
    }
}
