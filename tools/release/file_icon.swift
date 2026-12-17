// Draws the icon of the install script (dark tile, amber open lock) and sets it
// as the custom Finder icon of a file.
// Call: swift file_icon.swift <file>
import AppKit

let size: CGFloat = 512
let img = NSImage(size: NSSize(width: size, height: size))
img.lockFocus()
let tile = NSRect(x: 24, y: 24, width: size - 48, height: size - 48)
let path = NSBezierPath(roundedRect: tile, xRadius: 96, yRadius: 96)
NSColor(srgbRed: 0.04, green: 0.03, blue: 0.07, alpha: 1).setFill(); path.fill()
NSGraphicsContext.saveGraphicsState()
let glow = NSShadow()
glow.shadowColor = NSColor(srgbRed: 1, green: 0.6, blue: 0.24, alpha: 1)
glow.shadowBlurRadius = 18; glow.shadowOffset = .zero; glow.set()
NSColor(srgbRed: 1, green: 0.7, blue: 0.36, alpha: 1).setStroke()
path.lineWidth = 14; path.stroke()
let cfg = NSImage.SymbolConfiguration(pointSize: 230, weight: .semibold)
    .applying(.init(paletteColors: [NSColor(srgbRed: 1, green: 0.95, blue: 0.86, alpha: 1)]))
if let sym = NSImage(systemSymbolName: "lock.open.fill", accessibilityDescription: nil)?
    .withSymbolConfiguration(cfg) {
    let s = sym.size
    sym.draw(in: NSRect(x: (size - s.width) / 2, y: (size - s.height) / 2,
                        width: s.width, height: s.height))
}
NSGraphicsContext.restoreGraphicsState()
img.unlockFocus()
if !NSWorkspace.shared.setIcon(img, forFile: CommandLine.arguments[1]) {
    FileHandle.standardError.write("could not set icon\n".data(using: .utf8)!); exit(1)
}
