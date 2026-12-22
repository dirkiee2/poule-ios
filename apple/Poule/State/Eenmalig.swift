import Foundation

/// Geeft het antwoord van een voortzetting hooguit één keer door. Nodig bij Firestore: zonder verbinding komt het
/// antwoord op een schrijfactie pas veel later (of nooit), dus na een paar seconden gaan we zelf verder.
final class Eenmalig<Waarde: Sendable, Fout: Error>: @unchecked Sendable {
    private let slot = NSLock()
    private var voortzetting: CheckedContinuation<Waarde, Fout>?

    init(_ c: CheckedContinuation<Waarde, Fout>) { voortzetting = c }

    func klaar(_ waarde: Waarde) { neem()?.resume(returning: waarde) }

    func mislukt(_ fout: Fout) { neem()?.resume(throwing: fout) }

    private func neem() -> CheckedContinuation<Waarde, Fout>? {
        slot.lock()
        defer { slot.unlock() }
        let c = voortzetting
        voortzetting = nil
        return c
    }
}
