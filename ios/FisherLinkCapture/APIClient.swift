import Foundation

/// Client minimal pour le serveur Fisher Link existant (même API que
/// l'app web - voir ha-addon/peche/public/js/api.js pour l'équivalent JS).
final class APIClient {
    static let shared = APIClient()

    /// À adapter à votre déploiement (Cloudflare Tunnel, IP locale du HA, etc.)
    /// TODO: remplacez par l'URL réelle avant de builder, ou lisez-la d'un
    /// écran de configuration si vous préférez ne pas la coder en dur.
    var baseURL = URL(string: "https://peche.votredomaine.com")!

    private var token: String?

    private init() {}

    enum APIClientError: LocalizedError {
        case http(Int, String)
        case invalidResponse

        var errorDescription: String? {
            switch self {
            case .http(_, let message): return message
            case .invalidResponse: return "Réponse du serveur invalide."
            }
        }
    }

    private func request<T: Decodable>(
        _ method: String,
        _ path: String,
        body: [String: Any]? = nil
    ) async throws -> T {
        var req = URLRequest(url: baseURL.appendingPathComponent(path))
        req.httpMethod = method
        if let token {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else { throw APIClientError.invalidResponse }

        if !(200...299).contains(http.statusCode) {
            let message = (try? JSONDecoder().decode(APIError.self, from: data))?.error
                ?? "Erreur \(http.statusCode)"
            throw APIClientError.http(http.statusCode, message)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    func login(email: String, password: String) async throws {
        let r: LoginResponse = try await request("POST", "/api/login", body: ["email": email, "password": password])
        self.token = r.token
    }

    var isLoggedIn: Bool { token != nil }

    /// `photoBase64` : data URL complète (ex: "data:image/jpeg;base64,...."),
    /// même format que ce que l'app web envoie déjà.
    func identifyPhoto(photoBase64: String) async throws -> IdentifyPhotoResponse {
        try await request("POST", "/api/identify-photo", body: ["photo": photoBase64])
    }

    func estimateWeight(espece: String, longueurCm: Double) async throws -> EstimateWeightResponse {
        try await request("POST", "/api/estimate-weight", body: ["espece": espece, "longueur_cm": longueurCm])
    }
}
