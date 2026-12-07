import Foundation
import AuthenticationServices
import CryptoKit
import UIKit
@preconcurrency import FirebaseAuth

/// Wat Apple teruggeeft: het bewijs voor Firebase en de autorisatiecode (nodig om bij het verwijderen van
/// een account de koppeling met Apple in te trekken).
struct AppleAntwoord {
    let bewijs: AuthCredential
    let code: String?
}

/// Inloggen met Apple via `ASAuthorizationController`, met een nonce die Firebase controleert.
@MainActor
final class AppleLogin: NSObject {
    static let tekens = "0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._"

    /// Willekeurige tekst uit `tekens` (veilig toeval van het systeem, zonder scheve verdeling).
    static func nonce(lengte: Int = 32) -> String {
        let reeks = Array(tekens)
        var uit = ""
        while uit.count < lengte {
            var bytes = [UInt8](repeating: 0, count: 16)
            guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
                fatalError("Geen veilig toeval beschikbaar")
            }
            for b in bytes where uit.count < lengte && Int(b) < reeks.count * (256 / reeks.count) {
                uit.append(reeks[Int(b) % reeks.count])
            }
        }
        return uit
    }

    static func sha256(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private var vervolg: CheckedContinuation<AppleAntwoord, Error>?
    private var rauw = ""
    private var controller: ASAuthorizationController?

    /// Toont het Apple-scherm. Brak de gebruiker af: `CancellationError`.
    func vraag() async throws -> AppleAntwoord {
        rauw = Self.nonce()
        let verzoek = ASAuthorizationAppleIDProvider().createRequest()
        verzoek.requestedScopes = [.fullName, .email]
        verzoek.nonce = Self.sha256(rauw)
        let c = ASAuthorizationController(authorizationRequests: [verzoek])
        c.delegate = self
        c.presentationContextProvider = self
        controller = c
        return try await withCheckedThrowingContinuation { k in
            vervolg = k
            c.performRequests()
        }
    }

    private func klaar(_ uitkomst: Result<AppleAntwoord, Error>) {
        guard let k = vervolg else { return }   // maar één keer hervatten
        vervolg = nil
        controller = nil
        k.resume(with: uitkomst)
    }

    private func verwerk(_ autorisatie: ASAuthorization) {
        guard let kaart = autorisatie.credential as? ASAuthorizationAppleIDCredential,
              let data = kaart.identityToken, let token = String(data: data, encoding: .utf8) else {
            klaar(.failure(NSError(domain: "Poule", code: 3, userInfo: [NSLocalizedDescriptionKey: "Apple gaf geen inlogbewijs terug."])))
            return
        }
        let bewijs = OAuthProvider.appleCredential(withIDToken: token, rawNonce: rauw, fullName: kaart.fullName)
        let code = kaart.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
        klaar(.success(AppleAntwoord(bewijs: bewijs, code: code)))
    }

    private func mislukt(_ fout: Error) {
        if (fout as? ASAuthorizationError)?.code == .canceled { klaar(.failure(CancellationError())) } else { klaar(.failure(fout)) }
    }
}

extension AppleLogin: ASAuthorizationControllerDelegate {
    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        nonisolated(unsafe) let a = authorization
        Task { @MainActor in self.verwerk(a) }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        let e = error
        Task { @MainActor in self.mislukt(e) }
    }
}

extension AppleLogin: ASAuthorizationControllerPresentationContextProviding {
    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            let scene = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .first { $0.activationState == .foregroundActive } ?? UIApplication.shared.connectedScenes.first as? UIWindowScene
            return scene?.keyWindow ?? scene?.windows.first ?? ASPresentationAnchor()
        }
    }
}
