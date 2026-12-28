// Gera Resources/AppIcon.icns a partir de uma arte quadrada.
// Uso: swift scripts/make-icon.swift arte.png Resources/AppIcon.icns
import AppKit

let args = CommandLine.arguments
guard args.count == 3, let art = NSImage(contentsOfFile: args[1]) else {
    fatalError("uso: make-icon.swift arte.png saida.icns")
}
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }

func render(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    // Grade de ícones do macOS: forma de 824 px numa tela de 1024.
    let scale = CGFloat(pixels) / 1024
    let tile = NSRect(x: 100 * scale, y: 100 * scale, width: 824 * scale, height: 824 * scale)
    NSBezierPath(roundedRect: tile, xRadius: 185 * scale, yRadius: 185 * scale).addClip()
    // Nos tamanhos pequenos, aproxima a xícara para continuar legível.
    let full = NSRect(origin: .zero, size: art.size)
    let crop = pixels <= 64 ? full.insetBy(dx: full.width * 0.13, dy: full.height * 0.13)
        .offsetBy(dx: full.width * 0.01, dy: -full.height * 0.03) : full
    art.draw(in: tile, from: crop, operation: .copy, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try render(size).write(to: iconset.appendingPathComponent("icon_\(size)x\(size).png"))
    // Sem 1024 px: dobraria o tamanho do app e só serve para prévias enormes.
    if size < 512 { try render(size * 2).write(to: iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png")) }
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", args[2]]
try iconutil.run()
iconutil.waitUntilExit()
precondition(iconutil.terminationStatus == 0, "iconutil falhou")
