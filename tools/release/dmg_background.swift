// Draws the background image of the macOS DMG (night city, lettering, arrow).
// Call: swift dmg_background.swift <output.png> <scale 1|2> <logo.png>
import AppKit

let args = CommandLine.arguments
let out = args[1]
let s = CGFloat(Double(args[2]) ?? 1)
let W: CGFloat = 900, H: CGFloat = 600

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W * s), pixelsHigh: Int(H * s),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext
ctx.scaleBy(x: s, y: s)

// Sky: deep night at the top, warm amber haze at the horizon
NSGradient(colors: [rgb(0x0a0712), rgb(0x1a1020), rgb(0x3a2318), rgb(0x5a3a1e)],
           atLocations: [0, 0.45, 0.82, 1], colorSpace: .sRGB)!
    .draw(in: NSRect(x: 0, y: 0, width: W, height: H), angle: -90)

// Stars (upper sky only)
var seed: UInt64 = 7
func rnd() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1; return CGFloat(seed >> 33) / CGFloat(1 << 31) }
for _ in 0..<90 {
    rgb(0xfff1dc, 0.15 + rnd() * 0.45).setFill()
    let d = rnd() < 0.85 ? 1.0 : 2.0
    NSRect(x: rnd() * W, y: 260 + rnd() * (H - 260), width: d, height: d).fill()
}

// Skyline with warm windows, different mood per building
let moods: [[UInt32]] = [[0xffe2b0, 0xffd08a], [0xffc46b, 0xffb04d], [0xfff3d6, 0xffe6bf], [0xffd9a0, 0xf2b880]]
var x: CGFloat = -10
while x < W {
    let bw = 26 + rnd() * 40, bh = 16 + rnd() * 30
    rgb(0x120c10).setFill()
    NSRect(x: x, y: 0, width: bw, height: bh).fill()
    let mood = moods[Int(rnd() * 4) % 4]
    var wy: CGFloat = 7
    while wy < bh - 7 {
        var wx = x + 5
        while wx < x + bw - 7 {
            if rnd() < 0.3 { rgb(mood[Int(rnd() * 2) % 2], 0.5 + rnd() * 0.4).setFill()
                NSRect(x: wx, y: wy, width: 3, height: 3).fill() }
            wx += 7
        }
        wy += 9
    }
    x += bw + 2
}

let amber = rgb(0xffb35c), cream = rgb(0xfff1dc)

func text(_ str: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, y: CGFloat,
          glow: NSColor? = nil, kern: CGFloat = 0, mono: Bool = false) {
    let shadow = NSShadow()
    if let g = glow { shadow.shadowColor = g; shadow.shadowBlurRadius = 14; shadow.shadowOffset = .zero }
    let font = mono ? NSFont.monospacedSystemFont(ofSize: size, weight: weight)
                    : NSFont.systemFont(ofSize: size, weight: weight)
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font, .foregroundColor: color, .kern: kern, .shadow: shadow]
    let a = NSAttributedString(string: str, attributes: attrs)
    a.draw(at: NSPoint(x: (W - a.size().width) / 2, y: y))
}
// Logo instead of a drawn title
let logo = NSImage(contentsOfFile: args[3])!
let lw: CGFloat = 250, lh = lw * logo.size.height / logo.size.width
logo.draw(in: NSRect(x: (W - lw) / 2, y: H - 20 - lh, width: lw, height: lh))
text("Zum Installieren in den Programme-Ordner ziehen", size: 14, weight: .semibold,
     color: cream, y: H - 166)

// Light plates under the icon labels: Finder draws the labels in dark text
for cx in [290, 610] as [CGFloat] {
    cream.withAlphaComponent(0.92).setFill()
    NSBezierPath(roundedRect: NSRect(x: cx - 78, y: H - 336, width: 156, height: 26),
                 xRadius: 13, yRadius: 13).fill()
}

// Arrow between app (x 290) and Applications (x 610), icon center y 250 from the top
let ay = H - 250
let arrow = NSBezierPath()
arrow.move(to: NSPoint(x: 380, y: ay)); arrow.line(to: NSPoint(x: 510, y: ay))
arrow.move(to: NSPoint(x: 496, y: ay + 12)); arrow.line(to: NSPoint(x: 514, y: ay))
arrow.line(to: NSPoint(x: 496, y: ay - 12))
arrow.lineWidth = 4; arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round
NSGraphicsContext.saveGraphicsState()
let glow = NSShadow(); glow.shadowColor = rgb(0xff9a3c); glow.shadowBlurRadius = 10; glow.set()
amber.setStroke(); arrow.stroke()
NSGraphicsContext.restoreGraphicsState()

// Unlock hint: the app is not notarized. The command lies copyable in the
// text file at {540, 480}; the install script sits at {360, 480}; its label gets a light plate like the others.
let box = NSRect(x: 150, y: 180, width: 600, height: 64)
rgb(0x0a0712, 0.82).setFill()
let bp = NSBezierPath(roundedRect: box, xRadius: 10, yRadius: 10); bp.fill()
amber.withAlphaComponent(0.6).setStroke(); bp.lineWidth = 1; bp.stroke()
text("Doppelklick auf „Installieren“ unten erledigt alles. Oder selbst im Terminal:", size: 13,
     weight: .semibold, color: amber, y: 216)
text("xattr -dr com.apple.quarantine \"/Applications/Nivo City.app\"", size: 13,
     weight: .medium, color: cream, y: 192, mono: true)
cream.withAlphaComponent(0.92).setFill()
for cx in [360, 540] as [CGFloat] {
    NSBezierPath(roundedRect: NSRect(x: cx - 82, y: 26, width: 164, height: 26),
                 xRadius: 13, yRadius: 13).fill()
}

NSGraphicsContext.current = nil
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
