import SwiftUI
import UIKit

/// Presents the live camera preview, explicit permission controls, and actionable setup errors.
struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var camera = CameraManager()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if camera.permissionState == .authorized,
               camera.errorMessage == nil,
               let session = camera.session {
                CameraPreview(session: session)
                    .ignoresSafeArea()
            } else {
                accessMessage
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if camera.permissionState == .authorized {
                Task { await camera.start() }
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active, camera.permissionState == .authorized {
                Task { await camera.start() }
            } else if phase != .active {
                camera.stop()
            }
        }
        .onDisappear {
            camera.stop()
        }
    }

    private var accessMessage: some View {
        VStack(spacing: 16) {
            Image(systemName: "camera.fill")
                .font(.system(size: 36))
                .accessibilityHidden(true)

            Text(camera.permissionState == .authorized ? "Camera unavailable" : "Camera access needed")
                .font(.title2.weight(.semibold))

            Text(camera.errorMessage ?? camera.permissionState.guidance)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            Button(camera.isStarting ? "Starting camera…" : "Start camera") {
                Task { await camera.start() }
            }
            .buttonStyle(.borderedProminent)
            .disabled(camera.isStarting)

            if camera.permissionState.canOpenSettings {
                Button("Open Settings") {
                    guard let settingsURL = URL(string: UIApplication.openSettingsURLString) else { return }
                    UIApplication.shared.open(settingsURL)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(32)
    }
}
