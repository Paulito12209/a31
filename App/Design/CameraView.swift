import SwiftUI
import UIKit
import VisionKit

/// Kamera für ein Foto im Logbuch.
struct CameraView: UIViewControllerRepresentable {
    let done: (Data?) -> Void

    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeCoordinator() -> Coordinator { Coordinator(done) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.delegate = context.coordinator
        return c
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let done: (Data?) -> Void
        init(_ done: @escaping (Data?) -> Void) { self.done = done }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            done((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.95))
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { done(nil) }
    }
}

/// Dokumenten-Kamera: findet das Blatt von selbst, löst aus und zieht es gerade. Das hilft dem Lesen sehr.
struct DocumentCamera: UIViewControllerRepresentable {
    let done: ([Data]) -> Void

    static var isAvailable: Bool { VNDocumentCameraViewController.isSupported }

    func makeCoordinator() -> Coordinator { Coordinator(done) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let c = VNDocumentCameraViewController()
        c.delegate = context.coordinator
        return c
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let done: ([Data]) -> Void
        init(_ done: @escaping ([Data]) -> Void) { self.done = done }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            done((0..<min(scan.pageCount, 6)).compactMap { i in autoreleasepool { scan.imageOfPage(at: i).jpegData(compressionQuality: 0.95) } })
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { done([]) }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) { done([]) }
    }
}

/// Kamera für den Schichtplan: wenn möglich mit Blatt-Erkennung. Leer heißt abgebrochen.
struct PlanCamera: View {
    let done: ([Data]) -> Void

    static var isAvailable: Bool { DocumentCamera.isAvailable || CameraView.isAvailable }

    var body: some View {
        Group {
            if DocumentCamera.isAvailable {
                DocumentCamera(done: done)
            } else {
                CameraView { data in done(data.map { [$0] } ?? []) }
            }
        }
        .ignoresSafeArea()
    }
}
