// Cuts the app-icon tile out of the generated artwork onto a transparent 1024×1024 canvas (macOS icon grid).
// Usage: swift scripts/make_icon.swift [--full-bleed] <source.jpg> <out.png> [<geometry.jpg>]
// <geometry.jpg> supplies the tile bounds when the source tile is too light to find (the white variant).
// --full-bleed fills the whole square with no mask, for Icon Composer layers that macOS masks itself.
// Exit: 0 on success, 1 when the source cannot be read or no tile is found, 2 on a usage error.
import AppKit
import CoreGraphics

let canvas = 1024
/// Apple's macOS template: an 824-point tile centred on the 1024 canvas with a ~22.5% corner radius.
let tileSize = 824
let cornerRadius = 185.4
/// Only pixels darker than this in every channel count as tile; the light drop shadow and background do not.
let tileThreshold: UInt8 = 170
/// Trims the tile's anti-aliased edge so no light rim survives inside the rounded mask.
let edgeTrim = 6

func fail(_ message: String, code: Int32) -> Never {
    FileHandle.standardError.write(Data("make_icon: \(message)\n".utf8))
    exit(code)
}

let fullBleed = CommandLine.arguments.contains("--full-bleed")
let arguments = CommandLine.arguments.filter { $0 != "--full-bleed" }
guard arguments.count == 3 || arguments.count == 4 else {
    fail("usage: swift scripts/make_icon.swift [--full-bleed] <source.jpg> <out.png> [<geometry.jpg>]", code: 2)
}

func load(_ path: String) -> CGImage {
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { fail("cannot read \(path) — check the path points to a JPEG or PNG", code: 1) }
    return image
}

let image = load(arguments[1])
let geometry = arguments.count == 4 ? load(arguments[3]) : image
guard geometry.width == image.width, geometry.height == image.height else {
    fail("geometry image is \(geometry.width)×\(geometry.height), source is \(image.width)×\(image.height) — they must match", code: 1)
}

let width = geometry.width
let height = geometry.height
var pixels = [UInt8](repeating: 0, count: width * height * 4)
guard let reader = CGContext(
    data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else { fail("cannot allocate a bitmap for \(width)×\(height)", code: 1) }
reader.draw(geometry, in: CGRect(x: 0, y: 0, width: width, height: height))

var minX = width, minY = height, maxX = -1, maxY = -1
for y in 0..<height {
    for x in 0..<width {
        let offset = (y * width + x) * 4
        if pixels[offset] < tileThreshold && pixels[offset + 1] < tileThreshold
            && pixels[offset + 2] < tileThreshold {
            minX = min(minX, x); maxX = max(maxX, x)
            minY = min(minY, y); maxY = max(maxY, y)
        }
    }
}
guard maxX > minX, maxY > minY else { fail("no tile found — the image looks blank", code: 1) }

// Bitmap rows run top-down here; CGImage cropping uses the same top-left origin.
let tileRect = CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    .insetBy(dx: CGFloat(edgeTrim), dy: CGFloat(edgeTrim))
guard let tile = image.cropping(to: tileRect) else { fail("cannot crop the tile", code: 1) }

guard let writer = CGContext(
    data: nil, width: canvas, height: canvas, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else { fail("cannot allocate the output canvas", code: 1) }
writer.interpolationQuality = .high
if fullBleed {
    // macOS's mask radius exceeds the source tile's, so the source's own corners fall outside the mask.
    writer.draw(tile, in: CGRect(x: 0, y: 0, width: canvas, height: canvas))
} else {
    let inset = Double(canvas - tileSize) / 2
    let target = CGRect(x: inset, y: inset, width: Double(tileSize), height: Double(tileSize))
    writer.addPath(CGPath(roundedRect: target, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil))
    writer.clip()
    writer.draw(tile, in: target)
}

guard let output = writer.makeImage(),
      let destination = CGImageDestinationCreateWithURL(
          URL(fileURLWithPath: arguments[2]) as CFURL, "public.png" as CFString, 1, nil)
else { fail("cannot create \(arguments[2]) — check the directory exists and is writable", code: 1) }
CGImageDestinationAddImage(destination, output, nil)
guard CGImageDestinationFinalize(destination) else { fail("cannot write \(arguments[2])", code: 1) }
