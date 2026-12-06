import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    /// One Core per process: every scene shows the same notes.
    static let launch = AppLaunch(debugPort: 7331)

    func application(
        _ application: UIApplication,
        configurationForConnecting session: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.rootViewController = AppNavigationController(navigator: AppDelegate.launch.app.navigator)
        window.addGestureRecognizer(KeyboardDismissal.tapRecognizer())
        window.makeKeyAndVisible()
        self.window = window
    }
}

/// A tap outside a control ends editing anywhere in the window, so a shown keyboard always hides.
/// Scrolling screens hide it too, with `keyboardDismissMode`.
@MainActor
enum KeyboardDismissal {
    static func tapRecognizer() -> UITapGestureRecognizer {
        let recognizer = UITapGestureRecognizer(target: Target.shared, action: #selector(Target.tapped(_:)))
        recognizer.cancelsTouchesInView = false
        recognizer.delegate = Target.shared
        return recognizer
    }

    private final class Target: NSObject, UIGestureRecognizerDelegate {
        static let shared = Target()

        @objc func tapped(_ recognizer: UITapGestureRecognizer) {
            recognizer.view?.endEditing(true)
        }

        /// Taps on controls and text views keep the keyboard: a tap inside a field moves the cursor.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            !(touch.view is UIControl || touch.view is UITextView)
        }
    }
}
