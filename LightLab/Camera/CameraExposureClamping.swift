import AVFoundation
import Foundation

/// Validates future manual-exposure inputs against the selected camera format's limits.
enum CameraExposureClamping {
    static func iso(_ requested: Float, minimum: Float, maximum: Float) -> Float? {
        guard requested.isFinite,
              minimum.isFinite,
              maximum.isFinite,
              minimum >= 0,
              maximum >= minimum else {
            return nil
        }
        return Swift.max(minimum, Swift.min(requested, maximum))
    }

    static func shutterDuration(
        _ requested: CMTime,
        minimum: CMTime,
        maximum: CMTime,
        activeVideoMinFrameDuration: CMTime
    ) -> CMTime? {
        guard isFiniteDuration(requested),
              isFiniteDuration(minimum),
              isFiniteDuration(maximum),
              isFiniteDuration(activeVideoMinFrameDuration),
              CMTimeCompare(minimum, .zero) >= 0,
              CMTimeCompare(maximum, minimum) >= 0,
              CMTimeCompare(activeVideoMinFrameDuration, .zero) > 0 else {
            return nil
        }

        let allowedMaximum = CMTimeCompare(maximum, activeVideoMinFrameDuration) <= 0
            ? maximum
            : activeVideoMinFrameDuration
        guard CMTimeCompare(allowedMaximum, minimum) >= 0 else { return nil }
        if CMTimeCompare(requested, minimum) < 0 { return minimum }
        if CMTimeCompare(requested, allowedMaximum) > 0 { return allowedMaximum }
        return requested
    }

    private static func isFiniteDuration(_ value: CMTime) -> Bool {
        value.isValid && CMTimeGetSeconds(value).isFinite
    }
}
