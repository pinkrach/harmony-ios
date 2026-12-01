import Foundation
import Network
import Observation
import Supabase

/// The connection to your Supabase project, read from Secrets.plist.
/// When the file is missing or blank, `client` is nil and the app runs on sample data instead.
enum SupabaseBackend {
    static let client: SupabaseClient? = {
        guard let file = Bundle.main.url(forResource: "Secrets", withExtension: "plist"),
              let values = NSDictionary(contentsOf: file) as? [String: Any],
              let urlString = (values["SupabaseURL"] as? String)?.trimmingCharacters(in: .whitespaces), !urlString.isEmpty,
              let url = URL(string: urlString),
              let key = (values["SupabasePublishableKey"] as? String)?.trimmingCharacters(in: .whitespaces), !key.isEmpty
        else { return nil }
        return SupabaseClient(supabaseURL: url, supabaseKey: key)
    }()

    static var isConfigured: Bool { client != nil }

    /// Turns auth and database errors into sentences a roommate can act on.
    /// The database raises short codes (see supabase/migrations) that are matched here.
    static func message(for error: Error) -> String {
        if let auth = error as? AuthError {
            switch auth.errorCode {
            case .invalidCredentials: return "That email and password don’t match."
            case .userAlreadyExists: return "There’s already an account with that email. Try logging in."
            case .weakPassword: return "Pick a longer password (at least 6 characters)."
            case .emailNotConfirmed: return "Confirm your email first. Check your inbox for a link from Supabase."
            default: return auth.message
            }
        }
        if error is URLError {
            return "You’re offline. Check your connection and try again."
        }
        let text = (error as? PostgrestError)?.message ?? error.localizedDescription
        let known: [(String, String)] = [
            ("reservation_conflict", "Someone already has that room then. Pick another time."),
            ("household_full", "That household already has 6 roommates."),
            ("color_taken", "That color is taken. Pick another one."),
            ("no_such_household", "No household has that invite code. Check it and try again."),
            ("already_in_household", "You’re already in a household. Leave it first."),
            ("not_the_author", "Only the person who filed a complaint can withdraw it."),
            ("not_a_member", "You’re not in this household anymore."),
            ("row-level security", "You’re not allowed to change that."),
        ]
        return known.first { text.contains($0.0) }?.1 ?? text
    }
}

/// Watches the network so the app can say "You're offline" and pause editing (see ADR 0001).
@Observable
final class Connectivity {
    private(set) var isOnline = true
    @ObservationIgnored private let monitor = NWPathMonitor()

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in self?.isOnline = online }
        }
        monitor.start(queue: DispatchQueue(label: "harmony.connectivity"))
    }

    deinit { monitor.cancel() }
}

/// "2026-12-01" for Postgres `date` columns, in the phone's own time zone.
enum DayString {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func string(_ date: Date) -> String { formatter.string(from: date) }
    static func date(_ string: String) -> Date { formatter.date(from: string) ?? .now }
}
