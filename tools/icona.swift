// Disegna l'icona di Insomnia: due occhi spalancati nella notte, con occhiaie e venuzze rosse.
// xcrun swiftc tools/icona.swift -o build/icona && build/icona build/Insomnia.iconset docs/icona.png
//   && iconutil -c icns build/Insomnia.iconset -o Resources/Insomnia.icns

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
    func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: x * s, y: y * s) }

    // Il corpo dell'icona sulla griglia di macOS: 824 px su 1024, angoli morbidi.
    let corpo = r(100 / 1024, 100 / 1024, 824 / 1024, 824 / 1024)
    let forma = NSBezierPath(roundedRect: corpo, xRadius: corpo.width * 0.225, yRadius: corpo.width * 0.225)
    NSGraphicsContext.saveGraphicsState()
    let ombra = NSShadow()
    ombra.shadowColor = colore(0x000000, 0.35)
    ombra.shadowOffset = NSSize(width: 0, height: -s * 0.012)
    ombra.shadowBlurRadius = s * 0.025
    ombra.set()
    colore(0x15122B).setFill()
    forma.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: colore(0x2E2A5E), ending: colore(0x0C0A1C))!.draw(in: forma, angle: -90)

    // Due stelline lontane
    colore(0xFFD866, 0.8).setFill()
    for (x, y, d) in [(0.25, 0.79, 0.02), (0.76, 0.81, 0.026), (0.68, 0.73, 0.013)] as [(CGFloat, CGFloat, CGFloat)] {
        NSBezierPath(ovalIn: r(x - d / 2, y - d / 2, d, d)).fill()
    }

    for (centro, verso) in [(0.355, CGFloat(-1)), (0.645, CGFloat(1))] {
        let occhio = r(centro - 0.13, 0.33, 0.26, 0.32)

        // Occhiaie: mezzelune viola scuro che spuntano sotto l'occhio, sfumate.
        NSGraphicsContext.saveGraphicsState()
        let sfuma = NSShadow()
        sfuma.shadowColor = colore(0x6A2F80, 0.9)
        sfuma.shadowBlurRadius = s * 0.025
        sfuma.shadowOffset = .zero
        sfuma.set()
        colore(0x4A2160, 0.9).setFill()
        NSBezierPath(ovalIn: r(centro - 0.142, 0.285, 0.284, 0.31)).fill()
        NSGraphicsContext.restoreGraphicsState()
        colore(0x2B1238, 0.9).setFill()
        NSBezierPath(ovalIn: r(centro - 0.136, 0.305, 0.272, 0.31)).fill()

        // Il bianco, un po' giallino, con l'ombra sotto.
        NSGraphicsContext.saveGraphicsState()
        let alone = NSShadow()
        alone.shadowColor = colore(0x000000, 0.35)
        alone.shadowOffset = NSSize(width: 0, height: -s * 0.006)
        alone.shadowBlurRadius = s * 0.015
        alone.set()
        colore(0xF6F1E4).setFill()
        let bianco = NSBezierPath(ovalIn: occhio)
        bianco.fill()
        NSGraphicsContext.restoreGraphicsState()

        // Venuzze rosse dal bordo verso l'iride, dentro il bianco.
        NSGraphicsContext.saveGraphicsState()
        bianco.addClip()
        let rosso = NSBezierPath()
        rosso.lineCapStyle = .round
        rosso.lineWidth = max(1, s * 0.0045)
        let venuzze: [(NSPoint, NSPoint, NSPoint)] = [
            (p(-0.13, 0.03), p(-0.09, 0.05), p(-0.055, 0.015)),
            (p(-0.12, -0.07), p(-0.08, -0.06), p(-0.05, -0.035)),
            (p(-0.06, -0.15), p(-0.05, -0.1), p(-0.025, -0.06)),
            (p(-0.1, 0.12), p(-0.07, 0.09), p(-0.04, 0.055)),
            (p(0.13, 0.0), p(0.09, 0.02), p(0.06, -0.005)),
            (p(0.11, -0.1), p(0.08, -0.07), p(0.05, -0.045)),
            (p(0.07, 0.15), p(0.06, 0.1), p(0.035, 0.065)),
        ]
        let mezzo = 0.49 // centro verticale dell'occhio
        for (a, b, c) in venuzze {
            let pa = NSPoint(x: centro * s + a.x * -verso, y: mezzo * s + a.y)
            let pb = NSPoint(x: centro * s + b.x * -verso, y: mezzo * s + b.y)
            let pc = NSPoint(x: centro * s + c.x * -verso, y: mezzo * s + c.y)
            rosso.move(to: pa)
            rosso.curve(to: pc, controlPoint1: pb, controlPoint2: NSPoint(x: (pb.x + pc.x) / 2, y: pb.y))
            // un rametto
            rosso.move(to: pb)
            rosso.line(to: NSPoint(x: pb.x + (pa.x - pb.x) * 0.4, y: pb.y + s * 0.018))
        }
        colore(0xD2283C, 0.85).setStroke()
        rosso.stroke()
        NSGraphicsContext.restoreGraphicsState()

        // Iride piccola e pupilla minuscola: lo sguardo fisso di chi non dorme da giorni.
        let iride = 0.075
        colore(0x7A8BA6).setFill()
        NSBezierPath(ovalIn: r(centro - iride / 2, mezzo - iride / 2, iride, iride)).fill()
        colore(0x0B0B14).setFill()
        let pupilla = 0.028
        NSBezierPath(ovalIn: r(centro - pupilla / 2, mezzo - pupilla / 2, pupilla, pupilla)).fill()
        colore(0xFFFFFF, 0.9).setFill()
        NSBezierPath(ovalIn: r(centro + 0.008, mezzo + 0.012, 0.014, 0.014)).fill()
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
