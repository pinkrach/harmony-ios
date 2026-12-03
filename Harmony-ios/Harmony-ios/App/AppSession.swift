import Foundation
import Observation
import Supabase

/// Who is signed in and which household they're in.
///
/// With Supabase set up (Secrets.plist filled in), accounts are real Supabase Auth accounts and households
/// live in the database. Without it, sign-in accepts anything and the household is sample data, so the app
/// still runs for anyone who clones the repo.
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
    /// True while talking to Supabase, so buttons can show a spinner.
    var isWorking = false

    /// Lets SwiftUI animate between stages.
    var stageKey: Int {
        switch stage {
        case .splash: 0
        case .signedOut: 1
        case .choosingHousehold: 2
        case .inHousehold: 3
        }
    }

    var usesSupabase: Bool { client != nil }

    @ObservationIgnored private let client = SupabaseBackend.client
    @ObservationIgnored private let connectivity = Connectivity()
    private let defaults = UserDefaults.standard
    private enum Key {
        static let name = "harmony.profileName"
        static let inHousehold = "harmony.inSampleHousehold"
    }

    /// Roommate colors, offered in this order. Joining takes the first one nobody in the house has.
    private let palette = ["3BB2FF", "FF8A80", "FFC83D", "FF8FC0", "8FD694", "B39DFF"]

    // MARK: Starting up

    /// After the splash, go straight back to where the person left off.
    func finishSplash() {
        guard let client else {
            if let name = defaults.string(forKey: Key.name) {
                setName(name)
                stage = defaults.bool(forKey: Key.inHousehold) ? .inHousehold(sampleStore()) : .choosingHousehold
            } else {
                stage = .signedOut
            }
            return
        }
        guard client.auth.currentSession != nil else {
            stage = .signedOut
            return
        }
        Task {
            do {
                try await loadProfile()
                try await openCurrentHousehold()
            } catch {
                // An expired session or a network problem: start again from sign-in.
                stage = .signedOut
            }
        }
    }

    // MARK: Accounts

    /// Signs up or logs in. Returns a message to show when it doesn't work.
    func signIn(email: String, password: String, name: String?, isNewAccount: Bool) async -> String? {
        let typedName = name?.trimmingCharacters(in: .whitespaces) ?? ""
        guard let client else {
            let fallback = email.split(separator: "@").first.map { String($0).capitalized } ?? "You"
            let chosen = typedName.isEmpty ? fallback : typedName
            setName(chosen)
            defaults.set(chosen, forKey: Key.name)
            stage = .choosingHousehold
            return nil
        }
        isWorking = true
        defer { isWorking = false }
        do {
            if isNewAccount {
                let response = try await client.auth.signUp(email: email, password: password, data: ["name": .string(typedName)])
                guard response.session != nil else {
                    return "Almost there! Check your email for a confirmation link, then log in."
                }
                try await client.rpc("ensure_profile", params: ["p_name": typedName]).execute()
                setName(typedName)
            } else {
                _ = try await client.auth.signIn(email: email, password: password)
                try await loadProfile()
            }
            try await openCurrentHousehold()
            return nil
        } catch {
            return SupabaseBackend.message(for: error)
        }
    }

    func signOut() {
        if let client {
            Task { try? await client.auth.signOut() }
        }
        defaults.removeObject(forKey: Key.name)
        defaults.removeObject(forKey: Key.inHousehold)
        profile = SampleData.meProfile
        stage = .signedOut
    }

    // MARK: Households

    /// Returns a message to show when the code doesn't work.
    func join(code: String) async -> String? {
        guard let client else {
            guard code.uppercased().replacingOccurrences(of: " ", with: "") == SampleData.inviteCode else {
                return "No household has that code. The sample one is \(SampleData.inviteCode)."
            }
            defaults.set(true, forKey: Key.inHousehold)
            stage = .inHousehold(sampleStore())
            return nil
        }
        isWorking = true
        defer { isWorking = false }
        // We can't see a household's colors before joining it, so try each color until one is free.
        for color in palette {
            do {
                let householdID: UUID = try await client
                    .rpc("join_household", params: ["p_code": code, "p_color": color])
                    .execute().value
                try await open(householdID: householdID)
                return nil
            } catch {
                let message = SupabaseBackend.message(for: error)
                if message.contains("color is taken") { continue }
                return message
            }
        }
        return "That household already has 6 roommates."
    }

    /// Returns a message to show when it doesn't work.
    func createHousehold(named name: String) async -> String? {
        guard let client else {
            let fresh = SampleData.newHousehold(named: name, me: profile)
            stage = .inHousehold(HouseholdStore(snapshot: fresh.snapshot, meID: fresh.meID))
            return nil
        }
        isWorking = true
        defer { isWorking = false }
        do {
            let householdID: UUID = try await client
                .rpc("create_household", params: ["p_name": name, "p_color": palette[0]])
                .execute().value
            try await open(householdID: householdID)
            return nil
        } catch {
            return SupabaseBackend.message(for: error)
        }
    }

    func leaveHousehold() {
        if let client, case .inHousehold(let store) = stage {
            let householdID = store.household.id
            Task {
                do {
                    try await client.rpc("leave_household", params: ["p_household": householdID]).execute()
                    stage = .choosingHousehold
                } catch {
                    store.lastError = SupabaseBackend.message(for: error)
                }
            }
            return
        }
        defaults.set(false, forKey: Key.inHousehold)
        stage = .choosingHousehold
    }

    // MARK: Profile

    /// Saves your name and notification settings. The household shows the new name right away.
    func saveProfile(_ updated: Profile) {
        guard case .inHousehold(let store) = stage else { return }
        let sent = store.send(.updateProfile(name: updated.name, notifyChores: updated.notifyChores,
                                             notifyCalendar: updated.notifyCalendar, notifyMoney: updated.notifyMoney))
        guard sent else { return }
        profile = updated
        profile.name = updated.name.trimmingCharacters(in: .whitespaces)
        profile.initials = String(profile.name.prefix(1)).uppercased()
        if client == nil { defaults.set(profile.name, forKey: Key.name) }
    }

    // MARK: Private

    private func setName(_ name: String) {
        profile.name = name.isEmpty ? "You" : name
        profile.initials = String(profile.name.prefix(1)).uppercased()
    }

    private func sampleStore() -> HouseholdStore {
        let sample = SampleData.casaGirasol(me: profile)
        return HouseholdStore(snapshot: sample.snapshot, meID: sample.meID)
    }

    private func loadProfile() async throws {
        guard let client else { return }
        let userID = try await client.auth.session.user.id
        let rows: [DB.Profile] = try await client.from("profiles")
            .select("name, initials, notify_chores, notify_calendar, notify_money")
            .eq("id", value: userID).execute().value
        if let row = rows.first {
            profile = Profile(id: userID, name: row.name, initials: row.initials,
                              notifyChores: row.notify_chores ?? true, notifyCalendar: row.notify_calendar ?? true,
                              notifyMoney: row.notify_money ?? true)
        } else {
            // Signed up before a profile was saved (for example, after confirming an email).
            let name = (client.auth.currentUser?.userMetadata["name"]?.stringValue) ?? ""
            try await client.rpc("ensure_profile", params: ["p_name": name.isEmpty ? "Roommate" : name]).execute()
            setName(name.isEmpty ? "Roommate" : name)
            profile = Profile(id: userID, name: profile.name, initials: profile.initials)
        }
    }

    /// Opens the household this person currently belongs to, or asks them to pick one.
    private func openCurrentHousehold() async throws {
        guard let client else { return }
        let userID = try await client.auth.session.user.id
        let rows: [DB.Membership] = try await client.from("roommates").select("id, household_id, left_at")
            .eq("profile_id", value: userID).execute().value
        if let current = rows.first(where: { $0.left_at == nil }) {
            try await open(householdID: current.household_id)
        } else {
            stage = .choosingHousehold
        }
    }

    private func open(householdID: UUID) async throws {
        guard let client else { return }
        let userID = try await client.auth.session.user.id
        let repository = SupabaseHouseholdRepository(client: client, householdID: householdID)
        let snapshot = try await repository.loadHousehold()
        guard let me = snapshot.roommates.first(where: { $0.profileID == userID && !$0.isFormer }) else {
            stage = .choosingHousehold
            return
        }
        stage = .inHousehold(HouseholdStore(snapshot: snapshot, meID: me.id, repository: repository, connectivity: connectivity))
    }
}
