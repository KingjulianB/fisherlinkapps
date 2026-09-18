import Foundation

// Réponses de l'API du serveur Fisher Link existant (ha-addon-peche).
// Voir ha-addon/peche/server/index.js et fishid.js pour la source de vérité.

struct LoginResponse: Decodable {
    let token: String
    let username: String
    let email: String
    let role: String
}

struct IdentifyPhotoResponse: Decodable {
    let espece: String
    let especeFr: String
    let confiance: Double
    let poidsEstimeKg: Double?
}

struct EstimateWeightResponse: Decodable {
    let poidsKg: Double
    let methode: String
    let fiable: Bool
}

struct APIError: Decodable {
    let error: String
}

/// Résultat combiné affiché à l'écran après capture + mesure.
struct CaptureResult {
    let especeFr: String
    let confiancePct: Int
    let longueurCm: Double
    let poidsKg: Double
    let poidsFiable: Bool
}
