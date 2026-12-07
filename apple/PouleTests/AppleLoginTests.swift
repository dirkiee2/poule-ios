import Foundation
import Testing
@testable import Poule

@MainActor
struct AppleLoginTests {
    @Test func nonce() {
        let n = AppleLogin.nonce()
        #expect(n.count == 32)
        #expect(n.allSatisfy { AppleLogin.tekens.contains($0) })
        #expect(AppleLogin.nonce() != n)
        #expect(AppleLogin.nonce(lengte: 10).count == 10)
    }

    @Test func sha256() {
        #expect(AppleLogin.sha256("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }
}
