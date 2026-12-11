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
}
