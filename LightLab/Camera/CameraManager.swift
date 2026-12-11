import AVFoundation
import Combine
import Foundation

/// Requests camera access before creating a session and serializes all session work off the UI thread.
final class CameraManager: ObservableObject {
    @Published private(set) var permissionState: CameraPermissionState
    @Published private(set) var errorMessage: String?
    @Published private(set) var isStarting = false
    @Published private(set) var session: AVCaptureSession?

    private let sessionQueue = DispatchQueue(label: "com.lightlab.camera.session")
    private var captureSession: AVCaptureSession?
    private var isConfigured = false
    @MainActor private var shouldRun = false
    @MainActor private var sessionStartQueued = false
    @MainActor private var restartAfterCurrentStart = false

    init() {
        permissionState = CameraPermissionState(
            authorizationStatus: AVCaptureDevice.authorizationStatus(for: .video)
        )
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
                            errorMessage: "The camera could not be started."
                        )
                    )
                    return
                }

                do {
                    let session = try self.configureAndStart()
                    continuation.resume(
                        returning: CameraStartResult(session: session, errorMessage: nil)
                    )
                } catch {
                    continuation.resume(
                        returning: CameraStartResult(session: nil, errorMessage: error.localizedDescription)
                    )
                }
            }
        }
        sessionStartQueued = false

        guard shouldRun else { return }
        session = result.session
        errorMessage = result.errorMessage
    }

    /// Stops capture on the same queue as configuration and clears the displayed preview.
    @MainActor
    func stop() {
        shouldRun = false
        session = nil
        sessionQueue.async { [weak self] in
            guard let self, let session = self.captureSession, session.isRunning else { return }
            session.stopRunning()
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
}

/// Carries queue startup results back to the main thread for display.
private struct CameraStartResult {
    let session: AVCaptureSession?
    let errorMessage: String?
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
