import AVFoundation

/// Converts AVFoundation authorization into simple, displayable camera-access states.
enum CameraPermissionState: Equatable {
    case notDetermined
    case authorized
    case denied
    case restricted

    init(authorizationStatus: AVAuthorizationStatus) {
        switch authorizationStatus {
        case .authorized:
            self = .authorized
        case .denied:
            self = .denied
        case .restricted:
            self = .restricted
        case .notDetermined:
            self = .notDetermined
        @unknown default:
            self = .restricted
        }
    }

    var guidance: String {
        switch self {
        case .notDetermined:
            return "Allow camera access to see the live preview."
        case .authorized:
            return "Camera access is available."
        case .denied:
            return "Camera access is off. Allow it in Settings to use the preview."
        case .restricted:
            return "Camera access is restricted on this device."
        }
    }

    var canOpenSettings: Bool {
        self == .denied
    }
}
