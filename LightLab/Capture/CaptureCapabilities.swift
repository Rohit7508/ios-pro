import Foundation

/// Immutable snapshot of the active camera and outputs' actual capabilities.
struct CaptureCapabilities: Equatable {
    let photoCaptureAvailable: Bool
    let supportsHEIF: Bool
    let supportsProRAW: Bool
    let supportsProRes: Bool
    let maxPhotoDimensions: PhotoPixelDimensions?
    let photoCodec: PhotoCaptureCodec
    let videoCodec: VideoCaptureCodec
    let videoRecordingAvailable: Bool

    var summary: String {
        var parts: [String] = []

        if photoCaptureAvailable, let dimensions = maxPhotoDimensions {
            parts.append("Photo \(dimensions.width)×\(dimensions.height)")
        } else if !photoCaptureAvailable {
            parts.append("Photo unavailable")
        }

        if photoCaptureAvailable {
            switch photoCodec {
            case .appleProRAW:
                parts.append("Apple ProRAW")
            case .heif:
                parts.append("HEIF")
            case .jpeg:
                parts.append("JPEG")
            }
        }

        if videoRecordingAvailable {
            switch videoCodec {
            case .proRes:
                parts.append("ProRes video")
            case .hevc:
                parts.append("HEVC video")
            case .h264:
                parts.append("H.264 video")
            }
        } else {
            parts.append("Video unavailable")
        }

        return parts.isEmpty ? "Capture ready" : parts.joined(separator: " · ")
    }
}
