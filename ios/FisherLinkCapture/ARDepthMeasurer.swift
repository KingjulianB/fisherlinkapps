import ARKit
import SwiftUI
import Combine
import simd

/// Cœur de la mesure de longueur réelle sans objet de référence :
/// convertit deux points tapés à l'écran (ex: museau et queue du poisson)
/// en une distance 3D réelle, en combinant la profondeur LiDAR au point
/// tapé et les paramètres intrinsèques de la caméra (trigonométrie).
///
/// Principe (voir planning/discrepancies.md § Weight Estimation Method
/// dans le dépôt ha-addon-peche pour le contexte produit) :
///   1. Pour chaque point 2D tapé, lire la profondeur `d` (mètres) au
///      pixel correspondant dans la carte de profondeur ARKit.
///   2. "Déprojeter" ce point 2D + profondeur en un point 3D dans
///      l'espace caméra, via les intrinsèques (fx, fy, cx, cy) :
///        X = (u - cx) * d / fx ; Y = (v - cy) * d / fy ; Z = d
///   3. La distance euclidienne entre les deux points 3D obtenus est la
///      longueur réelle, quelle que soit l'orientation du poisson par
///      rapport à la caméra — pas besoin qu'il soit parallèle au capteur.
final class ARDepthMeasurer: NSObject, ObservableObject, ARSessionDelegate {
    @Published private(set) var isDepthAvailable = false
    @Published private(set) var latestFrame: ARFrame?

    static func deviceSupportsDepth() -> Bool {
        ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth)
    }

    func makeSession() -> ARSession {
        let session = ARSession()
        session.delegate = self
        let config = ARWorldTrackingConfiguration()
        if ARDepthMeasurer.deviceSupportsDepth() {
            config.frameSemantics.insert(.sceneDepth)
        }
        session.run(config)
        return session
    }

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        latestFrame = frame
        isDepthAvailable = frame.sceneDepth != nil
    }

    enum MeasureError: LocalizedError {
        case noDepthData
        case pointOutsideDepthMap
        case invalidDepth

        var errorDescription: String? {
            switch self {
            case .noDepthData: return "Pas de données de profondeur (appareil sans LiDAR, ou capteur pas encore prêt)."
            case .pointOutsideDepthMap: return "Point hors du champ de la caméra."
            case .invalidDepth: return "Profondeur invalide à ce point (trop proche/loin, ou surface réfléchissante)."
            }
        }
    }

    /// - Parameters:
    ///   - pointA, pointB: points tapés, en coordonnées de la VUE SwiftUI (points, pas pixels)
    ///   - viewSize: taille de la vue caméra affichée à l'écran
    ///   - orientation: orientation actuelle de l'interface
    /// - Returns: distance réelle en centimètres
    func measureDistanceCm(
        from pointA: CGPoint,
        to pointB: CGPoint,
        viewSize: CGSize,
        orientation: UIInterfaceOrientation
    ) throws -> Double {
        guard let frame = latestFrame, frame.sceneDepth != nil else {
            throw MeasureError.noDepthData
        }
        let p1 = try unproject(point: pointA, viewSize: viewSize, frame: frame, orientation: orientation)
        let p2 = try unproject(point: pointB, viewSize: viewSize, frame: frame, orientation: orientation)
        let d = simd_distance(p1, p2) // mètres
        return Double(d) * 100.0
    }

    private func unproject(
        point: CGPoint,
        viewSize: CGSize,
        frame: ARFrame,
        orientation: UIInterfaceOrientation
    ) throws -> SIMD3<Float> {
        guard let depthData = frame.sceneDepth else { throw MeasureError.noDepthData }

        // 1. Point de vue -> point normalisé dans l'image caméra (gère le
        //    recadrage/aspect-fill entre la résolution caméra et la vue écran).
        let viewNormalized = CGPoint(x: point.x / viewSize.width, y: point.y / viewSize.height)
        let displayTransform = frame.displayTransform(for: orientation, viewportSize: viewSize)
        let imageNormalized = viewNormalized.applying(displayTransform.inverted())
        guard (0...1).contains(imageNormalized.x), (0...1).contains(imageNormalized.y) else {
            throw MeasureError.pointOutsideDepthMap
        }

        // 2. Point normalisé -> pixel dans la carte de profondeur (résolution
        //    différente de l'image couleur, mais mêmes coordonnées normalisées).
        let depthMap = depthData.depthMap
        CVPixelBufferLockBaseAddress(depthMap, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(depthMap, .readOnly) }

        let depthWidth = CVPixelBufferGetWidth(depthMap)
        let depthHeight = CVPixelBufferGetHeight(depthMap)
        let dx = min(max(Int(imageNormalized.x * CGFloat(depthWidth)), 0), depthWidth - 1)
        let dy = min(max(Int(imageNormalized.y * CGFloat(depthHeight)), 0), depthHeight - 1)

        guard let base = CVPixelBufferGetBaseAddress(depthMap) else { throw MeasureError.invalidDepth }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(depthMap)
        let rowPtr = base.advanced(by: dy * bytesPerRow)
        let depthValue = rowPtr.assumingMemoryBound(to: Float32.self)[dx]
        guard depthValue.isFinite, depthValue > 0 else { throw MeasureError.invalidDepth }

        // 3. Point normalisé -> pixel dans l'image COULEUR (résolution des
        //    intrinsèques caméra), puis déprojection 2D+profondeur -> 3D.
        let imageResolution = frame.camera.imageResolution
        let u = Float(imageNormalized.x * imageResolution.width)
        let v = Float(imageNormalized.y * imageResolution.height)
        let k = frame.camera.intrinsics // column-major 3x3 : [fx 0 0; 0 fy 0; cx cy 1]
        let fx = k.columns.0.x, fy = k.columns.1.y
        let cx = k.columns.2.x, cy = k.columns.2.y

        let x = (u - cx) * depthValue / fx
        let y = (v - cy) * depthValue / fy
        return SIMD3<Float>(x, y, depthValue)
    }
}
