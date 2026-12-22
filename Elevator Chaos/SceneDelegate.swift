import UIKit
import SwiftUI
import Combine

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    let orientation = BrowserOrientation()

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        orientation.window = window
        window.rootViewController = UIHostingController(rootView: LaunchView().environmentObject(orientation))
        self.window = window
        window.makeKeyAndVisible()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        ContentSession.shared.saveForBackground()
    }
}

@MainActor
final class BrowserOrientation: ObservableObject {
    weak var window: UIWindow?
    private(set) var allowed: UIInterfaceOrientationMask = .portrait

    func setBrowserVisible(_ visible: Bool) {
        allowed = visible ? .allButUpsideDown : .portrait
        var current = window?.rootViewController
        while let controller = current {
            controller.setNeedsUpdateOfSupportedInterfaceOrientations()
            current = controller.presentedViewController
        }
        if !visible {
            window?.windowScene?.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
        }
    }
}
