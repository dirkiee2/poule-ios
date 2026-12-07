import Foundation
import Testing
@testable import Poule

@MainActor
struct AccountTests {
    @Test func herinlogKeuze() {
        #expect(Sessie.herinlogSoort(["apple.com"]) == .apple)
        #expect(Sessie.herinlogSoort(["password", "google.com"]) == .google)
        #expect(Sessie.herinlogSoort(["password"]) == .wachtwoord)
        #expect(Sessie.herinlogSoort([]) == .geen)
    }
}
