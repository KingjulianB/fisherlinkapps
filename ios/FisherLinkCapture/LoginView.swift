import SwiftUI

/// Connexion au même compte que l'app web (même API /api/login).
struct LoginView: View {
    let onLoggedIn: () -> Void

    @State private var email = ""
    @State private var password = ""
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 16) {
            Text("Fisher Link — Capture")
                .font(.title2.bold())

            TextField("Email", text: $email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .autocapitalization(.none)
                .textFieldStyle(.roundedBorder)

            SecureField("Mot de passe", text: $password)
                .textFieldStyle(.roundedBorder)

            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red).font(.footnote)
            }

            Button {
                Task { await login() }
            } label: {
                if isLoading { ProgressView() } else { Text("Se connecter") }
            }
            .buttonStyle(.borderedProminent)
            .disabled(email.isEmpty || password.isEmpty || isLoading)
        }
        .padding(32)
    }

    private func login() async {
        isLoading = true
        errorMessage = nil
        do {
            try await APIClient.shared.login(email: email, password: password)
            onLoggedIn()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}
