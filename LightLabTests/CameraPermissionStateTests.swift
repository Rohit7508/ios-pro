import AVFoundation
import XCTest
@testable import LightLab

/// Verifies authorization mapping and the guidance shown without needing camera hardware.
final class CameraPermissionStateTests: XCTestCase {
    func testAuthorizationStatusesMapToExpectedStates() {
        XCTAssertEqual(
            CameraPermissionState(authorizationStatus: .notDetermined),
            .notDetermined
        )
        XCTAssertEqual(
            CameraPermissionState(authorizationStatus: .authorized),
            .authorized
        )
        XCTAssertEqual(
            CameraPermissionState(authorizationStatus: .denied),
            .denied
        )
        XCTAssertEqual(
            CameraPermissionState(authorizationStatus: .restricted),
            .restricted
        )
    }

    func testDeniedStateProvidesSettingsGuidance() {
        let state = CameraPermissionState(authorizationStatus: .denied)

        XCTAssertTrue(state.canOpenSettings)
        XCTAssertTrue(state.guidance.contains("Settings"))
    }

    func testRestrictedStateDoesNotOfferSettingsShortcut() {
        let state = CameraPermissionState(authorizationStatus: .restricted)

        XCTAssertFalse(state.canOpenSettings)
        XCTAssertTrue(state.guidance.contains("restricted"))
    }

    func testISOIsClampedToActiveFormatRange() throws {
        XCTAssertEqual(
            try XCTUnwrap(CameraExposureClamping.iso(25, minimum: 50, maximum: 800)),
            50
        )
        XCTAssertEqual(
            try XCTUnwrap(CameraExposureClamping.iso(1200, minimum: 50, maximum: 800)),
            800
        )
        XCTAssertEqual(
            try XCTUnwrap(CameraExposureClamping.iso(200, minimum: 50, maximum: 800)),
            200
        )
    }

    func testISORejectsInvalidLimitsAndNonFiniteInput() {
        XCTAssertNil(CameraExposureClamping.iso(.nan, minimum: 50, maximum: 800))
        XCTAssertNil(CameraExposureClamping.iso(200, minimum: 800, maximum: 50))
    }

    func testShutterDurationHonorsFormatAndFrameDurationLimits() throws {
        let minimum = CMTime(value: 1, timescale: 1000)
        let formatMaximum = CMTime(value: 1, timescale: 2)
        let frameMaximum = CMTime(value: 1, timescale: 30)

        let belowMinimum = try XCTUnwrap(CameraExposureClamping.shutterDuration(
            CMTime(value: 1, timescale: 2000),
            minimum: minimum,
            maximum: formatMaximum,
            activeVideoMinFrameDuration: frameMaximum
        ))
        let aboveFrameMaximum = try XCTUnwrap(CameraExposureClamping.shutterDuration(
            CMTime(value: 1, timescale: 10),
            minimum: minimum,
            maximum: formatMaximum,
            activeVideoMinFrameDuration: frameMaximum
        ))
        let withinLimits = try XCTUnwrap(CameraExposureClamping.shutterDuration(
            CMTime(value: 1, timescale: 60),
            minimum: minimum,
            maximum: formatMaximum,
            activeVideoMinFrameDuration: frameMaximum
        ))

        XCTAssertEqual(CMTimeGetSeconds(belowMinimum), CMTimeGetSeconds(minimum), accuracy: 0.000001)
        XCTAssertEqual(CMTimeGetSeconds(aboveFrameMaximum), CMTimeGetSeconds(frameMaximum), accuracy: 0.000001)
        XCTAssertEqual(CMTimeGetSeconds(withinLimits), 1.0 / 60.0, accuracy: 0.000001)
    }

    func testShutterDurationHonorsFormatMaximumWhenTighterThanFrameLimit() throws {
        let formatMaximum = CMTime(value: 1, timescale: 120)
        let result = try XCTUnwrap(
            CameraExposureClamping.shutterDuration(
                CMTime(value: 1, timescale: 60),
                minimum: CMTime(value: 1, timescale: 1000),
                maximum: formatMaximum,
                activeVideoMinFrameDuration: CMTime(value: 1, timescale: 30)
            )
        )

        XCTAssertEqual(CMTimeGetSeconds(result), CMTimeGetSeconds(formatMaximum), accuracy: 0.000001)
    }

    func testShutterDurationRejectsImpossibleFrameLimit() {
        let result = CameraExposureClamping.shutterDuration(
            CMTime(value: 1, timescale: 30),
            minimum: CMTime(value: 1, timescale: 20),
            maximum: CMTime(value: 1, timescale: 10),
            activeVideoMinFrameDuration: CMTime(value: 1, timescale: 30)
        )

        XCTAssertNil(result)
    }
}
