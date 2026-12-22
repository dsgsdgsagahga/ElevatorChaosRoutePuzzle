import XCTest
import WebKit
import Security
@testable import Elevator_Chaos

private final class StubProtocol: URLProtocol, @unchecked Sendable {
    static var reply: (URLRequest) throws -> (Int, String) = { _ in (500, "") }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        do {
            let (code, body) = try Self.reply(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() {}
}

final class StartupTests: XCTestCase {
    let parameters = EntryParameters(systemVersion: "18.6", language: "ru", deviceModel: "iphone14,6", country: "AE")

    func testSessionCookieRestoration() throws {
        let url = URL(string: "https://example.test")!
        let cookie = try XCTUnwrap(HTTPCookie.cookies(
            withResponseHeaderFields: ["Set-Cookie": "session=abc; Path=/; Secure; HttpOnly"],
            for: url).first)
        let restored = CookieSnapshot.decode(try CookieSnapshot.encode([cookie]))
        let value = try XCTUnwrap(restored.first)
        XCTAssertEqual(value.value, "abc")
        XCTAssertTrue(value.isSecure && value.isHTTPOnly && value.isSessionOnly)
        XCTAssertEqual(CookieSnapshot.missing(saved: restored, current: [cookie]).count, 0)
    }

    @MainActor func testNewWebKitSessionRestoresCookiesFromKeychain() async throws {
        let account = UUID().uuidString
        let vault = CookieVault(account: account)
        defer {
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: Bundle.main.bundleIdentifier! + ".contentCookies",
                kSecAttrAccount as String: account
            ]
            SecItemDelete(query as CFDictionary)
        }
        let cookie = try XCTUnwrap(HTTPCookie.cookies(
            withResponseHeaderFields: ["Set-Cookie": "session=abc; Path=/; Secure; HttpOnly"],
            for: URL(string: "https://example.test")!).first)
        // A cookie store relies on its parent WKWebsiteDataStore staying alive.
        let firstStore = WKWebsiteDataStore.nonPersistent()
        let secondStore = WKWebsiteDataStore.nonPersistent()
        defer { withExtendedLifetime((firstStore, secondStore)) {} }
        let first = PlatformCookieJar(store: firstStore.httpCookieStore)
        await first.setCookie(cookie)
        let initial = await first.allCookies()
        XCTAssertEqual(initial.first?.value, "abc")
        await CookieSession(jar: first, storage: vault).capture()
        let data = try XCTUnwrap(vault.read())
        XCTAssertEqual(CookieSnapshot.decode(data).first?.value, "abc")
        let second = PlatformCookieJar(store: secondStore.httpCookieStore)
        await CookieSession(jar: second, storage: vault).prepare()
        let restored = await second.allCookies()
        XCTAssertEqual(restored.first?.value, "abc")
    }

    @MainActor private func model(_ defaults: UserDefaults) -> StartupViewModel {
        let config = RequestPolicy.configuration()
        config.protocolClasses = [StubProtocol.self]
        return StartupViewModel(store: EntryStore(storage: defaults),
                                client: EntryClient(session: URLSession(configuration: config)), parameters: parameters)
    }

    @MainActor func testStartupAndRestoredAddress() async {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let progress = LocalStore(defaults: defaults)
        progress.write(ProgressData(best: [1: 1], sound: false))
        defaults.set(Data("corrupt".utf8), forKey: "savedEntry")
        let address = "https://example.test/a?x=1%2B2#fragment"
        StubProtocol.reply = { request in
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(request.timeoutInterval, 15)
            XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalAndRemoteCacheData)
            XCTAssertEqual(request.value(forHTTPHeaderField: "Cache-Control"), "no-cache, no-store, max-age=0")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Pragma"), "no-cache")
            let components = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!
            XCTAssertEqual(components.host, "gtappinfo.top")
            XCTAssertEqual(components.path, "/ios-vdm-35/server.php")
            let item = try XCTUnwrap(components.queryItems?.first)
            XCTAssertEqual(item.name, "token")
            XCTAssertEqual(Data(base64Encoded: item.value ?? ""), Data("p=Bs2675kDjkb5Ga&os=18.6&lng=ru&devicemodel=iphone14,6&country=AE".utf8))
            return (200, "key#" + address)
        }
        let first = model(defaults)
        await first.start()
        XCTAssertEqual(first.route, .content(URL(string: address)!))
        XCTAssertEqual(EntryStore(storage: defaults).load()?.token, "key")
        StubProtocol.reply = { _ in XCTFail("Unexpected repeat request"); return (500, "") }
        let next = model(defaults)
        XCTAssertEqual(next.route, .content(URL(string: address)!))
        await next.start()
        first.openGame()
        await first.start()
        XCTAssertEqual(first.route, .game)
        XCTAssertEqual(progress.read().best, [1: 1])
        XCTAssertFalse(progress.read().sound)
        XCTAssertEqual(EntryStore(storage: defaults).load()?.address, address)
    }

    @MainActor func testFallbacksAllowNextLaunchToRetry() async throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        for (code, body) in [(200, " #https://example.test"), (200, "key#http://example.test"),
                             (200, "key#https:///"), (200, ""), (200, "key#https://bad url"),
                             (503, "key#https://example.test"), (0, ""), (-1, "")] {
            StubProtocol.reply = { _ in
                if code == 0 { throw URLError(.timedOut) }
                if code == -1 { throw URLError(.notConnectedToInternet) }
                return (code, body)
            }
            let startup = model(defaults)
            await startup.start()
            XCTAssertEqual(startup.route, .game)
            XCTAssertNil(EntryStore(storage: defaults).load())
        }
        let store = EntryStore(storage: defaults)
        try store.save(SavedEntry(token: "key", address: "http://example.test"))
        StubProtocol.reply = { _ in (200, " new-key # https://example.test/new\n") }
        let retry = model(defaults)
        await retry.start()
        XCTAssertEqual(retry.route, .content(URL(string: "https://example.test/new")!))
        XCTAssertEqual(store.load()?.token, "new-key")
    }

    @MainActor func testNewGameKeepsItsProgressAcrossBrowserLaunches() async throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = LocalStore(defaults: defaults)
        let first = AppViewModel(store: store)
        let level = try XCTUnwrap(first.levels.first)
        first.setHaptics(false)
        first.setSound(false)
        let game = GameViewModel(level: level, app: first)
        game.toggle(0)
        StubProtocol.reply = { _ in (200, "key#https://example.test/") }
        let launch = model(defaults)
        XCTAssertEqual(launch.route, .loading)
        await launch.start()
        XCTAssertEqual(launch.route, .content(URL(string: "https://example.test/")!))
        let next = model(defaults)
        XCTAssertEqual(next.route, launch.route)
        next.openGame()
        let restored = AppViewModel(store: store)
        let resumed = GameViewModel(level: level, app: restored, resume: true)
        XCTAssertEqual(resumed.state.cabin, [0])
        XCTAssertEqual(resumed.history, game.history)
        XCTAssertEqual(restored.optimalTrips(for: level), 1)
        XCTAssertEqual(restored.stars(level: level, trips: 1), 3)
        XCTAssertFalse(restored.progress.haptics)
        XCTAssertFalse(restored.progress.sound)
    }
}
