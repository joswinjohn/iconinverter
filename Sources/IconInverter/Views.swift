import AppKit
import IconInverterCore

/// Accepts dropped files that match a filter.
final class DropImageView: NSImageView {
    var onDrop: ((URL) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        imageScaling = .scaleProportionallyUpOrDown
        registerForDraggedTypes([.fileURL])
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    private func file(_ info: NSDraggingInfo) -> URL? {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true, .urlReadingContentsConformToTypes: ["public.image", "com.adobe.pdf"],
        ]
        return info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options)?.first as? URL
    }
    private func highlight(_ on: Bool) {
        layer?.borderColor = (on ? NSColor.controlAccentColor : .separatorColor).cgColor
        layer?.borderWidth = on ? 3 : 1
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        wantsLayer = true
        layer?.cornerRadius = 12
        highlight(false)
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard file(sender) != nil else { return [] }
        highlight(true)
        return .copy
    }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { file(sender) == nil ? [] : .copy }
    override func draggingExited(_ sender: NSDraggingInfo?) { highlight(false) }
    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool { true }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        highlight(false)
        guard let url = file(sender) else { return false }
        onDrop?(url)
        return true
    }
    override func concludeDragOperation(_ sender: NSDraggingInfo?) {}
}

final class AppCell: NSTableCellView {
    private let icon = NSImageView()
    private let title = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        detail.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        for label in [title, detail] {
            label.lineBreakMode = .byTruncatingTail
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        let text = NSStackView(views: [title, detail])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 1
        let row = NSStackView(views: [icon, text])
        row.spacing = 8
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 36), icon.heightAnchor.constraint(equalToConstant: 36),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            row.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -2),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    func show(name: String, image: NSImage?, status: Status) {
        title.stringValue = name
        icon.image = image
        detail.stringValue = status.text
        detail.textColor = status.color
    }
}

extension Status {
    var color: NSColor {
        switch self {
        case .applied: return .secondaryLabelColor
        case .reverted, .replaced: return .systemOrange
        case .appMissing: return .systemRed
        case .pending, .needsImage: return .controlAccentColor
        }
    }
}
