import AVFoundation
import Foundation

enum VideoRecordingError: LocalizedError {
    case alreadyRecording
    case noConnection

    var errorDescription: String? {
        switch self {
        case .alreadyRecording:
            return "A recording is already in progress."
        case .noConnection:
            return "The video output has no active connection."
        }
    }
}

/// Records video without adding microphone capture.
final class VideoRecordingService: NSObject {
    let output = AVCaptureMovieFileOutput()

    private let saver: MediaLibrarySaver
    private let stateLock = NSLock()
    private var completion: ((Result<Void, Error>) -> Void)?
    private var isStarting = false
    private var shouldStopWhenStarted = false

    var recordingStateChanged: ((Bool) -> Void)?

    init(saver: MediaLibrarySaver) {
        self.saver = saver
        super.init()
    }

    @discardableResult
    func attach(to session: AVCaptureSession) -> Bool {
        guard session.canAddOutput(output) else { return false }
        session.addOutput(output)
        return true
    }

    var isRecording: Bool {
        let outputIsRecording = output.isRecording
        stateLock.lock()
        defer { stateLock.unlock() }
        return isStarting || outputIsRecording
    }

    var availableVideoCodecTypes: [AVVideoCodecType] {
        output.availableVideoCodecTypes
    }

    /// Starts recording. Must be called on the camera session queue.
    func startRecording(
        preferProRes: Bool,
        orientation: AVCaptureVideoOrientation,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        guard !isRecording else {
            completion(.failure(VideoRecordingError.alreadyRecording))
            return
        }
        guard let connection = output.connection(with: .video) else {
            completion(.failure(VideoRecordingError.noConnection))
            return
        }
        if connection.isVideoOrientationSupported {
            connection.videoOrientation = orientation
        }

        let available = output.availableVideoCodecTypes
        let choice = MediaCapturePlanner.videoCodec(
            proResRequested: preferProRes,
            proResAvailable: available.contains(.proRes422),
            hevcAvailable: available.contains(.hevc)
        )
        let selected: AVVideoCodecType
        switch choice {
        case .proRes:
            selected = .proRes422
        case .hevc:
            selected = .hevc
        case .h264:
            selected = .h264
        }
        if available.contains(selected) {
            output.setOutputSettings([AVVideoCodecKey: selected], for: connection)
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mov")

        let outputIsRecording = output.isRecording
        stateLock.lock()
        guard !isStarting, !outputIsRecording else {
            stateLock.unlock()
            completion(.failure(VideoRecordingError.alreadyRecording))
            return
        }
        self.completion = completion
        isStarting = true
        stateLock.unlock()
        output.startRecording(to: url, recordingDelegate: self)
    }

    func stopRecording() {
        stateLock.lock()
        let starting = isStarting
        if starting {
            shouldStopWhenStarted = true
            stateLock.unlock()
            return
        }
        stateLock.unlock()
        guard output.isRecording else { return }
        output.stopRecording()
    }
}

extension VideoRecordingService: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(
        _ output: AVCaptureFileOutput,
        didStartRecordingTo fileURL: URL,
        from connections: [AVCaptureConnection]
    ) {
        stateLock.lock()
        isStarting = false
        let stopImmediately = shouldStopWhenStarted
        shouldStopWhenStarted = false
        stateLock.unlock()
        recordingStateChanged?(true)
        if stopImmediately {
            output.stopRecording()
        }
    }

    func fileOutput(
        _ output: AVCaptureFileOutput,
        didFinishRecordingTo outputFileURL: URL,
        from connections: [AVCaptureConnection],
        error: Error?
    ) {
        stateLock.lock()
        isStarting = false
        shouldStopWhenStarted = false
        let completion = self.completion
        self.completion = nil
        stateLock.unlock()
        recordingStateChanged?(false)

        if let error {
            try? FileManager.default.removeItem(at: outputFileURL)
            completion?(.failure(error))
            return
        }
        saver.saveVideo(at: outputFileURL) { result in
            try? FileManager.default.removeItem(at: outputFileURL)
            completion?(result)
        }
    }
}
