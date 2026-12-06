import AppKit
import InventoryCore

/// The inventory window: products in the sidebar, the product the Core has opened in the content pane.
final class InventoryWindowController: NSWindowController, NSToolbarDelegate {
    private static let reload = NSToolbarItem.Identifier("reload")

    private let navigator: InventoryNavigator

    init(navigator: InventoryNavigator) {
        self.navigator = navigator
        let split = NSSplitViewController()
        let sidebar = NSSplitViewItem(sidebarWithViewController: ProductListViewController(navigator: navigator))
        sidebar.minimumThickness = 220
        sidebar.maximumThickness = 360
        split.addSplitViewItem(sidebar)
        let content = NSSplitViewItem(viewController: ProductPaneViewController(navigator: navigator))
        content.minimumThickness = 360
        split.addSplitViewItem(content)

        let window = NSWindow(contentViewController: split)
        window.title = "Inventory"
        window.styleMask.insert(.fullSizeContentView)
        window.setContentSize(NSSize(width: 820, height: 520))
        window.setFrameAutosaveName("Inventory")
        super.init(window: window)

        let toolbar = NSToolbar(identifier: "Inventory")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar
        window.toolbarStyle = .unified
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.toggleSidebar, .sidebarTrackingSeparator, .flexibleSpace, Self.reload]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard identifier == Self.reload else { return nil }
        let item = NSToolbarItem(itemIdentifier: identifier)
        item.label = "Reload"
        item.toolTip = "Reload inventory"
        item.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: "Reload inventory")
        item.target = self
        item.action = #selector(reloadInventory)
        return item
    }

    @objc private func reloadInventory() {
        navigator.list.send(action: .reload)
    }
}
