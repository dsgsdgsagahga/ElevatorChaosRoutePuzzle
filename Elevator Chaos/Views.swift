import SwiftUI

enum Palette {
    static let ink = Color(red: 0.16, green: 0.19, blue: 0.32)
    static let paper = Color(red: 0.98, green: 0.96, blue: 0.90)
    static let coral = Color(red: 0.94, green: 0.35, blue: 0.30)
    static let blue = Color(red: 0.27, green: 0.40, blue: 0.83)
    static let yellow = Color(red: 1, green: 0.79, blue: 0.28)
}

private struct Page<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 22) { content }.padding(22).frame(maxWidth: 980) .frame(maxWidth: .infinity) }
            .background(Palette.paper.ignoresSafeArea())
            .foregroundStyle(Palette.ink)
    }
}

private struct ActionStyle: ButtonStyle {
    var color: Color = Palette.blue
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).frame(maxWidth: .infinity, minHeight: 32).padding(14)
            .foregroundStyle(.white).background(color, in: RoundedRectangle(cornerRadius: 20))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

private struct Card<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 24))
    }
}

private struct HouseArt: View {
    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(spacing: 8) {
                ForEach(0..<3) { row in
                    HStack(spacing: 10) {
                        ForEach(0..<3) { column in
                            RoundedRectangle(cornerRadius: 9).fill((row + column).isMultiple(of: 2) ? Palette.yellow : .white.opacity(0.85))
                                .overlay(Text(["🙂", "🐶", "👩🏽‍🚀"][(row + column) % 3]).font(.title2))
                        }
                    }
                }
            }.padding(16).background(Palette.coral, in: UnevenHouse())
            VStack(spacing: 8) {
                Image(systemName: "arrow.up.arrow.down").font(.title).foregroundStyle(Palette.blue)
                Text("2").font(.system(size: 44, weight: .black, design: .rounded))
                Text("SEATS").font(.caption.weight(.black))
            }.padding(18).background(Palette.yellow, in: RoundedRectangle(cornerRadius: 22))
        }.frame(height: 200).accessibilityHidden(true)
    }
}

private struct UnevenHouse: Shape {
    func path(in rect: CGRect) -> Path { Path(roundedRect: rect, cornerRadius: 24) }
}

struct LaunchView: View {
    @StateObject private var startup = StartupViewModel.live()

    var body: some View {
        Group {
            switch startup.route {
            case .loading:
                VStack(spacing: 20) {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 38, weight: .bold))
                        .foregroundStyle(Palette.blue)
                        .frame(width: 86, height: 96)
                        .background(Palette.yellow, in: RoundedRectangle(cornerRadius: 22))
                    Text("Elevator Chaos")
                        .font(.system(.largeTitle, design: .rounded, weight: .black))
                        .foregroundStyle(Palette.ink)
                    ProgressView().tint(Palette.blue)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.paper.ignoresSafeArea())
                .task { await startup.start() }
            case .content(let url):
                BrowserScreen(mode: .automatic(url), exit: startup.openGame)
            case .game:
                HomeView(app: AppViewModel())
            }
        }
        .preferredColorScheme(.light)
    }
}

struct HomeView: View {
    @StateObject var app: AppViewModel
    @State private var policyPresented = false

    var body: some View {
        NavigationStack {
            Page {
                HStack { Label("THE ODDEST ADDRESS", systemImage: "building.2.fill").font(.caption.weight(.black)); Spacer(); Text("№ 12").font(.headline) }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Elevator\nChaos").font(.system(size: 48, weight: .black, design: .rounded)).minimumScaleFactor(0.7)
                    Text("Small cabin. Big personalities.").font(.title3.weight(.medium))
                }
                HouseArt()
                if let saved = app.progress.session, let level = app.levels.first(where: { $0.id == saved.levelID }) {
                    NavigationLink { GameView(level: level, app: app, resume: true) } label: { Label("Continue · Level \(level.id)", systemImage: "play.fill") }.buttonStyle(ActionStyle(color: Palette.coral))
                } else {
                    NavigationLink { GameView(level: app.levels[app.progress.unlocked - 1], app: app) } label: { Label("Let's ride", systemImage: "play.fill") }.buttonStyle(ActionStyle(color: Palette.coral))
                }
                NavigationLink { LevelsView(app: app) } label: { Label("Choose a level", systemImage: "square.grid.2x2.fill") }.buttonStyle(ActionStyle())
                Card {
                    HStack { Text("Your neighborhood").font(.headline); Spacer(); Text("\(app.progress.best.count)/12").font(.headline).foregroundStyle(Palette.blue) }
                    ProgressView(value: Double(app.progress.best.count), total: 12).tint(Palette.coral)
                    Text("Every resident has a story. Every ride is a puzzle.").font(.subheadline)
                }
                HStack(alignment: .top, spacing: 10) {
                    destination("Residents", symbol: "person.2.fill") { ResidentsView() }
                    destination("How to Play", symbol: "questionmark.circle.fill") { GuideView() }
                    destination("Settings", symbol: "gearshape.fill") { SettingsView(app: app) }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button { policyPresented = true } label: {
                    Label("Privacy Policy", systemImage: "doc.text.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .contentShape(Rectangle())
                }
                .foregroundStyle(Palette.blue)
                .background(.white)
                .overlay(alignment: .top) { Divider() }
                .accessibilityIdentifier("privacyPolicy")
            }
            .toolbar(.hidden, for: .navigationBar)
        }.tint(Palette.blue).preferredColorScheme(.light)
        .fullScreenCover(isPresented: $policyPresented) {
            BrowserScreen(mode: .policy) { policyPresented = false }
        }
    }
    private func destination<Content: View>(_ title: String, symbol: String, @ViewBuilder content: () -> Content) -> some View {
        NavigationLink(destination: content()) {
            VStack(spacing: 10) { Image(systemName: symbol).font(.title2); Text(title).font(.caption.weight(.bold)).multilineTextAlignment(.center) }.frame(maxWidth: .infinity, minHeight: 78).padding(8).background(.white, in: RoundedRectangle(cornerRadius: 18))
        }
    }
}

struct LevelsView: View {
    @ObservedObject var app: AppViewModel
    var body: some View {
        Page {
            Text("One house. Twelve puzzles.").font(.largeTitle.weight(.black))
            ForEach(0..<3) { chapter in
                Text(app.levels[chapter * 4].chapter.uppercased()).font(.caption.weight(.black)).foregroundStyle(Palette.blue)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 145))], spacing: 14) {
                    ForEach(Array(app.levels[(chapter * 4)..<(chapter * 4 + 4)])) { level in
                        NavigationLink { GameView(level: level, app: app) } label: {
                            Card {
                                HStack { Text(String(format: "%02d", level.id)).font(.system(size: 32, weight: .black, design: .rounded)); Spacer(); Image(systemName: level.id <= app.progress.unlocked ? "arrow.up.right" : "lock.fill") }
                                Text(level.title).font(.headline)
                                Text(level.badge).font(.caption.weight(.semibold)).foregroundStyle(Palette.blue)
                                if let best = app.progress.best[level.id] {
                                    Stars(count: app.stars(level: level, trips: best))
                                    Text("Best: \(best) rides").font(.caption)
                                } else { Text(level.id <= app.progress.unlocked ? "Ready to ride" : "Finish the previous level").font(.caption) }
                            }.opacity(level.id <= app.progress.unlocked ? 1 : 0.5)
                        }.disabled(level.id > app.progress.unlocked)
                    }
                }
            }
        }.navigationTitle("Levels").navigationBarTitleDisplayMode(.inline)
    }
}

struct ResidentsView: View {
    private let residents = [
        ("🙂", "Leo", "Easygoing explorer", "Happy to share a ride."),
        ("🧑🏻‍🎨", "Milo", "Particular painter", "Cannot ride with Pip. Give them separate trips."),
        ("👩🏽‍🚀", "Nora", "Nervous astronaut", "Will pass floor 3, but cannot stop there while inside the cabin."),
        ("👩🏼‍✈️", "Ava", "Always in a hurry", "Must arrive home before any other resident. A shared final stop does not count."),
        ("🐶", "Pip", "Friendly neighbor", "Takes one seat, just like everyone else. Loves company, except Milo."),
        ("🧑🏾‍🍳", "Zoe", "Helpful chef", "No special restrictions. A flexible companion for tricky routes."),
        ("🧙🏽‍♂️", "Otto", "Quiet magician", "Needs a private ride. Nobody else can board while Otto is inside."),
        ("🧒🏻", "Finn", "New to the neighborhood", "Needs a companion whenever the lift moves. You can switch companions at a stop."),
        ("👩🏾‍🔧", "Bea", "House caretaker", "Must arrive last, after every other resident. A shared final arrival does not count.")
    ]
    var body: some View {
        Page {
            Text("Meet your passengers").font(.largeTitle.weight(.black))
            ForEach(residents.indices, id: \.self) { index in
                let resident = residents[index]
                Card {
                    HStack { Text(resident.0).font(.system(size: 48)).accessibilityHidden(true); VStack(alignment: .leading) { Text(resident.1).font(.title2.weight(.black)); Text(resident.2).font(.subheadline).foregroundStyle(Palette.blue) } }
                    Text(resident.3)
                }
            }
        }.navigationTitle("Residents").navigationBarTitleDisplayMode(.inline)
    }
}

struct GuideView: View {
    private let steps = [
        ("person.crop.circle.badge.plus", "1. Pick your passengers", "Tap a waiting resident on your current floor to board. Most cabins hold two; some hold three. Check the level briefing. Tap a rider to let them step out at the current floor."),
        ("arrow.up.arrow.down", "2. Choose a floor", "Tap another floor to travel. Residents exit automatically when they reach home. Every move counts as one ride, even with an empty cabin."),
        ("checkmark.shield.fill", "3. Respect the house rules", "Read each resident's rule before boarding. Invalid actions are blocked and do not count as rides."),
        ("star.fill", "4. Find a clever route", "Earn three stars for the shortest route, two for one extra ride, and one for any completed route."),
        ("lightbulb.fill", "5. Experiment freely", "Undo restores the previous action. Hint suggests the next step on a shortest route. If you get stuck, undo or restart."),
        ("wrench.and.screwdriver.fill", "6. Watch for special shifts", "Maintenance levels limit each ride to two floors, even with an empty cabin. Finn needs company, Otto rides alone, and Bea must arrive last. Read the briefing before planning your route.")
    ]
    var body: some View {
        Page {
            Text("You're the lift operator!").font(.largeTitle.weight(.black))
            HouseArt()
            ForEach(steps.indices, id: \.self) { index in
                Card { Label(steps[index].1, systemImage: steps[index].0).font(.headline).foregroundStyle(Palette.blue); Text(steps[index].2) }
            }
        }.navigationTitle("How to Play").navigationBarTitleDisplayMode(.inline)
    }
}

struct SettingsView: View {
    @ObservedObject var app: AppViewModel
    @State private var confirmingReset = false
    var body: some View {
        Page {
            Text("Make yourself at home").font(.largeTitle.weight(.black))
            Card {
                Toggle("Sound effects", isOn: Binding(get: { app.progress.sound }, set: app.setSound))
                Divider()
                Toggle("Haptic feedback", isOn: Binding(get: { app.progress.haptics }, set: app.setHaptics))
            }.tint(Palette.blue)
            Card { Label("Saved on this device", systemImage: "checkmark.circle.fill").font(.headline); Text("Your progress and current puzzle are saved automatically.") }
            Button("Reset all progress", role: .destructive) { confirmingReset = true }.buttonStyle(ActionStyle(color: Palette.coral))
            Text("Elevator Chaos · A little logic, a lot of character.").font(.footnote).foregroundStyle(.secondary)
        }.navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .alert("Reset your neighborhood?", isPresented: $confirmingReset) {
                Button("Cancel", role: .cancel) {}
                Button("Reset", role: .destructive) { app.reset() }
            } message: { Text("This clears completed levels, best results and your saved puzzle.") }
    }
}

struct Stars: View {
    let count: Int
    var body: some View {
        HStack(spacing: 5) { ForEach(0..<3) { index in Image(systemName: index < count ? "star.fill" : "star").foregroundStyle(Palette.yellow) } }.accessibilityElement(children: .ignore).accessibilityLabel("\(count) of 3 stars")
    }
}

struct GameView: View {
    @StateObject private var model: GameViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confirmingRestart = false
    @Namespace private var cabinAnimation
    init(level: Level, app: AppViewModel, resume: Bool = false) {
        _model = StateObject(wrappedValue: GameViewModel(level: level, app: app, resume: resume))
    }
    var body: some View {
        GeometryReader { geometry in
            Page {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) { Text(model.level.chapter.uppercased()).font(.caption.weight(.black)).foregroundStyle(Palette.blue); Text(model.level.title).font(.title.weight(.black)) }
                    Spacer()
                    VStack { Text("\(model.state.trips)").font(.system(size: 32, weight: .black, design: .rounded)); Text("RIDES").font(.caption.weight(.bold)) }.padding(12).background(Palette.yellow, in: RoundedRectangle(cornerRadius: 18)).accessibilityLabel("\(model.state.trips) rides")
                }
                HStack { Label("\(model.delivered)/\(model.level.residents.count) home", systemImage: "house.fill"); Spacer(); Text("Perfect route: \(model.app.optimalTrips(for: model.level))") }.font(.subheadline.weight(.semibold))
                Card {
                    Label(model.level.badge, systemImage: model.level.maxTravelDistance == nil ? "flag.fill" : "wrench.and.screwdriver.fill").font(.headline).foregroundStyle(Palette.blue)
                    Text(model.level.briefing).font(.subheadline)
                    if let distance = model.level.maxTravelDistance { Text("Maximum travel: \(distance) floors per ride").font(.caption.weight(.bold)) }
                }
                if geometry.size.width >= 650 {
                    HStack(alignment: .top, spacing: 20) { building.frame(maxWidth: .infinity); controls.frame(maxWidth: .infinity) }
                } else { building; controls }
            }
        }.navigationTitle("Level \(model.level.id)").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button { confirmingRestart = true } label: { Image(systemName: "arrow.counterclockwise") }.accessibilityLabel("Restart level").disabled(model.moving) } }
            .alert("Start this puzzle again?", isPresented: $confirmingRestart) { Button("Cancel", role: .cancel) {}; Button("Restart", role: .destructive) { model.restart() } } message: { Text("Your best result is kept.") }
            .sheet(isPresented: $model.showingResult) { result.interactiveDismissDisabled().presentationDetents([.large]) }
    }
    private var building: some View {
        VStack(spacing: 0) {
            HStack { Image(systemName: "building.2.fill"); Text("THE QUIRKY HOUSE").font(.caption.weight(.black)); Spacer(); Text(model.moving ? "On the move…" : "Floor \(model.state.floor)").font(.caption.weight(.bold)) }.padding(14).foregroundStyle(.white).background(Palette.blue)
            ForEach((1...model.level.floors).reversed(), id: \.self) { floor in
                HStack(spacing: 10) {
                    Button { model.travel(to: floor) } label: {
                        Text("\(floor)").font(.title2.weight(.black)).frame(width: 48, height: 48).foregroundStyle(model.state.floor == floor ? Palette.ink : .white).background(model.state.floor == floor ? Palette.yellow : Palette.blue, in: RoundedRectangle(cornerRadius: 14))
                    }.disabled(model.moving || model.state.complete || model.state.floor == floor).accessibilityLabel("Travel to floor \(floor)")
                    VStack(alignment: .leading, spacing: 5) {
                        Text(floor == 1 ? "Lobby" : "Floor \(floor)").font(.caption.weight(.bold))
                        HStack(spacing: 4) {
                            ForEach(model.level.residents.indices.filter { model.state.locations[$0] == floor }, id: \.self) { index in
                                Button { model.toggle(index) } label: { Text(model.level.residents[index].symbol).font(.title2).padding(4).background(.white, in: RoundedRectangle(cornerRadius: 10)) }
                                    .disabled(model.state.floor != floor || model.moving).accessibilityLabel("Board \(model.level.residents[index].name), home on floor \(model.level.residents[index].destination)")
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    if model.state.floor == floor {
                        VStack(spacing: 3) { Image(systemName: "door.sliding.left.hand.open").font(.title2); Text("LIFT").font(.system(size: 9, weight: .black)) }.frame(width: 52, height: 56).background(Palette.yellow, in: RoundedRectangle(cornerRadius: 12)).matchedGeometryEffect(id: "cabin", in: cabinAnimation).accessibilityHidden(true)
                    } else { RoundedRectangle(cornerRadius: 10).fill(Palette.ink.opacity(0.08)).frame(width: 52, height: 56).accessibilityHidden(true) }
                }.padding(10).frame(minHeight: 78).background(floor.isMultiple(of: 2) ? Color.white : Color.white.opacity(0.55))
                if floor != 1 { Divider() }
            }
        }.clipShape(RoundedRectangle(cornerRadius: 24)).overlay(RoundedRectangle(cornerRadius: 24).stroke(Palette.blue.opacity(0.2), lineWidth: 2)).animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: model.state.floor).transaction { if reduceMotion { $0.disablesAnimations = true } }
    }
    private var controls: some View {
        VStack(alignment: .leading, spacing: 16) {
            Card {
                HStack { Label("In the cabin", systemImage: "person.2.fill").font(.headline); Spacer(); Text("\(model.state.cabin.count)/\(model.level.capacity)").font(.headline).foregroundStyle(Palette.blue) }
                if model.state.cabin.isEmpty { Text("Tap a neighbor on this floor to board.").foregroundStyle(.secondary) }
                ForEach(model.state.cabin, id: \.self) { index in
                    let resident = model.level.residents[index]
                    Button { model.toggle(index) } label: {
                        HStack { Text(resident.symbol).font(.title); VStack(alignment: .leading) { Text(resident.name).font(.headline); Text("Home: floor \(resident.destination)").font(.caption) }; Spacer(); Image(systemName: "rectangle.portrait.and.arrow.right") }
                    }.disabled(model.moving).accessibilityLabel("Let \(resident.name) step out on floor \(model.state.floor)")
                }
            }
            if let notice = model.notice {
                Label(notice, systemImage: "info.circle.fill").font(.subheadline.weight(.semibold)).padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Palette.yellow.opacity(0.45), in: RoundedRectangle(cornerRadius: 18)).accessibilityAddTraits(.updatesFrequently)
            }
            HStack {
                Button { model.undo() } label: { Label("Undo", systemImage: "arrow.uturn.backward") }.buttonStyle(ActionStyle()).disabled(model.history.isEmpty || model.moving)
                Button { model.hint() } label: { Label("Hint", systemImage: "lightbulb.fill") }.buttonStyle(ActionStyle(color: Palette.coral)).disabled(model.moving || model.state.complete)
            }
            Card {
                Text("Passenger checklist").font(.headline)
                ForEach(model.level.residents.indices, id: \.self) { index in
                    let resident = model.level.residents[index]
                    HStack(alignment: .top, spacing: 10) {
                        Text(resident.symbol).font(.title2).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) { Text("\(resident.name) → \(resident.destination)").font(.headline); Text(resident.rule.title).font(.caption); Text(location(index)).font(.caption.weight(.semibold)).foregroundStyle(Palette.blue) }
                        Spacer()
                        if model.state.locations[index] == 0 { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel("Delivered") }
                    }
                }
            }
        }
    }
    private func location(_ index: Int) -> String {
        let position = model.state.locations[index]
        return position == 0 ? "Home safely" : position == -1 ? "In the cabin" : "Waiting on floor \(position)"
    }
    private var result: some View {
        Page {
            Spacer(minLength: 20)
            Text("🎉").font(.system(size: 76)).frame(maxWidth: .infinity).accessibilityHidden(true)
            Text(model.level.id == 12 ? "House hero!" : "Everyone's home!").font(.largeTitle.weight(.black)).frame(maxWidth: .infinity).multilineTextAlignment(.center)
            Stars(count: model.app.stars(level: model.level, trips: model.state.trips)).font(.largeTitle).frame(maxWidth: .infinity)
            Card { Text("\(model.state.trips) rides completed").font(.title2.weight(.bold)); Text("Shortest route: \(model.app.optimalTrips(for: model.level)) rides"); Text("\(model.level.residents.count) happy neighbors. Nicely done!") }
            if model.level.id < 12 {
                Button("Next level") { model.advance() }.buttonStyle(ActionStyle(color: Palette.coral))
            }
            Button("Try again") { model.restart() }.buttonStyle(ActionStyle())
            Button("Back to the house") { model.showingResult = false; dismiss() }.font(.headline).frame(maxWidth: .infinity, minHeight: 44)
        }
    }
}
