import AppCore
import AppKit

/// The main window: notes in the sidebar, the screen on top of the Core's stack in the content pane.
final class MainWindowController: NSWindowController, NSToolbarDelegate {
    init(navigator: AppNavigator) {
        let split = NSSplitViewController()
        let sidebar = NSSplitViewItem(sidebarWithViewController: NotesViewController(navigator: navigator))
        sidebar.minimumThickness = 240
        sidebar.maximumThickness = 380
        split.addSplitViewItem(sidebar)
        let content = NSSplitViewItem(viewController: ContentPaneViewController(navigator: navigator))
        content.minimumThickness = 360
        split.addSplitViewItem(content)

        let window = NSWindow(contentViewController: split)
        window.title = "Starter"
        window.styleMask.insert(.fullSizeContentView)
        window.setContentSize(NSSize(width: 820, height: 520))
        window.setFrameAutosaveName("Main")
        super.init(window: window)

        let toolbar = NSToolbar(identifier: "Main")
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
        [.toggleSidebar, .sidebarTrackingSeparator, .flexibleSpace]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }
}
