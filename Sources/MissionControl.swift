import AppKit
import ApplicationServices

struct MissionControlLayout {
    let isActive: Bool
    let frames: [Int: CGRect]
}

final class MissionControl {
    private let modern = ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27
    private var host: AXUIElement?
    private var hostPID: pid_t?

    func layout(for windowNumbers: Set<Int>) -> MissionControlLayout {
        let bundle = modern ? "com.apple.WindowManager" : "com.apple.dock"
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first,
              let entries = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID)
                as? [[String: Any]] else {
            return MissionControlLayout(isActive: false, frames: [:])
        }
        let surfaceLayer = modern ? 19 : 18
        guard entries.contains(where: {
            $0[kCGWindowOwnerPID as String] as? Int == Int(app.processIdentifier)
                && $0[kCGWindowLayer as String] as? Int == surfaceLayer
        }) else {
            return MissionControlLayout(isActive: false, frames: [:])
        }

        var frames: [Int: CGRect] = [:]
        for entry in entries {
            guard entry[kCGWindowLayer as String] as? Int == 0,

                  let id = entry[kCGWindowNumber as String] as? Int, windowNumbers.contains(id),
                  let bounds = entry[kCGWindowBounds as String] as? [String: Any],
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { continue }
            frames[id] = frame
        }
        return MissionControlLayout(isActive: true, frames: frames)
    }

    func thumbnailFrames() -> [String: CGRect] {
        let bundle = modern ? "com.apple.WindowManager" : "com.apple.dock"
        guard AXIsProcessTrusted(),
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first else {
            return [:]
        }
        if hostPID != app.processIdentifier {
            let element = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(element, 0.02)
            host = element
            hostPID = app.processIdentifier
        }
        guard let host else { return [:] }
        let root = children(host)
        let contents: [AXUIElement]
        if modern {
            contents = root
        } else {
            guard let group = root.first(where: { identifier($0) == "mc" }) else { return [:] }
            contents = children(group)
        }
        var frames: [String: CGRect] = [:]
        for display in contents where identifier(display) == "mc.display" {
            let items = children(display)
            let tiles = modern ? items : items.filter { identifier($0) == "mc.windows" }.flatMap(children)
            for tile in tiles {
                guard attribute(tile, kAXRoleAttribute) as? String == kAXButtonRole,
                      let frame = geometry(tile) else { continue }
                if let id = attribute(tile, "wid") as? NSNumber { frames[id.stringValue] = frame }
                if let id = attribute(tile, "wid") as? String { frames[id] = frame }
                let title = attribute(tile, kAXTitleAttribute) as? String
                    ?? attribute(tile, kAXDescriptionAttribute) as? String
                if let title { frames[title] = frame }
            }
        }
        return frames
    }

    private func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private func children(_ element: AXUIElement) -> [AXUIElement] {
        attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    private func identifier(_ element: AXUIElement) -> String? {
        attribute(element, kAXIdentifierAttribute) as? String
    }

    private func geometry(_ element: AXUIElement) -> CGRect? {
        guard let position = attribute(element, kAXPositionAttribute),
              let extent = attribute(element, kAXSizeAttribute),
              CFGetTypeID(position) == AXValueGetTypeID(),
              CFGetTypeID(extent) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &point),
              AXValueGetValue(extent as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: point, size: size)
    }
}
