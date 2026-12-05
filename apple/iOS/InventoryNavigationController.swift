import InventoryCore
import UIKit

/// Shows the screen the Core has focused. The Core owns navigation: this controller pushes or pops the
/// detail screen when `navigator.detail` changes, and reports a user's Back gesture as `goBack`.
final class InventoryNavigationController: UINavigationController, UINavigationControllerDelegate {
    private let navigator: InventoryNavigator

    init(navigator: InventoryNavigator) {
        self.navigator = navigator
        super.init(rootViewController: InventoryListViewController(model: navigator.list))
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
        let model = navigator.detail
        if let transitionCoordinator {
            // Finish the running push or pop first, then match the Core again.
            transitionCoordinator.animate(alongsideTransition: nil) { [weak self] _ in self?.setNeedsUpdateProperties() }
            return
        }
        let shown = viewControllers.lazy.compactMap { $0 as? InventoryDetailViewController }.first
        switch (model, shown) {
        case (let model?, nil):
            pushViewController(InventoryDetailViewController(model: model), animated: true)
        case (let model?, let shown?) where shown.model !== model:
            setViewControllers([viewControllers[0], InventoryDetailViewController(model: model)], animated: false)
        case (nil, _?):
            popToRootViewController(animated: true)
        default:
            break
        }
    }

    func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool) {
        // The user went back with the Back button or the edge swipe: the Core's open product is no
        // longer on the stack. A pop the Core asked for finds nothing to do here.
        guard let model = navigator.detail else { return }
        let isShown = viewControllers.contains { ($0 as? InventoryDetailViewController)?.model === model }
        if !isShown {
            navigator.send(action: .goBack)
        }
    }
}
