// Square full-bleed icon PNG → 1024² PNG on Apple's macOS icon grid: an 824² rounded square centred on a
// transparent canvas (same approach as DockReminder).   swift tools/make-icon.swift in.png out.png
import AppKit

let args = CommandLine.arguments
let src = NSImage(contentsOfFile: args[1])!
let canvas = 1024, side: CGFloat = 824, inset = (CGFloat(canvas) - side) / 2
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: canvas, pixelsHigh: canvas, bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let rect = NSRect(x: inset, y: inset, width: side, height: side)
NSBezierPath(roundedRect: rect, xRadius: side * 0.225, yRadius: side * 0.225).addClip()
src.draw(in: rect)
NSGraphicsContext.current = nil
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))
