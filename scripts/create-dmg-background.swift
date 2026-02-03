#!/usr/bin/env swift

import Cocoa

let width = 660
let height = 400

// Create image
let image = NSImage(size: NSSize(width: width, height: height))
image.lockFocus()

// Background - light gray matching macOS Finder
let backgroundColor = NSColor(calibratedRed: 0.92, green: 0.92, blue: 0.93, alpha: 1.0)
backgroundColor.setFill()
NSRect(x: 0, y: 0, width: width, height: height).fill()

// Draw arrow ">" in the center
let arrowPath = NSBezierPath()
let centerX = CGFloat(width) / 2
let centerY = CGFloat(height) / 2 + 20 // Slightly above center to account for labels

let arrowSize: CGFloat = 40
let strokeWidth: CGFloat = 12

arrowPath.move(to: NSPoint(x: centerX - arrowSize/2, y: centerY + arrowSize/2))
arrowPath.line(to: NSPoint(x: centerX + arrowSize/2, y: centerY))
arrowPath.line(to: NSPoint(x: centerX - arrowSize/2, y: centerY - arrowSize/2))

NSColor(calibratedRed: 0.2, green: 0.2, blue: 0.2, alpha: 1.0).setStroke()
arrowPath.lineWidth = strokeWidth
arrowPath.lineCapStyle = .round
arrowPath.lineJoinStyle = .round
arrowPath.stroke()

image.unlockFocus()

// Save as PNG
guard let tiffData = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiffData),
      let pngData = bitmap.representation(using: .png, properties: [:]) else {
    print("Failed to create PNG")
    exit(1)
}

let outputPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "dmg-background.png"
let url = URL(fileURLWithPath: outputPath)

do {
    try pngData.write(to: url)
    print("Created: \(outputPath)")
} catch {
    print("Failed to write: \(error)")
    exit(1)
}
