import Foundation

struct SavedSession: Codable {
    let levelID: Int
    let state: GameState
    let history: [GameState]
}

struct ProgressData: Codable {
    var best: [Int: Int] = [:]
    var session: SavedSession?
    var sound = true
    var haptics = true
    var campaignRevision: Int? = 2
    var unlockedThrough: Int?
    var unlocked: Int { min(12, max(unlockedThrough ?? 1, (best.keys.max() ?? 0) + 1)) }
}

final class LocalStore {
    private let defaults: UserDefaults
    private let key = "elevator.progress.v1"
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }
    func read() -> ProgressData {
        guard let data = defaults.data(forKey: key), var progress = try? JSONDecoder().decode(ProgressData.self, from: data) else { return ProgressData() }
        if progress.campaignRevision != 2 {
            progress.unlockedThrough = progress.unlocked
            progress.best = progress.best.filter { $0.key < 7 }
            if let session = progress.session, session.levelID >= 7 { progress.session = nil }
            progress.campaignRevision = 2
            write(progress)
        }
        return progress
    }
    func write(_ progress: ProgressData) {
        if let data = try? JSONEncoder().encode(progress) { defaults.set(data, forKey: key) }
    }
}
