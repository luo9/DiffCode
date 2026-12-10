// Renders the app icon into an .iconset directory:  swift Scripts/make-icon.swift <out.iconset>
// With a second argument it also writes a preview sheet (every size on light and dark):
//   swift Scripts/make-icon.swift <out.iconset> <preview.png>
// For Windows, the same icon with its tile filling the canvas, as Windows icons do, as an .ico:
//   swift Scripts/make-icon.swift --windows windows/crates/app/res/DiffCode.ico
// The large images of an .icns that iconutil made, swapped for an .iconset's PNGs as they are (iconutil stores them as
// 32-bit PNGs, undoing any compression; see Scripts/build-app.sh):
//   swift Scripts/make-icon.swift --swap <icns> <in.iconset>
import AppKit

if CommandLine.arguments.count == 4 && CommandLine.arguments[1] == "--swap" {
    // An .icns is "icns" and its length, then for each image a four-letter type and its length (these 8 bytes
    // included). Only 128 px and up: the small ones iconutil keeps in formats of their own, which the system reads
    // there (a PNG in their place came out garbled in Finder at 16 pt), and they weigh almost nothing.
    let large = ["ic07": "128x128", "ic13": "128x128@2x", "ic08": "256x256", "ic14": "256x256@2x", "ic09": "512x512",
                 "ic10": "512x512@2x"]
    let icnsURL = URL(fileURLWithPath: CommandLine.arguments[2]), iconset = URL(fileURLWithPath: CommandLine.arguments[3])
    func be32(_ v: Int) -> Data { Data([UInt8((v >> 24) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8((v >> 8) & 0xFF), UInt8(v & 0xFF)]) }
    func readBE32(_ d: Data, _ at: Int) -> Int { d[at..<at + 4].reduce(0) { $0 << 8 | Int($1) } }
    let icns = try Data(contentsOf: icnsURL)
    guard icns.prefix(4) == Data("icns".utf8) else { fatalError("not an .icns: \(icnsURL.path)") }
    var body = Data(), at = 8
    while at + 8 <= icns.count {
        let type = String(decoding: icns[at..<at + 4], as: UTF8.self), length = readBE32(icns, at + 4)
        if let name = large[type] {
            let png = try Data(contentsOf: iconset.appendingPathComponent("icon_\(name).png"))
            body.append(Data(type.utf8)); body.append(be32(8 + png.count)); body.append(png)
        } else {
            body.append(icns[at..<at + length])
        }
        at += length
    }
    var out = Data("icns".utf8)
    out.append(be32(8 + body.count)); out.append(body)
    try out.write(to: icnsURL)
    exit(0)
}

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!

/// Windows icons fill their canvas; the Mac's sit on Apple's grid with room for a shadow.
let forWindows = CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--windows"

/// Draws the icon on a 1024-unit canvas (origin bottom-left).
///
/// Slim UI: a hunk of a unified diff on a white tile.
/// - Parameter small: below 64 px the glyph is drawn heavier so it survives the downscale.
func draw(_ ctx: CGContext, small: Bool) {
    // Apple's icon grid: an 824 pt rounded square centred on a 1024 pt canvas.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: body, cornerWidth: 186, cornerHeight: 186, transform: nil)

    if forWindows {
        // The whole drawing scaled up so the tile all but fills the canvas (a 2.5% margin), and no shadow.
        let k: CGFloat = 0.95 * 1024 / 824
        ctx.translateBy(x: 512, y: 512)
        ctx.scaleBy(x: k, y: k)
        ctx.translateBy(x: -512, y: -512)
    } else {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0x000000, 0.22)) // Slim UI: white tile
        ctx.addPath(shape)
        ctx.setFillColor(color(0xF2F3F6))
        ctx.fillPath()
        ctx.restoreGState()
    }

    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    let background = CGGradient(colorsSpace: space, colors: [color(0xFFFFFF), color(0xE9ECF1)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(background, start: CGPoint(x: 0, y: body.maxY), end: CGPoint(x: 0, y: body.minY), options: [])
    // Slim UI: a hunk of code, a removed line (−, red) and an added one (+, green) between unchanged ones.
    // Below 64 px, one unchanged line and heavier strokes, so it survives the downscale.
    let red: UInt32 = 0xE5484D, green: UInt32 = 0x16A34A, grey: UInt32 = 0x1F2937
    func rounded(_ r: CGRect, _ radius: CGFloat, _ fill: CGColor) {
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.setFillColor(fill)
        ctx.fillPath()
    }
    let rows: [(CGFloat, UInt32?)] = small ? [(0.6, nil), (0.92, red), (0.92, green)]
                                           : [(0.52, nil), (0.92, red), (0.8, green), (0.64, nil)]
    let x: CGFloat = small ? 222 : 234, width: CGFloat = 1024 - 2 * x
    let h: CGFloat = small ? 116 : 90, gap: CGFloat = small ? 160 : 134, sign: CGFloat = h
    var y = 512 + CGFloat(rows.count - 1) * gap / 2 - h / 2
    for (length, tint) in rows {
        let text = CGRect(x: x + sign + 30, y: y + h * 0.2, width: (width - sign - 30) * length, height: h * 0.6)
        if let tint {
            rounded(CGRect(x: x - 34, y: y - 20, width: width + 68, height: h + 40), 30, color(tint, 0.14))
            let size = h * 0.62, stroke: CGFloat = small ? 24 : 18, c = CGPoint(x: x + sign / 2, y: y + h / 2)
            rounded(CGRect(x: c.x - size / 2, y: c.y - stroke / 2, width: size, height: stroke), stroke / 2, color(tint))
            if tint == green {
                rounded(CGRect(x: c.x - stroke / 2, y: c.y - size / 2, width: stroke, height: size), stroke / 2, color(tint))
            }
            rounded(text, text.height / 2, color(tint))
        } else {
            rounded(text, text.height / 2, color(grey, 0.22))
        }
        y -= gap
    }
    ctx.restoreGState()

    ctx.addPath(CGPath(roundedRect: body.insetBy(dx: 1.5, dy: 1.5), cornerWidth: 184.5, cornerHeight: 184.5, transform: nil))
    ctx.setStrokeColor(color(0x000000, 0.08))
    ctx.setLineWidth(3)
    ctx.strokePath()
}

func image(_ pixels: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    draw(ctx, small: pixels < 64)
    return ctx.makeImage()!
}

func write(_ image: CGImage, to url: URL) throws {
    try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: url)
}

if forWindows {
    // An .ico of PNG images, one per size Windows asks for (taskbar, title bar, Explorer at every scale).
    let sizes = [16, 20, 24, 32, 40, 48, 64, 96, 128, 256]
    let images = sizes.map { NSBitmapImageRep(cgImage: image($0)).representation(using: .png, properties: [:])! }
    var ico = Data()
    func le16(_ v: Int) { ico.append(contentsOf: [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF)]) }
    func le32(_ v: Int) { le16(v & 0xFFFF); le16((v >> 16) & 0xFFFF) }
    le16(0); le16(1); le16(sizes.count)
    var offset = 6 + 16 * sizes.count
    for (size, png) in zip(sizes, images) {
        ico.append(UInt8(size >= 256 ? 0 : size)); ico.append(UInt8(size >= 256 ? 0 : size))
        ico.append(0); ico.append(0)
        le16(1); le16(32); le32(png.count); le32(offset)
        offset += png.count
    }
    images.forEach { ico.append($0) }
    try ico.write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
    exit(0)
}

guard (2...3).contains(CommandLine.arguments.count) else {
    FileHandle.standardError.write(Data("usage: make-icon.swift <out.iconset> [preview.png]\n".utf8))
    exit(2)
}
let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try write(image(size), to: out.appendingPathComponent("icon_\(size)x\(size).png"))
    try write(image(size * 2), to: out.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}

if CommandLine.arguments.count == 3 {
    // Every size twice, on a light and on a dark backdrop; small ones are magnified so they can be judged.
    let sizes = [512, 256, 128, 64, 32, 16]
    let cell = 560, width = cell * sizes.count, height = cell * 2
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    for (row, backdrop) in [UInt32(0x1B1C20), 0xECEDF1].enumerated() {
        ctx.setFillColor(color(backdrop))
        ctx.fill(CGRect(x: 0, y: row * cell, width: width, height: cell))
        for (column, size) in sizes.enumerated() {
            let shown = size >= 128 ? size : size * (size >= 64 ? 2 : 4)
            ctx.interpolationQuality = size >= 128 ? .high : .none
            ctx.draw(image(size), in: CGRect(x: column * cell + (cell - shown) / 2, y: row * cell + (cell - shown) / 2,
                                             width: shown, height: shown))
        }
    }
    try write(ctx.makeImage()!, to: URL(fileURLWithPath: CommandLine.arguments[2]))
}
