import AppKit
import QuartzCore

private final class WindowAccent: NSPanel {
    private static let blur: CGFloat = 7
    private static let spread: CGFloat = 7
    private static let padding: CGFloat = spread + 2 * blur
    private static let fadeDuration = 2.0 / 60
    private var wantsAccent = false
    private let haloContainer = CALayer()
    private let halo = CALayer()
    private let haloMask = CAShapeLayer()
    private let stroke = CAShapeLayer()

    init(color: NSColor) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        animationBehavior = .none
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        if ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27 {
            collectionBehavior.insert(.stationary)
        }

        let view = NSView()
        view.wantsLayer = true
        contentView = view
        halo.shadowColor = color.cgColor
        halo.shadowOffset = .zero
        halo.shadowRadius = Self.blur
        halo.shadowOpacity = 0.6
        haloMask.fillRule = .evenOdd
        haloContainer.mask = haloMask
        haloContainer.addSublayer(halo)
        stroke.fillColor = NSColor.clear.cgColor
        stroke.strokeColor = color.cgColor
        stroke.lineWidth = 3
        stroke.opacity = 0.8
        view.layer?.addSublayer(haloContainer)
        view.layer?.addSublayer(stroke)
    }

    func updateColor(_ color: NSColor) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stroke.strokeColor = color.cgColor
        halo.shadowColor = color.cgColor
        CATransaction.commit()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func show(around tile: CGRect, desktopWidth: CGFloat, reanchor: Bool) {
        let frame = tile.insetBy(dx: -Self.padding, dy: -Self.padding)
        if frame != self.frame {
            setFrame(frame, display: false, animate: false)
            let bounds = CGRect(origin: .zero, size: frame.size)
            let edge = bounds.insetBy(dx: Self.padding, dy: Self.padding)
            let radius = 12 * min(1, tile.width / desktopWidth)
            let expanded = edge.insetBy(dx: -Self.spread, dy: -Self.spread)
            let cutout = CGMutablePath()
            cutout.addRect(bounds)
            cutout.addRoundedRect(in: edge, cornerWidth: radius, cornerHeight: radius)

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            haloContainer.frame = bounds
            halo.frame = bounds
            haloMask.frame = bounds
            haloMask.path = cutout
            halo.shadowPath = CGPath(roundedRect: expanded, cornerWidth: radius + Self.spread,
                                     cornerHeight: radius + Self.spread, transform: nil)
            stroke.frame = bounds
            stroke.path = CGPath(roundedRect: edge, cornerWidth: radius, cornerHeight: radius, transform: nil)
            CATransaction.commit()
        }
        if reanchor || !isVisible {
            if !isVisible { alphaValue = 0 }
            orderFrontRegardless()
        }
        guard !wantsAccent else { return }
        wantsAccent = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeDuration
            context.timingFunction = CAMediaTimingFunction(name: .linear)
            animator().alphaValue = 1
        }
    }

    func dismiss() {
        guard wantsAccent else { return }
        wantsAccent = false
        orderOut(nil)
        alphaValue = 0
    }

}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let missionControl = MissionControl()
    private var timer: Timer?
    private var missionControlOpenedAt: TimeInterval?
    private var fallback: [String: CGRect] = [:]
    private var nextFallbackRead: TimeInterval = 0
    private var status: NSStatusItem!
    private let currentTabs = CurrentTabsController()
    private var currentWindows: [CurrentWindow] = []
    private var nextWindowRead: TimeInterval = 0
    private var rememberedColors = UserDefaults.standard.dictionary(forKey: "windowColors") as? [String: String] ?? [:]

    private struct CurrentAccent {
        let panel: WindowAccent
        var lastFrame: CGRect?
        var firstFrameAt: TimeInterval?
        var usesLiveGeometry = false
    }

    private var currentAccents: [Int: CurrentAccent] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.image = colorWheelIcon()
        status.button?.toolTip = "Colorpanels"
        let menu = NSMenu()
        let heading = NSMenuItem(title: "Colorpanels", action: nil, keyEquivalent: "")
        heading.attributedTitle = NSAttributedString(
            string: heading.title,
            attributes: [.font: NSFont.boldSystemFont(ofSize: NSFont.menuFont(ofSize: 0).pointSize)]
        )
        heading.isEnabled = false
        menu.addItem(heading)
        menu.addItem(withTitle: "Set Colors…", action: #selector(showCurrentTabs), keyEquivalent: "")
        menu.addItem(withTitle: "Accessibility Settings…", action: #selector(openAccessibility), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Colorpanels", action: #selector(NSApplication.terminate(_:)),
                     keyEquivalent: "q")
        for item in menu.items where item.action != #selector(NSApplication.terminate(_:)) {
            item.target = self
        }
        status.menu = menu

        currentTabs.onColorChange = { [weak self] window, color in
            self?.remember(color, for: window)
        }
        showCurrentTabs()
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showCurrentTabs()
        return true
    }

    @objc private func openAccessibility() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func refresh() {
        guard let screen = NSScreen.screens.first else { return }
        let externalIDs = currentWindows.filter { color(for: $0) != "Off" }.map { $0.number }
        let layout = missionControl.layout(for: Set(externalIDs))
        let now = ProcessInfo.processInfo.systemUptime
        guard layout.isActive else {
            if missionControlOpenedAt != nil {
                currentAccents.values.forEach { $0.panel.dismiss() }
                currentAccents.removeAll()
                nextWindowRead = now + 0.35
                fallback = [:]
                missionControlOpenedAt = nil
                nextFallbackRead = 0
            }
            if now >= nextWindowRead {
                nextWindowRead = now + 0.8
                currentWindows = listCurrentWindows()
                updateCurrentTabs()
            }
            return
        }

        let openedAt = missionControlOpenedAt ?? now
        missionControlOpenedAt = openedAt
        let elapsed = now - openedAt
        // Keep AX thumbnail geometry available when the WindowServer has no live frame.
        if now >= nextFallbackRead, !externalIDs.isEmpty {
            fallback = missionControl.thumbnailFrames()
            nextFallbackRead = now + 1.0 / 30
        }
        refreshCurrentAccents(layout: layout, screen: screen, now: now, elapsed: elapsed)
    }

    @objc private func showCurrentTabs() {
        currentWindows = listCurrentWindows()
        updateCurrentTabs()
        currentTabs.show()
    }

    private func windowColorKey(for window: CurrentWindow) -> String? {
        guard let title = window.title else { return nil }
        return "\(window.appID)\u{1F}\(title)"
    }

    private func color(for window: CurrentWindow) -> String {
        if let key = windowColorKey(for: window), let saved = rememberedColors[key] { return saved }
        return rememberedColors[window.appID] ?? "Off"
    }

    private func remember(_ color: String, for window: CurrentWindow) {
        let siblings = currentWindows.filter { $0.appID == window.appID }
        let uniqueTitle = siblings.filter { $0.title == window.title }.count == 1
        if siblings.count > 1, uniqueTitle, let key = windowColorKey(for: window) {
            rememberedColors[key] = color
        } else {
            rememberedColors[window.appID] = color
            if let key = windowColorKey(for: window) { rememberedColors.removeValue(forKey: key) }
        }
        UserDefaults.standard.set(rememberedColors, forKey: "windowColors")
        updateCurrentTabs()
    }

    private func updateCurrentTabs() {
        currentTabs.update(currentWindows, colors: currentWindows.map { color(for: $0) })
    }

    private func refreshCurrentAccents(layout: MissionControlLayout, screen: NSScreen,
                                       now: TimeInterval, elapsed: TimeInterval) {
        let titleCounts = Dictionary(grouping: currentWindows.compactMap { $0.title }, by: { $0 })
        for window in currentWindows {
            guard let option = PaletteColor.options.first(where: { $0.name == color(for: window) }) else {
                currentAccents.removeValue(forKey: window.number)?.panel.dismiss()
                continue
            }
            var accent = currentAccents[window.number] ?? CurrentAccent(panel: WindowAccent(color: option.color))
            let live = layout.frames[window.number]
            if let live, live != window.frame { accent.usesLiveGeometry = true }
            let namedFrame = window.title.flatMap { titleCounts[$0]?.count == 1 ? fallback[$0] : nil }
            let tile = accent.usesLiveGeometry
                ? live.flatMap { $0 == window.frame ? nil : $0 }
                : fallback[String(window.number)] ?? namedFrame
            defer { currentAccents[window.number] = accent }
            guard let tile, tile.width > 40, tile.height > 40 else {
                accent.panel.dismiss()
                accent.lastFrame = nil
                continue
            }
            let firstFrame = accent.firstFrameAt ?? now
            accent.firstFrameAt = firstFrame
            let moving = accent.lastFrame.map { $0 != tile } ?? false
            accent.lastFrame = tile
            guard !moving, now - firstFrame >= 10.0 / 60 else {
                accent.panel.dismiss()
                continue
            }
            let frame = CGRect(x: tile.minX, y: screen.frame.maxY - tile.maxY,
                               width: tile.width, height: tile.height)
            accent.panel.show(around: frame, desktopWidth: window.frame.width,
                              reanchor: (0.213..<0.248).contains(elapsed) || (0.78..<0.80).contains(elapsed))
        }
    }


}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
