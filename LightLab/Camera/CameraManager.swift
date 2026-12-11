import AVFoundation
import Combine
import Foundation

/// Owns camera permission and the capture session; all session mutations run serially off the UI thread.
final class CameraManager: ObservableObject {
    @Published private(set) var permissionState: CameraPermissionState
    @Published private(set) var errorMessage: String?
    @Published private(set) var isStarting = false

    let session = AVCaptureSession()

    private let sessionQueue = DispatchQueue(label: "com.lightlab.camera.session")
    private var isConfigured = false
    @MainActor private var shouldRun = false

    init() {
        permissionState = CameraPermissionState(
            authorizationStatus: AVCaptureDevice.authorizationStatus(for: .video)
        )
    }

    /// Requests access only after a user action, then configures and starts the preview session.
    @MainActor
    func start() async {
        shouldRun = true
        guard !isStarting else { return }
        isStarting = true
        errorMessage = nil
        defer { isStarting = false }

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

        let startupError: String? = await withCheckedContinuation { continuation in
            sessionQueue.async { [weak self] in
                guard let self else {
                    continuation.resume(returning: "The camera could not be started.")
                    return
                }

                do {
                    try self.configureIfNeeded()
                    if !self.session.isRunning {
                        self.session.startRunning()
                    }
                    continuation.resume(
                        returning: self.session.isRunning ? nil : CameraStartupError.failedToStart.localizedDescription
                    )
                } catch {
                    continuation.resume(returning: error.localizedDescription)
                }
            }
        }
        errorMessage = startupError
    }

    /// Stops capture on the same queue used for setup, preserving session-operation ordering.
    @MainActor
    func stop() {
        shouldRun = false
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }

    private func configureIfNeeded() throws {
        guard !isConfigured else { return }
        guard let device = AVCaptureDevice.default(
            .builtInWideAngleCamera,
            for: .video,
            position: .back
        ) else {
            throw CameraStartupError.noCameraAvailable
        }

        let input: AVCaptureDeviceInput
        do {
            input = try AVCaptureDeviceInput(device: device)
        } catch {
            throw CameraStartupError.inputCreationFailed(error.localizedDescription)
        }

        session.beginConfiguration()
        defer { session.commitConfiguration() }

        guard session.canAddInput(input) else {
            throw CameraStartupError.cannotAddCameraInput
        }
        session.addInput(input)
        if session.canSetSessionPreset(.high) {
            session.sessionPreset = .high
        }
        isConfigured = true
    }
}

/// Describes the specific setup failures surfaced by the camera screen.
private enum CameraStartupError: LocalizedError {
    case noCameraAvailable
    case inputCreationFailed(String)
    case cannotAddCameraInput
    case failedToStart

    var errorDescription: String? {
        switch self {
        case .noCameraAvailable:
            return "No rear camera is available on this device."
        case .inputCreationFailed(let detail):
            return "The camera could not be prepared: \(detail)"
        case .cannotAddCameraInput:
            return "The camera input could not be added to the preview session."
        case .failedToStart:
            return "The camera session did not start."
        }
    }
}
