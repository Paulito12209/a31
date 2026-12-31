import AVFoundation
import SwiftUI
import UIKit

/// Kamera für den Schichtplan: ein Tipp auf den Auslöser, dann wird sofort gelesen, ohne „Foto benutzen“.
/// Zuschneiden und Geraderücken übernimmt danach `PlanReader`, deshalb braucht es die Dokumenten-Kamera von Apple nicht.
struct PlanCamera: View {
    /// `nil` heißt abgebrochen
    let done: (Data?) -> Void

    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    @State private var shutter = Shutter()
    @State private var taking = false
    @State private var allowed = AVCaptureDevice.authorizationStatus(for: .video) != .denied
    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if allowed {
                VStack(spacing: 0) {
                    Text("Ganzer Plan: Tage oben, Namen links")
                        .font(.app(15, .medium)).multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .padding(.horizontal, 64).padding(.top, 8)
                    Viewfinder(shutter: shutter) { data in
                        taking = false
                        done(data)
                    }
                    .aspectRatio(3 / 4, contentMode: .fit)
                    .clipped()
                    .opacity(taking ? 0.4 : 1)
                    .padding(.top, 8)
                    Spacer(minLength: 0)
                    release
                    Spacer(minLength: 0)
                }
            } else {
                denied
            }
        }
        .foregroundStyle(.white)
        .overlay(alignment: .topLeading) {
            Button { done(nil) } label: {
                Image(systemName: "xmark").font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44).background(.white.opacity(0.18), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(PressableCard())
            .accessibilityLabel("Abbrechen")
            .padding(.leading, 12).padding(.top, 8)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .task { allowed = await AVCaptureDevice.requestAccess(for: .video) }
    }

    private var release: some View {
        Button {
            guard !taking, shutter.fire() else { return }
            taking = true
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        } label: {
            Circle().fill(.white).padding(6)
                .overlay { Circle().strokeBorder(.white, lineWidth: 3) }
                .frame(width: 76, height: 76)
                .contentShape(Circle())
        }
        .buttonStyle(PressableCard())
        .disabled(taking)
        .accessibilityLabel("Plan fotografieren")
    }

    private var denied: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera").font(.system(size: 34, weight: .medium)).accessibilityHidden(true)
            Text("Kamera nicht erlaubt").font(.app(19, .bold))
            Text("A31 darf die Kamera nicht benutzen. Erlaube sie in den Einstellungen, um den Plan zu fotografieren.").font(.app(15)).opacity(0.8)
            Button("Einstellungen öffnen") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                .buttonStyle(PrimaryButton()).padding(.top, 8)
        }
        .multilineTextAlignment(.center)
        .padding(28)
    }
}

/// Verbindet den Auslöser mit der Kamera.
@MainActor
private final class Shutter {
    weak var camera: UIImagePickerController?

    func fire() -> Bool {
        guard let camera else { return false }
        camera.takePicture()
        return true
    }
}

/// Nur das Kamerabild. Die Knöpfe von iOS sind aus, weil sie nach jedem Foto noch eine Bestätigung verlangen.
private struct Viewfinder: UIViewControllerRepresentable {
    let shutter: Shutter
    let done: (Data?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(done) }

    func makeUIViewController(context: Context) -> UIViewController {
        guard PlanCamera.isAvailable else { return UIViewController() }
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.cameraCaptureMode = .photo
        c.showsCameraControls = false
        c.delegate = context.coordinator
        shutter.camera = c
        return c
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let done: (Data?) -> Void
        init(_ done: @escaping (Data?) -> Void) { self.done = done }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            done((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.95))
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { done(nil) }
    }
}
