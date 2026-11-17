import Foundation
import Observation

/// Who is signed in and which household they're in.
///
/// Front-end only for now: signing in accepts any email and password, and households are sample data.
/// Supabase Auth replaces the inside of these methods later; the screens won't need to change.
@Observable
final class AppSession {
    enum Stage {
        case splash
        case signedOut
        case choosingHousehold
        case inHousehold(HouseholdStore)
    }

    var stage: Stage = .splash
    var profile = SampleData.meProfile

    /// Lets SwiftUI animate between stages.
    var stageKey: Int {
        switch stage {
        case .splash: 0
        case .signedOut: 1
        case .choosingHousehold: 2
        case .inHousehold: 3
        }
    }

    private let defaults = UserDefaults.standard
    private enum Key {
        static let name = "harmony.profileName"
        static let inHousehold = "harmony.inSampleHousehold"
    }

    /// After the splash, go straight back to where the person left off.
    func finishSplash() {
        if let name = defaults.string(forKey: Key.name) {
            setName(name)
            stage = defaults.bool(forKey: Key.inHousehold) ? .inHousehold(sampleStore()) : .choosingHousehold
        } else {
            stage = .signedOut
        }
    }

    func signIn(email: String, name: String?) {
        let fallback = email.split(separator: "@").first.map { String($0).capitalized } ?? "You"
        let chosen = (name?.trimmingCharacters(in: .whitespaces)).flatMap { $0.isEmpty ? nil : $0 } ?? fallback
        setName(chosen)
        defaults.set(chosen, forKey: Key.name)
        stage = .choosingHousehold
    }

    /// Joining needs the sample household's invite code for now.
    func join(code: String) -> Bool {
        guard code.uppercased().replacingOccurrences(of: " ", with: "") == SampleData.inviteCode else { return false }
        defaults.set(true, forKey: Key.inHousehold)
        stage = .inHousehold(sampleStore())
        return true
    }

    func createHousehold(named name: String) {
        let fresh = SampleData.newHousehold(named: name, me: profile)
        stage = .inHousehold(HouseholdStore(snapshot: fresh.snapshot, meID: fresh.meID))
    }

    func leaveHousehold() {
        defaults.set(false, forKey: Key.inHousehold)
        stage = .choosingHousehold
    }

    func signOut() {
        defaults.removeObject(forKey: Key.name)
        defaults.removeObject(forKey: Key.inHousehold)
        profile = SampleData.meProfile
        stage = .signedOut
    }

    private func setName(_ name: String) {
        profile.name = name
        profile.initials = String(name.prefix(1)).uppercased()
    }

    private func sampleStore() -> HouseholdStore {
        let sample = SampleData.casaGirasol(me: profile)
        return HouseholdStore(snapshot: sample.snapshot, meID: sample.meID)
    }
}
