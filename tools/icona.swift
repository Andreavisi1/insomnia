// Disegna l'icona dell'app: due occhi spalancati nella notte.
// xcrun swiftc tools/icona.swift -o build/icona && build/icona build/NienteNanna.iconset
//   && iconutil -c icns build/NienteNanna.iconset -o Resources/NienteNanna.icns

import AppKit

func colore(_ esadecimale: UInt32, _ alfa: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((esadecimale >> 16) & 0xFF) / 255, green: CGFloat((esadecimale >> 8) & 0xFF) / 255,
            blue: CGFloat(esadecimale & 0xFF) / 255, alpha: alfa)
}

func disegna(_ lato: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: lato, pixelsHigh: lato, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(lato)
    func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect { NSRect(x: x * s, y: y * s, width: w * s, height: h * s) }

    // Il corpo dell'icona sulla griglia di macOS: 824 px su 1024, angoli morbidi.
    let corpo = r(100 / 1024, 100 / 1024, 824 / 1024, 824 / 1024)
    let forma = NSBezierPath(roundedRect: corpo, xRadius: corpo.width * 0.225, yRadius: corpo.width * 0.225)
    NSGraphicsContext.saveGraphicsState()
    let ombra = NSShadow()
    ombra.shadowColor = colore(0x000000, 0.35)
    ombra.shadowOffset = NSSize(width: 0, height: -s * 0.012)
    ombra.shadowBlurRadius = s * 0.025
    ombra.set()
    colore(0x1B2257).setFill()
    forma.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: colore(0x3C4FB4), ending: colore(0x141A44))!.draw(in: forma, angle: -90)

    // Stelline
    colore(0xFFD866).setFill()
    for (x, y, d) in [(0.24, 0.78, 0.022), (0.75, 0.80, 0.03), (0.66, 0.70, 0.016), (0.33, 0.70, 0.014)] as [(CGFloat, CGFloat, CGFloat)] {
        NSBezierPath(ovalIn: r(x - d / 2, y - d / 2, d, d)).fill()
    }

    // Gli occhi: bianchi grandi, pupille in alto, un luccichio.
    for centro in [0.355, 0.645] as [CGFloat] {
        let occhio = r(centro - 0.125, 0.285, 0.25, 0.34)
        NSGraphicsContext.saveGraphicsState()
        let alone = NSShadow()
        alone.shadowColor = colore(0x000000, 0.3)
        alone.shadowOffset = NSSize(width: 0, height: -s * 0.008)
        alone.shadowBlurRadius = s * 0.02
        alone.set()
        colore(0xFFFFFF).setFill()
        NSBezierPath(ovalIn: occhio).fill()
        NSGraphicsContext.restoreGraphicsState()
        colore(0x101433).setFill()
        let pupilla = r(centro - 0.06 + 0.015, 0.455, 0.12, 0.12)
        NSBezierPath(ovalIn: pupilla).fill()
        colore(0xFFFFFF).setFill()
        NSBezierPath(ovalIn: r(centro + 0.03, 0.525, 0.035, 0.035)).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let cartella = URL(fileURLWithPath: CommandLine.arguments[1])
try? FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for scala in [1, 2] {
        let nome = scala == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        let png = disegna(base * scala).representation(using: .png, properties: [:])!
        try png.write(to: cartella.appendingPathComponent(nome))
    }
}
if CommandLine.arguments.count > 2 {
    try disegna(512).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
}
