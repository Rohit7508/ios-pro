import XCTest
@testable import LightLab

/// Verifies codec and dimension selection without camera hardware.
final class MediaCapturePlannerTests: XCTestCase {
    func testPhotoCodecPrefersProRAWWhenRequestedAndSupported() {
        XCTAssertEqual(
            MediaCapturePlanner.photoCodec(proRAWRequested: true, proRAWSupported: true, heifSupported: true),
            .appleProRAW
        )
    }

    func testPhotoCodecFallsBackToHEIFWhenProRAWUnsupported() {
        XCTAssertEqual(
            MediaCapturePlanner.photoCodec(proRAWRequested: true, proRAWSupported: false, heifSupported: true),
            .heif
        )
    }

    func testPhotoCodecDoesNotUseProRAWUnlessRequested() {
        XCTAssertEqual(
            MediaCapturePlanner.photoCodec(proRAWRequested: false, proRAWSupported: true, heifSupported: true),
            .heif
        )
    }

    func testPhotoCodecUsesJPEGWhenHEIFUnavailable() {
        XCTAssertEqual(
            MediaCapturePlanner.photoCodec(proRAWRequested: false, proRAWSupported: false, heifSupported: false),
            .jpeg
        )
    }

    func testVideoCodecPrefersProResWhenRequestedAndAvailable() {
        XCTAssertEqual(
            MediaCapturePlanner.videoCodec(proResRequested: true, proResAvailable: true, hevcAvailable: true),
            .proRes
        )
    }

    func testVideoCodecFallsBackToHEVCWhenProResUnavailable() {
        XCTAssertEqual(
            MediaCapturePlanner.videoCodec(proResRequested: true, proResAvailable: false, hevcAvailable: true),
            .hevc
        )
    }

    func testVideoCodecDoesNotUseProResUnlessRequested() {
        XCTAssertEqual(
            MediaCapturePlanner.videoCodec(proResRequested: false, proResAvailable: true, hevcAvailable: true),
            .hevc
        )
    }

    func testVideoCodecUsesH264WhenNoAdvancedCodecs() {
        XCTAssertEqual(
            MediaCapturePlanner.videoCodec(proResRequested: true, proResAvailable: false, hevcAvailable: false),
            .h264
        )
    }

    func testHighestPhotoDimensionsSelectsLargestArea() {
        let dimensions = [
            PhotoPixelDimensions(width: 4032, height: 3024),
            PhotoPixelDimensions(width: 8064, height: 6048),
            PhotoPixelDimensions(width: 1920, height: 1080)
        ]
        XCTAssertEqual(
            MediaCapturePlanner.highestPhotoDimensions(from: dimensions),
            PhotoPixelDimensions(width: 8064, height: 6048)
        )
    }

    func testHighestPhotoDimensionsIgnoresZeroSized() {
        let dimensions = [
            PhotoPixelDimensions(width: 0, height: 0),
            PhotoPixelDimensions(width: 1280, height: 720)
        ]
        XCTAssertEqual(
            MediaCapturePlanner.highestPhotoDimensions(from: dimensions),
            PhotoPixelDimensions(width: 1280, height: 720)
        )
    }

    func testHighestPhotoDimensionsReturnsNilForEmpty() {
        XCTAssertNil(MediaCapturePlanner.highestPhotoDimensions(from: []))
    }
}
