import Cocoa

// 把方形 Logo 裁成 macOS 风格的圆角方块（squircle 近似），输出透明背景 PNG
// 用法: squircle <in.png> <out.png> <size>
let args = CommandLine.arguments
guard args.count == 4, let sizeD = Double(args[3]), let src = NSImage(contentsOfFile: args[1]) else {
    FileHandle.standardError.write(Data("usage: squircle in.png out.png size\n".utf8))
    exit(1)
}
let s = CGFloat(sizeD)
guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(s), pixelsHigh: Int(s),
                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
      let ctx = NSGraphicsContext(bitmapImageRep: rep) else { exit(2) }
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = ctx
ctx.imageInterpolation = .high
NSColor.clear.setFill()
NSRect(x: 0, y: 0, width: s, height: s).fill()
// 圆角半径略大于 Logo 自带的圆角，顺带切掉边缘的高光描边
let path = NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: s, height: s), xRadius: s * 0.235, yRadius: s * 0.235)
path.addClip()
src.draw(in: NSRect(x: 0, y: 0, width: s, height: s), from: NSRect(origin: .zero, size: src.size), operation: .sourceOver, fraction: 1)
NSGraphicsContext.restoreGraphicsState()
guard let png = rep.representation(using: .png, properties: [:]) else { exit(3) }
try! png.write(to: URL(fileURLWithPath: args[2]))
