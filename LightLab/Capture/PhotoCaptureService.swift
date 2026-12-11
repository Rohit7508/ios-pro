import AVFoundation
import Foundation

enum PhotoCaptureError: LocalizedError {
    case noData

    var errorDescription: String? {
        switch self {
        case .noData:
            return "The captured photo could not be encoded."
        }
    }
}

/// Captures original stills independently of the live preview.
final class PhotoCaptureService: NSObject {
    let output = AVCapturePhotoOutput()

    private let saver: MediaLibrarySaver
    private let lock = NSLock()
    private var completions: [Int64: (Result<Void, Error>) -> Void] = [:]

    init(saver: MediaLibrarySaver) {
        self.saver = saver
        super.init()
    }

    @discardableResult
    func attach(to session: AVCaptureSession) -> Bool {
        guard session.canAddOutput(output) else { return false }
        session.addOutput(output)
        output.maxPhotoQualityPrioritization = .quality
        if output.isAppleProRAWSupported {
            output.isAppleProRAWEnabled = true
        }
        return true
    }

    func applyMaxPhotoDimensions(for format: AVCaptureDevice.Format) {
        let supported = format.supportedMaxPhotoDimensions
        guard let largest = supported.max(by: {
            Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height)
        }) else { return }
        output.maxPhotoDimensions = largest
    }

    var isProRAWReady: Bool {
        output.isAppleProRAWSupported && output.isAppleProRAWEnabled
    }

    var isHEIFSupported: Bool {
        output.availablePhotoCodecTypes.contains(.hevc)
    }

    /// Captures one original still. Must be called on the camera session queue.
    func capturePhoto(
        preferProRAW: Bool,
        orientation: AVCaptureVideoOrientation,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        let settings = makeSettings(preferProRAW: preferProRAW)

        if let connection = output.connection(with: .video),
           connection.isVideoOrientationSupported {
            connection.videoOrientation = orientation
        }

        lock.lock()
        completions[settings.uniqueID] = completion
        lock.unlock()

        output.capturePhoto(with: settings, delegate: self)
    }

    private func makeSettings(preferProRAW: Bool) -> AVCapturePhotoSettings {
        let codec = MediaCapturePlanner.photoCodec(
            proRAWRequested: preferProRAW,
            proRAWSupported: isProRAWReady,
            heifSupported: isHEIFSupported
        )

        let settings: AVCapturePhotoSettings
        switch codec {
        case .appleProRAW:
            let rawFormat = output.availableRawPhotoPixelFormatTypes
                .map(\.uint32Value)
                .first(where: { AVCapturePhotoOutput.isAppleProRAWPixelFormat($0) })
            if let rawFormat {
                settings = AVCapturePhotoSettings(rawPixelFormatType: rawFormat)
            } else if isHEIFSupported {
                settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
            } else {
                settings = AVCapturePhotoSettings()
            }
        case .heif:
            settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
        case .jpeg:
            settings = AVCapturePhotoSettings()
        }

        settings.photoQualityPrioritization = .quality
        let dimensions = output.maxPhotoDimensions
        if dimensions.width > 0 && dimensions.height > 0 {
            settings.maxPhotoDimensions = dimensions
        }
        return settings
    }

    private func takeCompletion(for id: Int64) -> ((Result<Void, Error>) -> Void)? {
        lock.lock()
        defer { lock.unlock() }
        return completions.removeValue(forKey: id)
    }
}

extension PhotoCaptureService: AVCapturePhotoCaptureDelegate {
    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        let completion = takeCompletion(for: photo.resolvedSettings.uniqueID)
        if let error {
            completion?(.failure(error))
            return
        }
        guard let data = photo.fileDataRepresentation() else {
            completion?(.failure(PhotoCaptureError.noData))
            return
        }
        saver.savePhoto(data: data, completion: completion ?? { _ in })
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: Error?
    ) {
        guard let completion = takeCompletion(for: resolvedSettings.uniqueID) else { return }
        completion(.failure(error ?? PhotoCaptureError.noData))
    }
}
