// Zeichnet das Hintergrundbild des macOS-DMG (Nachtstadt, Schriftzug, Pfeil).
// Aufruf: swift dmg_background.swift <ausgabe.png> <skalierung 1|2>
import AppKit

let args = CommandLine.arguments
let out = args[1]
let s = CGFloat(Double(args[2]) ?? 1)
let W: CGFloat = 640, H: CGFloat = 400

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

// Himmel
NSGradient(colors: [rgb(0x07040f), rgb(0x1a0b33), rgb(0x2e1a5c)])!
    .draw(in: NSRect(x: 0, y: 0, width: W, height: H), angle: -90)

// Sterne
var seed: UInt64 = 7
func rnd() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1; return CGFloat(seed >> 33) / CGFloat(1 << 31) }
for _ in 0..<70 {
    rgb(0xe8e2ff, 0.25 + rnd() * 0.5).setFill()
    let d = rnd() < 0.85 ? 1.0 : 2.0
    NSRect(x: rnd() * W, y: 150 + rnd() * (H - 150), width: d, height: d).fill()
}

// Skyline mit beleuchteten Fenstern
let windows: [UInt32] = [0xff3df0, 0x3df5ff, 0xffd166, 0xb48cff]
var x: CGFloat = -10
while x < W {
    let bw = 26 + rnd() * 40, bh = 30 + rnd() * 70
    rgb(0x0d0a18).setFill()
    NSRect(x: x, y: 0, width: bw, height: bh).fill()
    var wy: CGFloat = 8
    while wy < bh - 8 {
        var wx = x + 5
        while wx < x + bw - 7 {
            if rnd() < 0.35 { rgb(windows[Int(rnd() * 4) % 4], 0.85).setFill()
                NSRect(x: wx, y: wy, width: 3, height: 3).fill() }
            wx += 7
        }
        wy += 9
    }
    x += bw + 2
}
// Neonlinie am Boden
rgb(0xff3df0, 0.9).setFill(); NSRect(x: 0, y: 0, width: W, height: 2).fill()

// Schriftzug mit Glühen
func text(_ str: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, y: CGFloat,
          glow: NSColor? = nil, kern: CGFloat = 0) {
    let shadow = NSShadow()
    if let g = glow { shadow.shadowColor = g; shadow.shadowBlurRadius = 14; shadow.shadowOffset = .zero }
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color,
        .kern: kern, .shadow: shadow]
    let a = NSAttributedString(string: str, attributes: attrs)
    a.draw(at: NSPoint(x: (W - a.size().width) / 2, y: y))
}
text("NIVO CITY", size: 46, weight: .heavy, color: rgb(0xffffff), y: H - 86,
     glow: rgb(0xff3df0), kern: 10)
text("Zum Installieren in den Programme-Ordner ziehen", size: 13, weight: .medium,
     color: rgb(0x3df5ff, 0.9), y: H - 116)

// Pfeil zwischen App (x 160) und Programme (x 480), Symbolmitte y 200 von oben
let ay = H - 200
let arrow = NSBezierPath()
arrow.move(to: NSPoint(x: 250, y: ay)); arrow.line(to: NSPoint(x: 380, y: ay))
arrow.move(to: NSPoint(x: 366, y: ay + 12)); arrow.line(to: NSPoint(x: 384, y: ay))
arrow.line(to: NSPoint(x: 366, y: ay - 12))
arrow.lineWidth = 4; arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round
let glow = NSShadow(); glow.shadowColor = rgb(0x3df5ff); glow.shadowBlurRadius = 10; glow.set()
rgb(0x3df5ff).setStroke(); arrow.stroke()

NSGraphicsContext.current = nil
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
