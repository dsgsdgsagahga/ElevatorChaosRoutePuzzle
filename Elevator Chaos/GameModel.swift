import Foundation

enum ResidentRule: String, Codable, Hashable {
    case noDogs, avoidsThird, firstHome, dog, solo, needsCompany, lastHome, none

    var title: String {
        switch self {
        case .noDogs: return "No dogs in my cabin"
        case .avoidsThird: return "No stops on floor 3"
        case .firstHome: return "I must arrive first"
        case .solo: return "I ride alone"
        case .needsCompany: return "I need a travel companion"
        case .lastHome: return "I must arrive last"
        case .dog: return "A very good companion"
        case .none: return "Happy to share a ride"
        }
    }
}

struct Resident: Identifiable, Codable, Hashable {
    let id: Int
    let name: String
    let symbol: String
    let start: Int
    let destination: Int
    let rule: ResidentRule
}

struct Level: Identifiable, Hashable {
    let id: Int
    let title: String
    let floors: Int
    let residents: [Resident]
    var capacity: Int = 2
    var maxTravelDistance: Int? = nil
    var briefing: String = "Find the shortest route while respecting every resident's rule."
    var badge: String {
        if maxTravelDistance != nil { return "Short hops" }
        if capacity == 3 { return "Three seats" }
        if residents.contains(where: { $0.rule == .solo }) { return "Private ride" }
        if residents.contains(where: { $0.rule == .needsCompany }) { return "Buddy system" }
        if residents.contains(where: { $0.rule == .lastHome }) { return "Last arrival" }
        return id <= 3 ? "Route planning" : "House rules"
    }
    var chapter: String { id <= 4 ? "Meet the neighbors" : id <= 8 ? "House rules" : "Elevator expert" }
    var initial: GameState { GameState(floor: 1, locations: residents.map(\.start), trips: 0) }
}

struct GameState: Codable, Hashable {
    var floor: Int
    var locations: [Int]
    var trips: Int
    var complete: Bool { locations.allSatisfy { $0 == 0 } }
    var cabin: [Int] { locations.indices.filter { locations[$0] == -1 } }
}

struct RouteStep {
    let passengers: [Int]
    let destination: Int
}

struct GameEngine {
    static func cabinError(_ indices: [Int], level: Level) -> String? {
        if indices.count > level.capacity { return "The cabin has room for \(level.capacity) residents." }
        let rules = indices.map { level.residents[$0].rule }
        if rules.contains(.dog) && rules.contains(.noDogs) { return "Milo cannot share the cabin with a dog." }
        if indices.count > 1, let solo = indices.first(where: { level.residents[$0].rule == .solo }) {
            return "\(level.residents[solo].name) needs a private ride."
        }
        return nil
    }

    static func move(_ state: GameState, to floor: Int, level: Level) -> Result<GameState, GameFailure> {
        guard (1...level.floors).contains(floor), floor != state.floor else { return .failure(GameFailure(message: "Choose a different floor.")) }
        if let reason = cabinError(state.cabin, level: level) { return .failure(GameFailure(message: reason)) }
        if let distance = level.maxTravelDistance, abs(floor - state.floor) > distance {
            return .failure(GameFailure(message: "This lift can travel at most \(distance) floors per ride."))
        }
        if state.cabin.count == 1, let rider = state.cabin.first, level.residents[rider].rule == .needsCompany {
            return .failure(GameFailure(message: "\(level.residents[rider].name) needs someone else in the cabin before it moves."))
        }
        if floor == 3 && state.cabin.contains(where: { level.residents[$0].rule == .avoidsThird }) {
            return .failure(GameFailure(message: "Nora cannot stop on floor 3. Passing it is fine."))
        }
        let arrivals = state.cabin.filter { level.residents[$0].destination == floor }
        if let priority = level.residents.indices.first(where: { level.residents[$0].rule == .firstHome }), state.locations[priority] != 0, arrivals.contains(where: { $0 != priority }) {
            return .failure(GameFailure(message: "Ava must reach home before anyone else."))
        }
        if let last = arrivals.first(where: { level.residents[$0].rule == .lastHome }),
           state.locations.indices.contains(where: { $0 != last && state.locations[$0] != 0 }) {
            return .failure(GameFailure(message: "\(level.residents[last].name) must arrive after everyone else."))
        }
        var next = state
        next.floor = floor
        next.trips += 1
        for index in arrivals { next.locations[index] = 0 }
        return .success(next)
    }

    static func toggle(_ state: GameState, index: Int, level: Level) -> Result<GameState, GameFailure> {
        guard state.locations.indices.contains(index) else { return .failure(GameFailure(message: "Resident unavailable.")) }
        var next = state
        if state.locations[index] == -1 {
            next.locations[index] = state.floor
        } else if state.locations[index] == state.floor {
            if let reason = cabinError(state.cabin + [index], level: level) { return .failure(GameFailure(message: reason)) }
            next.locations[index] = -1
        } else { return .failure(GameFailure(message: "Meet this resident on their floor.")) }
        return .success(next)
    }

    static func solution(from initial: GameState, level: Level) -> [RouteStep]? {
        if initial.complete { return [] }
        struct Node { let state: GameState; let route: [RouteStep] }
        var queue = [Node(state: initial, route: [])]
        var visited: Set<String> = [key(initial)]
        var cursor = 0
        while cursor < queue.count {
            let node = queue[cursor]
            cursor += 1
            let available = node.state.locations.indices.filter { node.state.locations[$0] == -1 || node.state.locations[$0] == node.state.floor }
            var groups: [[Int]] = [[]]
            for index in available {
                let additions = groups.filter { $0.count < level.capacity }.map { $0 + [index] }
                groups.append(contentsOf: additions)
            }
            for group in groups where cabinError(group, level: level) == nil {
                var prepared = node.state
                for index in available { prepared.locations[index] = group.contains(index) ? -1 : node.state.floor }
                for floor in 1...level.floors where floor != prepared.floor {
                    guard case .success(let next) = move(prepared, to: floor, level: level) else { continue }
                    let route = node.route + [RouteStep(passengers: group, destination: floor)]
                    if next.complete { return route }
                    if visited.insert(key(next)).inserted { queue.append(Node(state: next, route: route)) }
                }
            }
        }
        return nil
    }

    private static func key(_ state: GameState) -> String { "\(state.floor):" + state.locations.map(String.init).joined(separator: ",") }
}

struct GameFailure: Error { let message: String }

extension Level {
    static let campaign: [Level] = {
        func resident(_ id: Int, _ start: Int, _ end: Int, _ rule: ResidentRule = .none) -> Resident {
            let names = ["Leo", "Milo", "Nora", "Ava", "Pip", "Zoe", "Otto", "Finn", "Bea"]
            let symbols = ["🙂", "🧑🏻‍🎨", "👩🏽‍🚀", "👩🏼‍✈️", "🐶", "🧑🏾‍🍳", "🧙🏽‍♂️", "🧒🏻", "👩🏾‍🔧"]
            return Resident(id: id, name: names[id], symbol: symbols[id], start: start, destination: end, rule: rule)
        }
        return [
            Level(id: 1, title: "Going up!", floors: 3, residents: [resident(0, 1, 3)]),
            Level(id: 2, title: "Room for two", floors: 4, residents: [resident(0, 1, 4), resident(5, 1, 4)]),
            Level(id: 3, title: "The scenic route", floors: 4, residents: [resident(0, 1, 4), resident(5, 2, 3)]),
            Level(id: 4, title: "Paws apart", floors: 4, residents: [resident(1, 1, 4, .noDogs), resident(4, 1, 3, .dog)]),
            Level(id: 5, title: "Skip that stop", floors: 5, residents: [resident(2, 1, 5, .avoidsThird), resident(0, 1, 3)]),
            Level(id: 6, title: "First things first", floors: 4, residents: [resident(3, 2, 4, .firstHome), resident(0, 1, 3), resident(5, 3, 1)]),
            Level(id: 7, title: "Do not disturb", floors: 5, residents: [resident(6, 1, 5, .solo), resident(0, 2, 4), resident(5, 5, 1)], briefing: "Otto wants the whole cabin to himself. Decide when a private trip fits your route."),
            Level(id: 8, title: "Never alone", floors: 5, residents: [resident(7, 1, 5, .needsCompany), resident(0, 1, 3), resident(5, 3, 4)], briefing: "Finn needs a companion on every ride. Arrange a handoff when Leo reaches home."),
            Level(id: 9, title: "A bigger cabin", floors: 5, residents: [resident(0, 1, 5), resident(5, 1, 4), resident(4, 1, 3, .dog), resident(1, 3, 5, .noDogs), resident(2, 2, 4, .avoidsThird)], capacity: 3, briefing: "Three seats open new shortcuts. Fill the cabin wisely, but keep Milo away from Pip and respect Nora's rule."),
            Level(id: 10, title: "Under maintenance", floors: 6, residents: [resident(0, 1, 6), resident(5, 2, 5), resident(6, 4, 1, .solo)], maxTravelDistance: 2, briefing: "The lift can move only two floors at a time. Plan useful stops on the way, and give Otto a private ride."),
            Level(id: 11, title: "Closing time", floors: 6, residents: [resident(8, 1, 6, .lastHome), resident(3, 3, 5, .firstHome), resident(0, 2, 4), resident(4, 5, 1, .dog)], briefing: "Ava goes home first. Bea checks the house and goes home last. Deliver the others between them."),
            Level(id: 12, title: "The grand handoff", floors: 6, residents: [resident(7, 1, 6, .needsCompany), resident(1, 2, 5, .noDogs), resident(4, 1, 4, .dog), resident(8, 3, 6, .lastHome), resident(5, 5, 1)], capacity: 3, maxTravelDistance: 2, briefing: "Three seats, short hops, a nervous passenger and one final arrival. Keep Finn company until he reaches home, before Bea.")
        ]
    }()
}
