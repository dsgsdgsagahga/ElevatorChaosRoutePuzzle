import Combine
import UIKit

struct EntryParameters: Equatable, Sendable {
    let systemVersion: String
    let language: String
    let deviceModel: String
    let country: String

    var payload: String {
        "p=DSfdsGDSGdSG&os=\(systemVersion)&lng=\(language)&devicemodel=\(deviceModel)&country=\(country)"
    }

    var encodedPayload: String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return Data(payload.utf8).base64EncodedString().addingPercentEncoding(withAllowedCharacters: allowed)!
    }

    static func primaryLanguage(from languages: [String]) -> String {
        guard let first = languages.first?.components(separatedBy: "-").first, !first.isEmpty else { return "en" }
        return first.lowercased()
    }
}

struct SavedEntry: Codable, Equatable, Sendable {
    let token: String
    let address: String

    var destination: URL? {
        guard !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              address.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              let destination = URL(string: address),
              destination.scheme?.lowercased() == "https",
              let host = destination.host, !host.isEmpty else { return nil }
        return destination
    }

    static func parse(_ data: Data) -> SavedEntry? {
        guard let text = String(data: data, encoding: .utf8), let separator = text.firstIndex(of: "#") else { return nil }
        let token = String(text[..<separator]).trimmingCharacters(in: .whitespacesAndNewlines)
        let address = String(text[text.index(after: separator)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        let entry = SavedEntry(token: token, address: address)
        return entry.destination == nil ? nil : entry
    }
}

enum StartupRoute: Equatable, Sendable {
    case loading
    case game
    case content(URL)
}

@MainActor
final class EntryStore {
    private let storage: UserDefaults
    private let key = "savedEntry"

    init(storage: UserDefaults = .standard) {
        self.storage = storage
    }

    func load() -> SavedEntry? {
        guard let data = storage.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(SavedEntry.self, from: data)
    }

    func save(_ entry: SavedEntry) throws {
        storage.set(try JSONEncoder().encode(entry), forKey: key)
    }
}

@MainActor
enum SystemParameters {
    static var current: EntryParameters {
        EntryParameters(
            systemVersion: UIDevice.current.systemVersion,
            language: EntryParameters.primaryLanguage(from: Locale.preferredLanguages),
            deviceModel: model,
            country: Locale.current.region?.identifier.uppercased() ?? ""
        )
    }

    private static var model: String {
        #if targetEnvironment(simulator)
        return "arm64"
        #else
        var information = utsname()
        uname(&information)
        let capacity = MemoryLayout.size(ofValue: information.machine)
        return withUnsafePointer(to: &information.machine) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: capacity) { String(cString: $0).lowercased() }
        }
        #endif
    }
}

@MainActor
final class StartupViewModel: ObservableObject {
    @Published private(set) var route: StartupRoute = .loading
    private let store: EntryStore
    private let client: any EntryFetching
    private let parameters: EntryParameters
    private var hasStarted = false

    init(store: EntryStore, client: any EntryFetching, parameters: EntryParameters) {
        self.store = store
        self.client = client
        self.parameters = parameters
        if let url = store.load()?.destination { route = .content(url) }
    }

    static func live() -> StartupViewModel {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-simulate-entry-timeout") {
            return StartupViewModel(store: EntryStore(storage: UserDefaults(suiteName: "entry-ui-test")!),
                                    client: TimedOutEntryClient(), parameters: SystemParameters.current)
        }
        #endif
        return StartupViewModel(store: EntryStore(), client: EntryClient(), parameters: SystemParameters.current)
    }

    func start() async {
        guard !hasStarted else { return }
        hasStarted = true
        guard route == .loading else { return }
        do {
            if let received = try await client.fetch(parameters), let url = received.destination {
                try store.save(received)
                route = .content(url)
            } else {
                route = .game
            }
        } catch {
            route = .game
        }
    }

    func openGame() { route = .game }
}

#if DEBUG
private struct TimedOutEntryClient: EntryFetching {
    func fetch(_ parameters: EntryParameters) async throws -> SavedEntry? { throw URLError(.timedOut) }
}
#endif
