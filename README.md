# LightLab

LightLab is a small, standalone SwiftUI camera-preview app for learning and testing. It targets iOS 16 or newer and contains no Android/APKBridge integration, photo or video capture, microphone access, ProRes support, or flicker analysis.

## Open and run

1. On a Mac with Xcode 14 or newer, open `LightLab.xcodeproj`.
2. Select the **LightLab** scheme and an iOS 16+ simulator or a connected iPhone.
3. Build and run. On a physical device, accept the camera permission prompt to see the live rear-camera preview.
4. Run Product > Test (or press **Cmd+U**) in the shared **LightLab** scheme to execute the non-camera unit tests.

The project has no third-party dependencies. The camera permission prompt is declared by `NSCameraUsageDescription` in `LightLab/Info.plist`. If access is denied, the app explains why the preview is unavailable and provides a Settings shortcut.

## GitHub Actions build

The `.github/workflows/swift.yml` workflow builds the Xcode project for iOS devices without code signing, packages `LightLab-unsigned.ipa` with the required `Payload/LightLab.app` layout, and uploads it as the `LightLab-unsigned-ipa` workflow artifact. It runs XCTest on an available iPhone Simulator when the shared test scheme exists. Download the artifact and provide it to SideLoadly for signing and installation; the generated IPA is ignored by Git and is not committed.

## Project files

- `LightLab.xcodeproj/project.pbxproj` defines the app and XCTest targets with an iOS 16 deployment target.
- `LightLab/App/LightLabApp.swift` launches the SwiftUI app.
- `LightLab/Views/ContentView.swift` presents the permission/error state and preview, and stops capture when the app becomes inactive.
- `LightLab/Camera/CameraManager.swift` requests permission before creating the capture session, selects a format from the device's supported formats, and serializes session lifecycle work on a dedicated queue. Startup uses automatic exposure only.
- `LightLab/Camera/CameraExposureClamping.swift` validates ISO and shutter durations for future manual-exposure work; shutter duration is also limited by the active frame duration.
- `LightLab/Camera/CameraPreview.swift` embeds `AVCaptureVideoPreviewLayer` in SwiftUI.
- `LightLab/Camera/CameraPermissionState.swift` maps AVFoundation authorization statuses to user-facing states.
- `LightLab/Info.plist` declares the camera purpose string and app display name.
- `LightLabTests/CameraPermissionStateTests.swift` tests permission-state mapping plus ISO and shutter clamping without camera hardware.
- `.gitignore` excludes local Xcode and build output.

## Platform note

This project can be edited on Windows, but local iOS builds require macOS and Xcode. The GitHub Actions workflow runs the Xcode build and available XCTest suite on a macOS runner.
