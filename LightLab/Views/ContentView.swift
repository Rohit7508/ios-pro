import SwiftUI
import UIKit

/// Presents the live camera preview, capture controls, permission controls, and setup errors.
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
                captureControls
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

    private var captureControls: some View {
        VStack {
            if let summary = camera.capabilities?.summary {
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.black.opacity(0.5), in: Capsule())
                    .padding(.top, 12)
            }

            Spacer()

            if let status = camera.statusMessage {
                Text(status)
                    .font(.footnote)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.black.opacity(0.5), in: Capsule())
                    .padding(.bottom, 12)
            }

            HStack(spacing: 48) {
                if camera.capabilities?.photoCaptureAvailable == true {
                    Button {
                        camera.capturePhoto()
                    } label: {
                        Image(systemName: "camera.aperture")
                            .font(.system(size: 42))
                    }
                    .accessibilityLabel("Capture photo")
                }

                if camera.capabilities?.videoRecordingAvailable == true {
                    Button {
                        camera.toggleRecording()
                    } label: {
                        Image(systemName: camera.isRecording ? "stop.circle.fill" : "record.circle")
                            .font(.system(size: 42))
                            .foregroundStyle(camera.isRecording ? .red : .white)
                    }
                    .accessibilityLabel(camera.isRecording ? "Stop recording" : "Start recording")
                }
            }
            .foregroundStyle(.white)
            .padding(.bottom, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
