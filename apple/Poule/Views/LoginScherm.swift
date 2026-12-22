import SwiftUI
import AuthenticationServices

/// Inloggen, account maken of wachtwoord vergeten, zoals in de webapp (`vLogin`).
/// Inhoudslaag: de velden (standaard materiaal). Knoppen: glas, de hoofdactie gekleurd.
struct LoginScherm: View {
    @Environment(Sessie.self) private var sessie
    @Environment(\.colorScheme) private var schema

    enum Modus { case inloggen, aanmaken, herstel }

    @State private var modus: Modus = .inloggen
    @State private var email = ""
    @State private var wachtwoord = ""
    @FocusState private var veld: Veld?

    enum Veld { case email, wachtwoord }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    kop
                    if modus != .herstel {
                        appleKnop
                        googleKnop
                        scheiding
                    }
                    velden
                    berichten
                    hoofdknop
                    wisselLinks
                    proefDeel
                }
                .padding(24)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .pouleAchtergrond()
            .navigationTitle(titel)
            .navigationBarTitleDisplayMode(.inline)
        }
        .disabled(sessie.bezig)
    }

    private var titel: String {
        switch modus {
        case .inloggen: "Inloggen"
        case .aanmaken: "Account aanmaken"
        case .herstel: "Wachtwoord vergeten"
        }
    }

    private var kop: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [Color.poule, Color.poule.opacity(0.75)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: "soccerball")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 64, height: 64)
            .accessibilityHidden(true)
            Text("Tweede Divisie Poule")
                .font(.title.bold())
            Text("Voorspel met je vrienden de uitslagen van de Tweede Divisie. Heb je al een account voor de poule? Log dan daarmee in.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 20)
    }

    private var appleKnop: some View {
        SignInWithAppleButton(.signIn) { verzoek in
            verzoek.requestedScopes = [.fullName, .email]
        } onCompletion: { _ in }
        .signInWithAppleButtonStyle(schema == .dark ? .white : .black)
        .frame(height: 50)
        .frame(maxWidth: .infinity)
        .clipShape(.capsule)
        .allowsHitTesting(false)
        .overlay {
            Color.clear.contentShape(.capsule)
                .onTapGesture { Task { await sessie.inloggenMetApple() } }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Inloggen met Apple")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { Task { await sessie.inloggenMetApple() } }
        .accessibilityIdentifier("appleLogin")
    }

    private var googleKnop: some View {
        Button {
            Task { await sessie.inloggenMetGoogle() }
        } label: {
            Label("Inloggen met Google", systemImage: "g.circle.fill")
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity)
                .frame(minHeight: 34)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .tint(.primary)
        .controlSize(.large)
    }

    private var scheiding: some View {
        HStack(spacing: 12) {
            Rectangle().fill(.separator).frame(height: 1)
            Text("of met e-mail")
                .font(.caption)
                .foregroundStyle(.secondary)
            Rectangle().fill(.separator).frame(height: 1)
        }
    }

    private var velden: some View {
        VStack(spacing: 0) {
            TextField("E-mailadres", text: $email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($veld, equals: .email)
                .submitLabel(modus == .herstel ? .send : .next)
                .onSubmit { modus == .herstel ? verstuur() : (veld = .wachtwoord) }
                .padding()
            if modus != .herstel {
                Divider().padding(.leading)
                SecureField("Wachtwoord", text: $wachtwoord)
                    .textContentType(modus == .aanmaken ? .newPassword : .password)
                    .focused($veld, equals: .wachtwoord)
                    .submitLabel(.go)
                    .onSubmit(verstuur)
                    .padding()
            }
        }
        .kaartStijl(hoek: 16)
    }

    @ViewBuilder
    private var berichten: some View {
        if let fout = sessie.fout {
            Label(fout, systemImage: "exclamationmark.triangle.fill")
                .font(.callout)
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        if let melding = sessie.melding {
            Label(melding, systemImage: "envelope.badge")
                .font(.callout)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var hoofdknop: some View {
        Button(action: verstuur) {
            HStack(spacing: 8) {
                if sessie.bezig { ProgressView() }
                Text(knoptekst)
            }
            .font(.body.weight(.semibold))
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .disabled(email.isEmpty || (modus != .herstel && wachtwoord.isEmpty))
    }

    private var knoptekst: String {
        switch modus {
        case .inloggen: "Inloggen"
        case .aanmaken: "Account aanmaken"
        case .herstel: "Stuur herstelmail"
        }
    }

    @ViewBuilder
    private var wisselLinks: some View {
        VStack(spacing: 10) {
            switch modus {
            case .inloggen:
                Button("Nog geen account? Maak er een aan") { wissel(.aanmaken) }
                Button("Wachtwoord vergeten") { wissel(.herstel) }
            case .aanmaken, .herstel:
                Button("Terug naar inloggen") { wissel(.inloggen) }
            }
        }
        .buttonStyle(.borderless)
        .font(.callout.weight(.medium))
    }

    private var proefDeel: some View {
        VStack(spacing: 10) {
            Divider().padding(.vertical, 4)
            Button { sessie.startProef() } label: {
                Text("Probeer de app")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .accessibilityIdentifier("probeer")
            Text("Bekijk de app met voorbeeldgegevens, zonder account.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack(spacing: 16) {
                if let u = Instellingen.link(.privacy) { Link("Privacybeleid", destination: u) }
                if let u = Instellingen.link(.voorwaarden) { Link("Spelregels", destination: u) }
                if let u = Instellingen.link(.contact) { Link("Contact", destination: u) }
            }
            .font(.footnote)
        }
        .padding(.top, 8)
    }

    private func wissel(_ nieuw: Modus) {
        sessie.fout = nil
        sessie.melding = nil
        modus = nieuw
    }

    private func verstuur() {
        let adres = email.trimmingCharacters(in: .whitespaces)
        guard !adres.isEmpty else { return }
        veld = nil
        Task {
            switch modus {
            case .inloggen: await sessie.inloggen(email: adres, wachtwoord: wachtwoord)
            case .aanmaken: await sessie.accountMaken(email: adres, wachtwoord: wachtwoord)
            case .herstel: await sessie.herstelmail(email: adres)
            }
        }
    }
}
