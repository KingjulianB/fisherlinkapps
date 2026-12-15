import ARKit
import SwiftUI

/// Enrobe ARSCNView pour SwiftUI. Affiche juste le flux caméra AR - la
/// mesure elle-même est faite par ARDepthMeasurer à partir des ARFrame
/// que la session lui transmet (ARDepthMeasurer est le session delegate).
struct ARViewContainer: UIViewRepresentable {
    let measurer: ARDepthMeasurer

    func makeUIView(context: Context) -> ARSCNView {
        let view = ARSCNView()
        view.session = measurer.makeSession()
        view.automaticallyUpdatesLighting = true
        return view
    }

    func updateUIView(_ uiView: ARSCNView, context: Context) {}

    /// Capture l'image couleur courante de la session AR en JPEG (data URL
    /// base64, même format que ce que l'app web envoie déjà à `/api/identify-photo`).
    static func capturePhotoDataURL(from frame: ARFrame) -> String? {
        let ciImage = CIImage(cvPixelBuffer: frame.capturedImage)
        let context = CIContext()
        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else { return nil }
        let uiImage = UIImage(cgImage: cgImage, scale: 1.0, orientation: .right) // capturedImage est en paysage capteur
        guard let jpeg = uiImage.jpegData(compressionQuality: 0.7) else { return nil }
        return "data:image/jpeg;base64,\(jpeg.base64EncodedString())"
    }
}
