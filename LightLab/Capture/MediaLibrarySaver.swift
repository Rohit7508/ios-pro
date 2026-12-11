import Foundation
import Photos

enum MediaLibraryError: LocalizedError {
    case notAuthorized
    case unknown

    var errorDescription: String? {
        switch self {
        case .notAuthorized:
            return "Permission to add to your photo library is needed to save captures."
        case .unknown:
            return "The capture could not be saved."
        }
    }
}

/// Saves captured originals using add-only Photos access.
final class MediaLibrarySaver {
    func savePhoto(data: Data, completion: @escaping (Result<Void, Error>) -> Void) {
        requestAddAccess { granted in
            guard granted else {
                completion(.failure(MediaLibraryError.notAuthorized))
                return
            }
            PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(
                    with: .photo,
                    data: data,
                    options: PHAssetResourceCreationOptions()
                )
            } completionHandler: { success, error in
                Self.finish(success, error, completion)
            }
        }
    }

    func saveVideo(at url: URL, completion: @escaping (Result<Void, Error>) -> Void) {
        requestAddAccess { granted in
            guard granted else {
                completion(.failure(MediaLibraryError.notAuthorized))
                return
            }
            PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                let options = PHAssetResourceCreationOptions()
                options.shouldMoveFile = false
                request.addResource(with: .video, fileURL: url, options: options)
            } completionHandler: { success, error in
                Self.finish(success, error, completion)
            }
        }
    }

    private func requestAddAccess(_ handler: @escaping (Bool) -> Void) {
        let status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        switch status {
        case .authorized, .limited:
            handler(true)
        case .notDetermined:
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { newStatus in
                handler(newStatus == .authorized || newStatus == .limited)
            }
        case .denied, .restricted:
            handler(false)
        @unknown default:
            handler(false)
        }
    }

    private static func finish(
        _ success: Bool,
        _ error: Error?,
        _ completion: @escaping (Result<Void, Error>) -> Void
    ) {
        if success {
            completion(.success(()))
        } else {
            completion(.failure(error ?? MediaLibraryError.unknown))
        }
    }
}
