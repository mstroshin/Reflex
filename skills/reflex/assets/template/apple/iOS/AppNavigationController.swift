import AppCore
import UIKit

/// Shows the Core's navigation stack. The Core owns navigation: this controller matches its view
/// controllers to `navigator.stack` whenever it changes, and reports the user's Back button or edge
/// swipe as `goBack`.
final class AppNavigationController: UINavigationController, UINavigationControllerDelegate {
    private let navigator: AppNavigator

    init(navigator: AppNavigator) {
        self.navigator = navigator
        super.init(rootViewController: NotesViewController(model: navigator.notes))
        delegate = self
        navigationBar.prefersLargeTitles = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// UIKit tracks the observable properties read here and calls this again when they change.
    override func updateProperties() {
        super.updateProperties()
        let stack = navigator.stack
        if let transitionCoordinator {
            // Finish the running push or pop first, then match the Core again.
            transitionCoordinator.animate(alongsideTransition: nil) { [weak self] _ in self?.setNeedsUpdateProperties() }
            return
        }
        let shown = Dictionary(viewControllers.compactMap { ($0 as? RouteViewController).map { ($0.routeID, $0 as UIViewController) } }) { first, _ in first }
        let wanted = [viewControllers[0]] + stack.map { route in shown[route.id] ?? Self.makeViewController(for: route) }
        if wanted != viewControllers {
            setViewControllers(wanted, animated: view.window != nil)
        }
    }

    /// The one place that maps a Core route to its screen. Add a case here for every new route.
    private static func makeViewController(for route: AppNavigator.Route) -> UIViewController {
        switch route {
        case .note(let model): NoteViewController(model: model)
        }
    }

    func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool) {
        // The user went back with the Back button or the edge swipe: the Core still has routes that are
        // no longer on screen. A pop the Core asked for finds nothing to do here.
        let shownRoutes = viewControllers.count - 1
        while navigator.stack.count > shownRoutes {
            navigator.send(action: .goBack)
        }
    }
}

/// A screen pushed for a Core route. `routeID` is the route's `id`, so the stack can keep it.
@MainActor
protocol RouteViewController: UIViewController {
    var routeID: ObjectIdentifier { get }
}
