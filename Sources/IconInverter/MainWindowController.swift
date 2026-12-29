import AppKit
import IconInverterCore
import UniformTypeIdentifiers

final class MainWindowController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate, NSToolbarDelegate,
    NSToolbarItemValidation, NSMenuItemValidation {
    private let library: Library
    private var selectedID: UUID?
    private var isReloading = false

    private let table = NSTableView()
    private let emptyLabel = NSTextField(wrappingLabelWithString: "Click Add App, or drag an app into the list, to give it a custom icon.")
    private let detail = NSStackView()
    private let nameLabel = NSTextField(labelWithString: "")
    private let pathLabel = NSTextField(labelWithString: "")
    private let statusLabel = NSTextField(labelWithString: "")
    private let currentView = NSImageView()
    private let customView = DropImageView(frame: .zero)
    private let fitCheckbox = NSButton(checkboxWithTitle: "Trim edges and add standard margins", target: nil, action: nil)
    private let roundCheckbox = NSButton(checkboxWithTitle: "Round the corners", target: nil, action: nil)
    private let applyButton = NSButton(title: "Apply Icon", target: nil, action: nil)
    private let restoreButton = NSButton(title: "Restore Original", target: nil, action: nil)
    private let removeButton = NSButton(title: "Remove from List", target: nil, action: nil)

    init(library: Library) {
        self.library = library
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 470),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        super.init(window: window)
        window.title = "IconInverter"
        window.contentViewController = makeSplitView()
        window.setContentSize(NSSize(width: 760, height: 470))
        window.contentMinSize = NSSize(width: 700, height: 430)
        let toolbar = NSToolbar(identifier: "main")
        toolbar.delegate = self
        toolbar.displayMode = .iconAndLabel
        window.toolbar = toolbar
        window.center()
        window.setFrameAutosaveName("main")
        selectedID = library.entries.first?.id
        reload()
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: Layout

    private func makeSplitView() -> NSSplitViewController {
        table.addTableColumn(NSTableColumn(identifier: .init("app")))
        table.headerView = nil
        table.rowHeight = 48
        table.style = .sourceList
        table.dataSource = self
        table.delegate = self
        table.registerForDraggedTypes([.fileURL])
        table.setDraggingSourceOperationMask([], forLocal: false)
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        let sidebarController = NSViewController()
        sidebarController.view = scroll
        let sidebar = NSSplitViewItem(sidebarWithViewController: sidebarController)
        sidebar.minimumThickness = 220
        sidebar.maximumThickness = 340
        sidebar.canCollapse = false

        let contentController = NSViewController()
        contentController.view = makeDetail()
        let split = NSSplitViewController()
        split.addSplitViewItem(sidebar)
        split.addSplitViewItem(NSSplitViewItem(viewController: contentController))
        return split
    }

    private func makeDetail() -> NSView {
        nameLabel.font = .systemFont(ofSize: 22, weight: .semibold)
        pathLabel.textColor = .secondaryLabelColor
        pathLabel.isSelectable = true
        for label in [nameLabel, pathLabel] {
            label.lineBreakMode = .byTruncatingMiddle
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        statusLabel.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .medium)

        currentView.imageScaling = .scaleProportionallyUpOrDown
        currentView.setAccessibilityLabel("Current icon")
        customView.setAccessibilityLabel("Custom icon. Drop an image here.")
        customView.onDrop = { [weak self] in self?.useImage($0) }
        for view in [currentView, customView] {
            view.widthAnchor.constraint(equalToConstant: 150).isActive = true
            view.heightAnchor.constraint(equalToConstant: 150).isActive = true
        }
        let choose = NSButton(title: "Choose Image…", target: self, action: #selector(chooseImage(_:)))
        func column(_ title: String, _ views: [NSView]) -> NSStackView {
            let label = NSTextField(labelWithString: title)
            label.textColor = .secondaryLabelColor
            let stack = NSStackView(views: [label] + views)
            stack.orientation = .vertical
            return stack
        }
        let icons = NSStackView(views: [column("Current icon", [currentView]), column("Custom icon (drop an image)", [customView, choose])])
        icons.alignment = .top
        icons.spacing = 36

        for (button, action) in [(fitCheckbox, #selector(optionsChanged(_:))), (roundCheckbox, #selector(optionsChanged(_:))),
                                 (applyButton, #selector(applySelected(_:))), (restoreButton, #selector(restoreSelected(_:))),
                                 (removeButton, #selector(removeSelected(_:)))] {
            button.target = self
            button.action = action
        }
        applyButton.keyEquivalent = "\r"
        let buttons = NSStackView(views: [applyButton, restoreButton, removeButton])

        detail.setViews([nameLabel, pathLabel, statusLabel, icons, fitCheckbox, roundCheckbox, buttons], in: .top)
        detail.orientation = .vertical
        detail.alignment = .leading
        detail.spacing = 8
        detail.setCustomSpacing(16, after: statusLabel)
        detail.setCustomSpacing(16, after: icons)
        detail.setCustomSpacing(16, after: roundCheckbox)
        emptyLabel.alignment = .center
        emptyLabel.textColor = .secondaryLabelColor

        let view = NSView()
        for sub in [detail, emptyLabel] {
            sub.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(sub)
        }
        NSLayoutConstraint.activate([
            detail.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            detail.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            detail.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            detail.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -16),
            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.widthAnchor.constraint(equalToConstant: 280),
        ])
        return view
    }

    // MARK: State

    func show(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "IconInverter"
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: "OK")
        let needsPermission = error.localizedDescription.contains("App Management")
        if needsPermission { alert.addButton(withTitle: "Open System Settings") }
        guard let window else { return }
        alert.beginSheetModal(for: window) { response in
            if response == .alertSecondButtonReturn,
               let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    /// Runs a change, reports any failure, and refreshes what's on screen.
    private func perform(_ work: () throws -> Void) {
        do { try work() } catch { show(error) }
        reload()
    }

    private func currentIcon(_ e: Entry) -> NSImage? { library.appURL(e).map { NSWorkspace.shared.icon(forFile: $0.path) } }

    func reload() {
        isReloading = true
        table.reloadData()
        if selectedID.flatMap(library.entry) == nil { selectedID = library.entries.first?.id }
        if let row = library.entries.firstIndex(where: { $0.id == selectedID }) {
            table.selectRowIndexes([row], byExtendingSelection: false)
        }
        isReloading = false
        showDetail()
        window?.toolbar?.validateVisibleItems()
    }

    private func showDetail() {
        let selected = selectedID.flatMap(library.entry)
        detail.isHidden = selected == nil
        emptyLabel.isHidden = selected != nil
        guard let e = selected else { return }
        let status = library.status(e)
        nameLabel.stringValue = e.name
        pathLabel.stringValue = library.appURL(e)?.path ?? e.path
        statusLabel.stringValue = status.text
        statusLabel.textColor = status.color
        currentView.image = currentIcon(e)
        customView.image = (try? library.render(e)).flatMap { $0 }.map { NSImage(cgImage: $0, size: NSSize(width: 512, height: 512)) }
        fitCheckbox.state = e.options.fitToIconGrid ? .on : .off
        roundCheckbox.state = e.options.roundCorners ? .on : .off
        applyButton.title = status == .reverted ? "Reapply Icon" : "Apply Icon"
        applyButton.isEnabled = e.imageFile != nil && status != .appMissing
        restoreButton.isEnabled = library.appURL(e).map { BundleIcon.fingerprint($0) != nil } ?? false
    }

    private var revertedIDs: [UUID] { library.entries.filter { library.status($0) == .reverted }.map(\.id) }

    // MARK: Actions

    @objc func refresh(_ sender: Any?) { reload() }

    @objc func addApp(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        guard let window else { return }
        panel.beginSheetModal(for: window) { [weak self] response in
            if response == .OK { self?.add(panel.urls) }
        }
    }

    private func add(_ apps: [URL]) {
        perform { for app in apps { selectedID = try library.add(app: app).id } }
    }

    @objc private func chooseImage(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .pdf]
        guard let window else { return }
        panel.beginSheetModal(for: window) { [weak self] response in
            if response == .OK, let url = panel.url { self?.useImage(url) }
        }
    }

    private func useImage(_ url: URL) {
        guard let id = selectedID else { return }
        perform { try library.setImage(url, for: id) }
    }

    @objc private func optionsChanged(_ sender: Any?) {
        guard let id = selectedID else { return }
        let options = IconOptions(fitToIconGrid: fitCheckbox.state == .on, roundCorners: roundCheckbox.state == .on)
        perform { try library.setOptions(options, for: id) }
    }

    @objc private func applySelected(_ sender: Any?) {
        guard let id = selectedID else { return }
        perform { try library.apply(id) }
    }

    @objc private func restoreSelected(_ sender: Any?) {
        guard let id = selectedID else { return }
        perform { try library.restoreOriginal(id) }
    }

    @objc private func removeSelected(_ sender: Any?) {
        guard let id = selectedID else { return }
        perform { try library.remove(id) }
    }

    @objc func reapplyReverted(_ sender: Any?) {
        // Carry on past a failure so one locked app doesn't hold up the rest.
        var failed: [String] = [], reason = ""
        for id in revertedIDs {
            do { try library.apply(id) } catch {
                failed.append(library.entry(id)?.name ?? "")
                reason = error.localizedDescription
            }
        }
        if !failed.isEmpty { show(IconError("Couldn't update \(failed.joined(separator: ", ")).\n\n\(reason)")) }
        reload()
    }

    // MARK: Table

    func numberOfRows(in tableView: NSTableView) -> Int { library.entries.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let e = library.entries[row], cell = AppCell()
        cell.show(name: e.name, image: currentIcon(e), status: library.status(e))
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !isReloading else { return }
        if library.entries.indices.contains(table.selectedRow) {
            selectedID = library.entries[table.selectedRow].id
            showDetail()
        } else {
            reload() // keep something selected
        }
    }

    private func droppedApps(_ info: NSDraggingInfo) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true, .urlReadingContentsConformToTypes: [UTType.applicationBundle.identifier],
        ]
        return info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
    }

    func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int,
                   proposedDropOperation op: NSTableView.DropOperation) -> NSDragOperation {
        guard !droppedApps(info).isEmpty else { return [] }
        tableView.setDropRow(-1, dropOperation: .on) // highlight the whole list
        return .copy
    }

    func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int,
                   dropOperation: NSTableView.DropOperation) -> Bool {
        add(droppedApps(info))
        return true
    }

    // MARK: Toolbar and menu

    private static let addItem = NSToolbarItem.Identifier("add"), reapplyItem = NSToolbarItem.Identifier("reapply")

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.sidebarTrackingSeparator, .flexibleSpace, Self.addItem, Self.reapplyItem]
    }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { toolbarDefaultItemIdentifiers(toolbar) }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        let item = NSToolbarItem(itemIdentifier: id)
        item.target = self
        switch id {
        case Self.addItem:
            item.label = "Add App"
            item.image = NSImage(systemSymbolName: "plus", accessibilityDescription: "Add App")
            item.action = #selector(addApp(_:))
        case Self.reapplyItem:
            item.label = "Reapply Reverted"
            item.toolTip = "Reapply the custom icon to every app that went back to its original"
            item.image = NSImage(systemSymbolName: "arrow.triangle.2.circlepath", accessibilityDescription: "Reapply Reverted")
            item.action = #selector(reapplyReverted(_:))
        default: return nil
        }
        return item
    }

    func validateToolbarItem(_ item: NSToolbarItem) -> Bool { item.itemIdentifier != Self.reapplyItem || !revertedIDs.isEmpty }
    func validateMenuItem(_ item: NSMenuItem) -> Bool { item.action != #selector(reapplyReverted(_:)) || !revertedIDs.isEmpty }
}
