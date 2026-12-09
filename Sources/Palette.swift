import AppKit

func colorWheelIcon(size: CGFloat = 17) -> NSImage {
    let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2 - 0.5
        let circle = NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5))
        NSGraphicsContext.saveGraphicsState()
        circle.addClip()
        for angle in stride(from: 0, to: 360, by: 2) {
            NSColor(calibratedHue: CGFloat(angle) / 360, saturation: 0.72,
                    brightness: 1, alpha: 1).setFill()
            let slice = NSBezierPath()
            slice.move(to: center)
            slice.appendArc(withCenter: center, radius: radius + 1,
                            startAngle: CGFloat(angle), endAngle: CGFloat(angle + 3))
            slice.close()
            slice.fill()
        }
        NSGradient(starting: NSColor.white.withAlphaComponent(0.8), ending: .clear)?
            .draw(in: circle, relativeCenterPosition: .zero)
        NSGraphicsContext.restoreGraphicsState()
        return true
    }
    image.isTemplate = false
    image.accessibilityDescription = "Colorpanels"
    return image
}

struct PaletteColor {
    let name: String
    let hex: UInt32

    var color: NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
                green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    var dot: NSImage {
        NSImage(size: NSSize(width: 14, height: 14), flipped: false) { rect in
            color.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1)).fill()
            return true
        }
    }

    static let options = [
        PaletteColor(name: "Red", hex: 0xFF565F),
        PaletteColor(name: "Orange", hex: 0xFFA255),
        PaletteColor(name: "Yellow", hex: 0xF0FF56),
        PaletteColor(name: "Green", hex: 0x55F995),
        PaletteColor(name: "Aqua", hex: 0x55E8FF),
        PaletteColor(name: "Blue", hex: 0x5D7EFF),
        PaletteColor(name: "Violet", hex: 0xA060FF),
        PaletteColor(name: "Pink", hex: 0xFF58B8)
    ]
}
