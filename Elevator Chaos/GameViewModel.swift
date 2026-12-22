import SwiftUI
import Combine
import AudioToolbox
import UIKit

@MainActor
final class AppViewModel: ObservableObject {
    @Published private(set) var progress: ProgressData
    let store: LocalStore
    let levels = Level.campaign
    private var optimal: [Int: Int] = [:]
    init(store: LocalStore = LocalStore()) {
        self.store = store
        progress = store.read()
    }
    func optimalTrips(for level: Level) -> Int {
        if let result = optimal[level.id] { return result }
        let result = GameEngine.solution(from: level.initial, level: level)?.count ?? 0
        optimal[level.id] = result
        return result
    }
    func save(level: Level, state: GameState, history: [GameState]) {
        if state.complete {
            progress.best[level.id] = min(progress.best[level.id] ?? Int.max, state.trips)
            progress.session = nil
        } else {
            progress.session = SavedSession(levelID: level.id, state: state, history: history)
        }
        store.write(progress)
    }
    func setSound(_ value: Bool) { progress.sound = value; store.write(progress) }
    func setHaptics(_ value: Bool) { progress.haptics = value; store.write(progress) }
    func reset() { progress.best = [:]; progress.session = nil; progress.unlockedThrough = 1; store.write(progress) }
    func stars(level: Level, trips: Int) -> Int {
        let best = optimalTrips(for: level)
        return trips <= best ? 3 : trips == best + 1 ? 2 : 1
    }
    func feedback(success: Bool = true) {
        if progress.haptics { UINotificationFeedbackGenerator().notificationOccurred(success ? .success : .warning) }
        if progress.sound { AudioServicesPlaySystemSound(success ? 1104 : 1053) }
    }
}

@MainActor
final class GameViewModel: ObservableObject {
    @Published private(set) var level: Level
    let app: AppViewModel
    @Published private(set) var state: GameState
    @Published private(set) var history: [GameState]
    @Published var notice: String? {
        didSet { if let notice { UIAccessibility.post(notification: .announcement, argument: notice) } }
    }
    @Published var showingResult = false
    @Published private(set) var moving = false
    private var movement: Task<Void, Never>?

    init(level: Level, app: AppViewModel, resume: Bool = false) {
        self.level = level
        self.app = app
        if resume, let session = app.progress.session, session.levelID == level.id,
           session.state.locations.count == level.residents.count,
           (1...level.floors).contains(session.state.floor),
           session.state.locations.allSatisfy({ (-1...level.floors).contains($0) }),
           !session.state.complete {
            state = session.state
            history = session.history
        } else { state = level.initial; history = [] }
        persist()
    }
    var delivered: Int { state.locations.filter { $0 == 0 }.count }
    func toggle(_ index: Int) {
        guard !moving, !state.complete else { return }
        apply(GameEngine.toggle(state, index: index, level: level))
    }
    private func apply(_ result: Result<GameState, GameFailure>) {
        switch result {
        case .failure(let error): notice = error.message; app.feedback(success: false)
        case .success(let next): history.append(state); state = next; notice = nil; persist(); app.feedback()
        }
    }
    func travel(to floor: Int) {
        guard !moving, !state.complete else { return }
        switch GameEngine.move(state, to: floor, level: level) {
        case .failure(let error): notice = error.message; app.feedback(success: false)
        case .success(let next):
            history.append(state)
            moving = true
            notice = nil
            withAnimation(.easeInOut(duration: 0.45)) { state = next }
            persist()
            app.feedback()
            movement = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard !Task.isCancelled, let self else { return }
                self.moving = false
                self.showingResult = self.state.complete
            }
        }
    }
    func undo() {
        guard !moving, let previous = history.popLast() else { return }
        state = previous; notice = nil; showingResult = false; persist()
    }
    func restart() {
        guard !moving else { return }
        state = level.initial; history = []; notice = nil; showingResult = false; persist()
    }
    func advance() {
        guard !moving, state.complete, level.id < app.levels.count else { return }
        level = app.levels[level.id]
        state = level.initial
        history = []
        notice = nil
        showingResult = false
        persist()
    }
    func hint() {
        guard !moving, !state.complete else { return }
        guard let step = GameEngine.solution(from: state, level: level)?.first else {
            notice = "No route remains. Undo a move or restart the level."; return
        }
        let leave = state.cabin.filter { !step.passengers.contains($0) }.map { level.residents[$0].name }
        let enter = step.passengers.filter { !state.cabin.contains($0) }.map { level.residents[$0].name }
        var parts: [String] = []
        if !leave.isEmpty { parts.append("Let \(leave.joined(separator: " and ")) step out.") }
        if !enter.isEmpty { parts.append("Board \(enter.joined(separator: " and ")).") }
        parts.append("Go to floor \(step.destination).")
        notice = parts.joined(separator: " ")
    }
    private func persist() { app.save(level: level, state: state, history: history) }
}
