import SwiftUI

private enum CaptureState {
    case aiming
    case firstPointSet(CGPoint)
    case measured(lengthCm: Double, pointA: CGPoint, pointB: CGPoint)
    case identifying
    case result(CaptureResult)
    case error(String)
}

/// Écran principal : vise le poisson, tape museau puis queue pour mesurer
/// la longueur réelle (via ARDepthMeasurer), puis identifie l'espèce et
/// calcule le poids en appelant le serveur Fisher Link existant.
struct CaptureView: View {
    @StateObject private var measurer = ARDepthMeasurer()
    @State private var state: CaptureState = .aiming

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ARViewContainer(measurer: measurer)
                    .ignoresSafeArea()
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .local)
                            .onEnded { value in handleTap(at: value.location, viewSize: geo.size) }
                    )

                pointMarkers

                VStack {
                    statusBanner
                    Spacer()
                    bottomBar
                }
                .padding()
            }
        }
        .onAppear {
            if !ARDepthMeasurer.deviceSupportsDepth() {
                state = .error("Cet appareil n'a pas de capteur LiDAR/profondeur — la mesure de longueur réelle nécessite un iPhone 12 Pro ou plus récent (modèle Pro).")
            }
        }
    }

    @ViewBuilder private var pointMarkers: some View {
        switch state {
        case .firstPointSet(let p):
            marker(at: p, label: "1")
        case .measured(_, let a, let b):
            marker(at: a, label: "1")
            marker(at: b, label: "2")
        default:
            EmptyView()
        }
    }

    private func marker(at point: CGPoint, label: String) -> some View {
        Text(label)
            .font(.caption.bold())
            .frame(width: 24, height: 24)
            .background(Circle().fill(Color.yellow))
            .position(point)
    }

    @ViewBuilder private var statusBanner: some View {
        switch state {
        case .aiming:
            banner("Tapez sur le museau du poisson (point 1)")
        case .firstPointSet:
            banner("Tapez maintenant sur la queue (point 2)")
        case .measured(let cm, _, _):
            banner(String(format: "Longueur mesurée : %.1f cm", cm))
        case .identifying:
            banner("Identification en cours…")
        case .result(let r):
            banner(String(format: "%@ — %.0f%% confiance — %.2f kg%@",
                           r.especeFr, Double(r.confiancePct), r.poidsKg,
                           r.poidsFiable ? "" : " (poids indicatif, coefficients non vérifiés)"))
        case .error(let message):
            banner(message, isError: true)
        }
    }

    private func banner(_ text: String, isError: Bool = false) -> some View {
        Text(text)
            .font(.subheadline)
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(.ultraThinMaterial)
            .foregroundStyle(isError ? Color.red : Color.primary)
            .cornerRadius(10)
    }

    @ViewBuilder private var bottomBar: some View {
        switch state {
        case .measured:
            Button("Identifier l'espèce et estimer le poids") {
                Task { await identify() }
            }
            .buttonStyle(.borderedProminent)
        case .result, .error:
            Button("Recommencer") { reset() }
                .buttonStyle(.bordered)
        default:
            Button("Recommencer") { reset() }
                .buttonStyle(.bordered)
                .opacity(0.6)
        }
    }

    private func handleTap(at point: CGPoint, viewSize: CGSize) {
        switch state {
        case .aiming:
            state = .firstPointSet(point)
        case .firstPointSet(let first):
            do {
                let cm = try measurer.measureDistanceCm(
                    from: first, to: point, viewSize: viewSize,
                    orientation: UIApplication.shared.connectedScenes
                        .compactMap { ($0 as? UIWindowScene)?.interfaceOrientation }
                        .first ?? .portrait
                )
                state = .measured(lengthCm: cm, pointA: first, pointB: point)
            } catch {
                state = .error(error.localizedDescription)
            }
        default:
            break // ignore les taps pendant l'identification / l'affichage du résultat
        }
    }

    private func identify() async {
        guard case .measured(let lengthCm, _, _) = state, let frame = measurer.latestFrame else { return }
        guard let photoDataURL = ARViewContainer.capturePhotoDataURL(from: frame) else {
            state = .error("Échec de la capture photo.")
            return
        }
        state = .identifying
        do {
            let identified = try await APIClient.shared.identifyPhoto(photoBase64: photoDataURL)
            let weight = try await APIClient.shared.estimateWeight(espece: identified.espece, longueurCm: lengthCm)
            state = .result(CaptureResult(
                especeFr: identified.especeFr,
                confiancePct: Int((identified.confiance * 100).rounded()),
                longueurCm: lengthCm,
                poidsKg: weight.poidsKg,
                poidsFiable: weight.fiable
            ))
        } catch {
            state = .error(error.localizedDescription)
        }
    }

    private func reset() {
        state = .aiming
    }
}
