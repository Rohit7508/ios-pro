import Foundation

/// Original-capture photo container choices selected from actual device support.
enum PhotoCaptureCodec: Equatable {
    case appleProRAW
    case heif
    case jpeg
}

/// Original-capture video codec choices selected from actual output support.
enum VideoCaptureCodec: Equatable {
    case proRes
    case hevc
    case h264
}

/// A photo resolution in pixels, comparable by total area.
struct PhotoPixelDimensions: Equatable {
    let width: Int
    let height: Int

    var pixelCount: Int { width * height }
}

/// Pure codec and dimensions selection that can be tested without camera hardware.
enum MediaCapturePlanner {
    static func photoCodec(
        proRAWRequested: Bool,
        proRAWSupported: Bool,
        heifSupported: Bool
    ) -> PhotoCaptureCodec {
        if proRAWRequested && proRAWSupported { return .appleProRAW }
        if heifSupported { return .heif }
        return .jpeg
    }

    static func videoCodec(
        proResRequested: Bool,
        proResAvailable: Bool,
        hevcAvailable: Bool
    ) -> VideoCaptureCodec {
        if proResRequested && proResAvailable { return .proRes }
        if hevcAvailable { return .hevc }
        return .h264
    }

    static func highestPhotoDimensions(
        from dimensions: [PhotoPixelDimensions]
    ) -> PhotoPixelDimensions? {
        dimensions
            .filter { $0.width > 0 && $0.height > 0 }
            .max { $0.pixelCount < $1.pixelCount }
    }
}
