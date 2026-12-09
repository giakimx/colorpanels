import AppKit
import ApplicationServices

struct CurrentWindow: Equatable {
    let number: Int
    let appID: String
    let appName: String
    let title: String?
    let frame: CGRect
}

func listCurrentWindows() -> [CurrentWindow] {
    let entries = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        as? [[String: Any]] ?? []
    let apps = Dictionary(uniqueKeysWithValues: NSWorkspace.shared.runningApplications
        .filter { $0.activationPolicy == .regular && !$0.isHidden && $0.processIdentifier != getpid() }
        .map { (Int($0.processIdentifier), $0) })
    var accessibilityTitles: [Int: [(CGRect, String)]] = [:]
    return entries.compactMap { entry in
        guard entry[kCGWindowLayer as String] as? Int == 0,
              let pid = entry[kCGWindowOwnerPID as String] as? Int, let app = apps[pid],
              let id = app.bundleIdentifier, let name = app.localizedName,
              let number = entry[kCGWindowNumber as String] as? Int,
              let bounds = entry[kCGWindowBounds as String] as? [String: Any],
              let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary),
              frame.width >= 100, frame.height >= 80 else { return nil }
        if accessibilityTitles[pid] == nil {
            accessibilityTitles[pid] = AXIsProcessTrusted() ? namedWindows(pid: app.processIdentifier) : []
        }
        let matches = accessibilityTitles[pid, default: []].filter { candidate in
            let rect = candidate.0
            return abs(rect.minX - frame.minX) < 3 && abs(rect.minY - frame.minY) < 3
                && abs(rect.width - frame.width) < 3 && abs(rect.height - frame.height) < 3
        }
        let title = matches.count == 1 ? matches.first?.1 : entry[kCGWindowName as String] as? String
        return CurrentWindow(number: number, appID: id, appName: name,
                             title: title?.isEmpty == false ? title : nil, frame: frame)
    }.sorted {
        if $0.appName != $1.appName { return $0.appName.localizedStandardCompare($1.appName) == .orderedAscending }
        return $0.number < $1.number
    }
}

private func namedWindows(pid: pid_t) -> [(CGRect, String)] {
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 0.03)
    func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value
    }
    guard let windows = attribute(app, kAXWindowsAttribute) as? [AXUIElement] else { return [] }
    return windows.compactMap { window in
        guard let title = attribute(window, kAXTitleAttribute) as? String, !title.isEmpty,
              let position = attribute(window, kAXPositionAttribute),
              let extent = attribute(window, kAXSizeAttribute),
              CFGetTypeID(position) == AXValueGetTypeID(),
              CFGetTypeID(extent) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &point),
              AXValueGetValue(extent as! AXValue, .cgSize, &size) else { return nil }
        return (CGRect(origin: point, size: size), title)
    }
}

private final class TabsDocumentView: NSView {
    override var isFlipped: Bool { true }
}

private final class TabsScroller: NSScroller {
    override func draw(_ dirtyRect: NSRect) {
        let slot = rect(for: .knobSlot)
        let knob = rect(for: .knob)
        drawBar(slot, color: .quaternaryLabelColor)
        drawBar(knob, color: .secondaryLabelColor)
    }

    private func drawBar(_ rect: CGRect, color: NSColor) {
        guard !rect.isEmpty else { return }
        let bar = rect.insetBy(dx: rect.width / 4, dy: 0)
        color.withAlphaComponent(color.alphaComponent * 0.5).setFill()
        NSBezierPath(roundedRect: bar, xRadius: bar.width / 2, yRadius: bar.width / 2).fill()
    }
}

private final class WindowColorButton: NSButton {
    let colorName: String
    private let dot: NSImage?

    init(colorName: String, target: AnyObject, action: Selector) {
        self.colorName = colorName
        dot = PaletteColor.options.first { $0.name == colorName }?.dot
        super.init(frame: CGRect(x: 0, y: 0, width: 110, height: 26))
        self.target = target
        self.action = action
        title = ""
        bezelStyle = .rounded
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if let dot {
            dot.draw(in: CGRect(x: 10, y: bounds.midY - 7, width: 14, height: 14))
        }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.systemFontSize),
            .foregroundColor: NSColor.controlTextColor
        ]
        let label = NSAttributedString(string: colorName, attributes: attributes)
        label.draw(at: CGPoint(x: 30, y: bounds.midY - label.size().height / 2))

        let arrow = NSBezierPath()
        let x = bounds.maxX - 14
        let y = bounds.midY
        arrow.move(to: CGPoint(x: x - 2.5, y: y + (isFlipped ? -1 : 1)))
        arrow.line(to: CGPoint(x: x, y: y + (isFlipped ? 2 : -2)))
        arrow.line(to: CGPoint(x: x + 2.5, y: y + (isFlipped ? -1 : 1)))
        arrow.lineWidth = 1.2
        arrow.lineCapStyle = .round
        arrow.lineJoinStyle = .round
        NSColor.secondaryLabelColor.setStroke()
        arrow.stroke()
    }
}

private final class TabsScrollView: NSScrollView {
    override func tile() {
        super.tile()
        guard let documentView, documentView.frame.width != contentView.bounds.width else { return }
        documentView.setFrameSize(NSSize(width: contentView.bounds.width, height: documentView.frame.height))
    }
}

final class CurrentTabsController: NSObject {
    private let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 550, height: 400),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
    private let rows = NSStackView()
    private let document = TabsDocumentView(frame: CGRect(x: 0, y: 0, width: 506, height: 44))
    private var listed: [CurrentWindow] = []
    private var selected: [String] = []
    var onColorChange: ((CurrentWindow, String) -> Void)?

    override init() {
        super.init()
        window.title = "Colorpanels"
        window.isReleasedWhenClosed = false

        let heading = NSTextField(labelWithString: "Current Tabs")
        heading.font = .systemFont(ofSize: 23, weight: .semibold)
        let caption = NSTextField(labelWithString: "Choose a Mission Control border for an open window.")
        caption.textColor = .secondaryLabelColor
        let icon = NSImageView(image: colorWheelIcon(size: 46))
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.setAccessibilityElement(false)
        let padding: CGFloat = 22
        let iconWidth = ceil(heading.fittingSize.height + 6 + caption.fittingSize.height)
        let width = ceil(caption.fittingSize.width) + iconWidth + 12 + 2 * padding
        let scroll = TabsScrollView()
        scroll.hasVerticalScroller = true
        scroll.verticalScroller = TabsScroller()
        scroll.drawsBackground = false

        document.autoresizingMask = [.width]
        rows.orientation = .vertical
        rows.alignment = .leading
        rows.spacing = 10
        rows.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(rows)
        scroll.documentView = document

        let content = NSView(frame: CGRect(x: 0, y: 0, width: width, height: 400))
        for view in [icon, heading, caption, scroll] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            heading.topAnchor.constraint(equalTo: content.topAnchor, constant: 22),
            icon.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 22),
            icon.topAnchor.constraint(equalTo: heading.topAnchor),
            icon.bottomAnchor.constraint(equalTo: caption.bottomAnchor),
            icon.widthAnchor.constraint(equalTo: icon.heightAnchor),
            heading.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 12),
            caption.topAnchor.constraint(equalTo: heading.bottomAnchor, constant: 6),
            caption.leadingAnchor.constraint(equalTo: heading.leadingAnchor),
            caption.trailingAnchor.constraint(lessThanOrEqualTo: content.trailingAnchor, constant: -22),
            scroll.topAnchor.constraint(equalTo: caption.bottomAnchor, constant: 18),
            scroll.leadingAnchor.constraint(equalTo: icon.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -22),
            scroll.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -16),
            rows.topAnchor.constraint(equalTo: document.topAnchor),
            rows.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            rows.trailingAnchor.constraint(equalTo: document.trailingAnchor),
            rows.bottomAnchor.constraint(lessThanOrEqualTo: document.bottomAnchor)
        ])
        window.contentView = content
        window.contentMinSize = NSSize(width: width, height: 250)
        window.setContentSize(NSSize(width: width, height: 400))
        window.center()
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func update(_ windows: [CurrentWindow], colors: [String]) {
        let sameRows = windows.count == listed.count && zip(windows, listed).allSatisfy {
            $0.number == $1.number && $0.appID == $1.appID && $0.title == $1.title
        }
        let needsUpdate = rows.arrangedSubviews.isEmpty || !sameRows || colors != selected
        listed = windows
        selected = colors
        guard needsUpdate else { return }
        for view in rows.arrangedSubviews {
            rows.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        if windows.isEmpty {
            rows.addArrangedSubview(NSTextField(labelWithString: "Open an app window to see it here."))
        }
        var previousAppID: String?
        var dividerCount = 0
        for (index, entry) in windows.enumerated() {
            if let previousAppID, previousAppID != entry.appID {
                let divider = NSBox()
                divider.boxType = .separator
                rows.addArrangedSubview(divider)
                NSLayoutConstraint.activate([
                    divider.widthAnchor.constraint(equalTo: rows.widthAnchor),
                    divider.heightAnchor.constraint(equalToConstant: 1)
                ])
                dividerCount += 1
            }
            previousAppID = entry.appID
            let title = NSTextField(labelWithString: entry.appName)
            title.font = .systemFont(ofSize: 13, weight: .semibold)
            let subtitle = NSTextField(labelWithString: entry.title ?? "Window")
            subtitle.textColor = .secondaryLabelColor
            subtitle.lineBreakMode = .byTruncatingTail
            let labels = NSStackView(views: [title, subtitle])
            labels.orientation = .vertical
            labels.alignment = .leading
            labels.spacing = 2
            labels.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

            let picker = WindowColorButton(colorName: colors[index], target: self, action: #selector(openColorMenu(_:)))
            picker.tag = index
            picker.setAccessibilityLabel("Border color for \(entry.appName), \(entry.title ?? "window")")
            picker.setAccessibilityValue(colors[index])
            picker.widthAnchor.constraint(equalToConstant: 110).isActive = true

            let row = NSView()
            labels.translatesAutoresizingMaskIntoConstraints = false
            picker.translatesAutoresizingMaskIntoConstraints = false
            row.addSubview(labels)
            row.addSubview(picker)
            rows.addArrangedSubview(row)
            NSLayoutConstraint.activate([
                row.widthAnchor.constraint(equalTo: rows.widthAnchor),
                row.heightAnchor.constraint(equalToConstant: 44),
                labels.leadingAnchor.constraint(equalTo: row.leadingAnchor),
                labels.centerYAnchor.constraint(equalTo: row.centerYAnchor),
                labels.trailingAnchor.constraint(lessThanOrEqualTo: picker.leadingAnchor, constant: -14),
                picker.heightAnchor.constraint(equalToConstant: 26),
                picker.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -8),
                picker.centerYAnchor.constraint(equalTo: row.centerYAnchor)
            ])
        }
        let count = max(1, windows.count)
        let height = count * 44 + dividerCount + (count + dividerCount - 1) * 10
        document.setFrameSize(NSSize(width: document.frame.width, height: CGFloat(height)))
    }

    @objc private func openColorMenu(_ sender: NSButton) {
        guard listed.indices.contains(sender.tag) else { return }
        let window = listed[sender.tag]
        let currentColor = selected[sender.tag]
        let menu = NSMenu(title: "Border color")
        for color in ["Off"] + PaletteColor.options.map(\.name) {
            let item = menu.addItem(withTitle: color, action: #selector(changeColor(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = window
            item.state = color == currentColor ? .on : .off
            item.image = PaletteColor.options.first { $0.name == color }?.dot
        }
        menu.popUp(positioning: menu.items.first { $0.state == .on },
                   at: CGPoint(x: 0, y: sender.bounds.midY), in: sender)
    }

    @objc private func changeColor(_ sender: NSMenuItem) {
        guard let window = sender.representedObject as? CurrentWindow else { return }
        onColorChange?(window, sender.title)
    }
}
