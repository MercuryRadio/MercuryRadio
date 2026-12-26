import SwiftUI

/// Inline account entry, replaced by the station list once connected.
struct AuthenticationView: View {
    @EnvironmentObject private var player: PlayerModel
    @EnvironmentObject private var panels: PandoraPanels
    @FocusState private var focusEmail: Bool
    private var canSignIn: Bool {
        !panels.loginEmail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !panels.loginPassword.isEmpty && !player.isLoggingIn
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                VStack(spacing: 6) {
                    MercuryMark().frame(width: 64, height: 64)
                        .accessibilityHidden(true)
                    Text("Mercury Radio")
                        .font(.system(size: 24, weight: .bold))
                    Text("Sign in to Pandora")
                        .font(.callout).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 8)
                Text("Email").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                TextField("Email", text: $panels.loginEmail).textContentType(.username).focused($focusEmail)
                    .disabled(player.isLoggingIn)
                Text("Password").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                SecureField("Password", text: $panels.loginPassword).textContentType(.password)
                    .disabled(player.isLoggingIn)
                Toggle("Remember login in Keychain", isOn: $panels.rememberLogin)
                    .font(.callout).disabled(player.isLoggingIn)
                if player.isLoggingIn { ProgressView("Connecting to Pandora…").controlSize(.small) }
                if let error = player.error {
                    Label(error, systemImage: "exclamationmark.circle").font(.callout).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    if player.isLoggingIn { Button("Cancel", action: player.cancelLogin) }
                    Spacer()
                    Button("Sign In", action: signIn).buttonStyle(.glassProminent).controlSize(.large)
                        .disabled(!canSignIn)
                }
            }.padding(.vertical, 8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .defaultScrollAnchor(.center, for: .alignment)
        .textFieldStyle(.roundedBorder)
        .onSubmit(signIn)
        .onAppear {
            // A queued appearance callback can arrive after sign-in has already
            // replaced this view. Do not reload credentials for an active session.
            guard !player.connected else { return }
            let attemptStartupLogin = !panels.didAttemptStartupLogin
            panels.didAttemptStartupLogin = true
            if !panels.loginDraftLoaded && panels.usesSavedCredentials {
                if let saved = PandoraCredentials.read() {
                    panels.loginEmail = saved.email; panels.loginPassword = saved.password; panels.rememberLogin = true
                    if attemptStartupLogin && player.autoplayLastStation {
                        panels.loginDraftLoaded = true
                        signIn()
                    }
                }
                panels.loginDraftLoaded = true
            }
            focusEmail = true
        }
        .onChange(of: player.loginFocusRequest) { focusEmail = true }
    }
    private func signIn() {
        guard canSignIn else { return }
        player.error = nil
        player.signIn(email: panels.loginEmail, password: panels.loginPassword, remember: panels.rememberLogin)
    }
}
