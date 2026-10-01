//  beads-mac — a native macOS app for managing beads issues.
//  Copyright (C) 2026 Syed Tayyab Ul Mazhar
//
//  This program is free software: you can redistribute it and/or modify it under
//  the terms of the GNU General Public License as published by the Free Software
//  Foundation, either version 3 of the License, or (at your option) any later
//  version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE
//  file, or <https://www.gnu.org/licenses/>, for details.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/*
 Draws the Beads app icon from scratch: a thread of beads branching into two strands,
 echoing the dependency graph the app renders. No external artwork is used.
 */

let side: CGFloat = 1024
let inset: CGFloat = 100
let plate = CGRect(x: inset, y: inset, width: side - inset * 2, height: side - inset * 2)
let cornerRadius = plate.width * 0.2237

func rgb(_ r: Int, _ g: Int, _ b: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: a)
}

/* Each bead keeps its own hue by shading towards a darker version of itself. */
func shaded(_ colour: CGColor, by factor: CGFloat) -> CGColor {
    let c = colour.components ?? [0, 0, 0, 1]
    return CGColor(red: c[0] * factor, green: c[1] * factor, blue: c[2] * factor, alpha: 1)
}

let space = CGColorSpaceCreateDeviceRGB()
guard let context = CGContext(
    data: nil, width: Int(side), height: Int(side), bitsPerComponent: 8, bytesPerRow: 0,
    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
else { fatalError("could not create bitmap context") }

context.setAllowsAntialiasing(true)
context.interpolationQuality = .high

let plateShape = CGPath(roundedRect: plate, cornerWidth: cornerRadius,
                        cornerHeight: cornerRadius, transform: nil)

context.saveGState()
context.addPath(plateShape)
context.clip()
let backdrop = CGGradient(colorsSpace: space,
                          colors: [rgb(46, 36, 148), rgb(104, 46, 198),
                                   rgb(176, 52, 190), rgb(224, 74, 142)] as CFArray,
                          locations: [0, 0.38, 0.72, 1])!
context.drawLinearGradient(backdrop, start: CGPoint(x: plate.minX, y: plate.maxY),
                           end: CGPoint(x: plate.maxX, y: plate.minY), options: [])

let sheen = CGGradient(colorsSpace: space,
                       colors: [rgb(255, 255, 255, 0.22), rgb(255, 255, 255, 0)] as CFArray,
                       locations: [0, 1])!
context.drawRadialGradient(sheen, startCenter: CGPoint(x: plate.midX - 90, y: plate.maxY - 60),
                           startRadius: 0, endCenter: CGPoint(x: plate.midX - 90, y: plate.maxY - 60),
                           endRadius: plate.width * 0.78, options: [])
context.restoreGState()

/* The thread: one trunk that forks, the shape of a blocked issue with two blockers. */
func thread(_ build: (CGMutablePath) -> Void) -> CGPath {
    let path = CGMutablePath()
    build(path)
    return path
}

let strand = thread { p in
    p.move(to: CGPoint(x: 240, y: 250))
    p.addCurve(to: CGPoint(x: 512, y: 512),
               control1: CGPoint(x: 408, y: 292), control2: CGPoint(x: 366, y: 452))
    p.addCurve(to: CGPoint(x: 790, y: 782),
               control1: CGPoint(x: 664, y: 576), control2: CGPoint(x: 614, y: 734))
}
let fork = thread { p in
    p.move(to: CGPoint(x: 512, y: 512))
    p.addCurve(to: CGPoint(x: 812, y: 396),
               control1: CGPoint(x: 648, y: 516), control2: CGPoint(x: 716, y: 452))
}

context.setLineCap(.round)
for (path, width, alpha) in [(strand, 32.0, 0.95), (fork, 24.0, 0.78)] {
    context.setStrokeColor(rgb(255, 255, 255, CGFloat(alpha)))
    context.setLineWidth(CGFloat(width))
    context.addPath(path)
    context.strokePath()
}

/* Each bead is a ring so the strand reads as passing through it. */
func bead(at centre: CGPoint, radius: CGFloat, ringWidth: CGFloat, tint: CGColor) {
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 26,
                      color: rgb(40, 10, 70, 0.45))
    context.setFillColor(rgb(255, 255, 255))
    context.fillEllipse(in: CGRect(x: centre.x - radius, y: centre.y - radius,
                                   width: radius * 2, height: radius * 2))
    context.restoreGState()

    let innerRadius = radius - ringWidth
    context.saveGState()
    context.addEllipse(in: CGRect(x: centre.x - innerRadius, y: centre.y - innerRadius,
                                  width: innerRadius * 2, height: innerRadius * 2))
    context.clip()
    let core = CGGradient(colorsSpace: space,
                          colors: [tint, shaded(tint, by: 0.52)] as CFArray,
                          locations: [0, 1])!
    context.drawLinearGradient(core,
                               start: CGPoint(x: centre.x - innerRadius, y: centre.y + innerRadius),
                               end: CGPoint(x: centre.x + innerRadius, y: centre.y - innerRadius),
                               options: [])
    context.restoreGState()
}

bead(at: CGPoint(x: 240, y: 250), radius: 58, ringWidth: 19, tint: rgb(255, 138, 190))
bead(at: CGPoint(x: 368, y: 388), radius: 46, ringWidth: 16, tint: rgb(255, 196, 146))
bead(at: CGPoint(x: 512, y: 512), radius: 100, ringWidth: 30, tint: rgb(126, 200, 255))
bead(at: CGPoint(x: 656, y: 652), radius: 52, ringWidth: 17, tint: rgb(168, 146, 255))
bead(at: CGPoint(x: 790, y: 782), radius: 64, ringWidth: 21, tint: rgb(134, 238, 216))
bead(at: CGPoint(x: 812, y: 396), radius: 56, ringWidth: 18, tint: rgb(126, 236, 214))

context.saveGState()
context.addPath(plateShape)
context.setStrokeColor(rgb(255, 255, 255, 0.28))
context.setLineWidth(5)
context.strokePath()
context.restoreGState()

guard let image = context.makeImage() else { fatalError("could not render image") }
let output = URL(fileURLWithPath: CommandLine.arguments.count > 1
    ? CommandLine.arguments[1] : "icon-1024.png")
guard let destination = CGImageDestinationCreateWithURL(
    output as CFURL, UTType.png.identifier as CFString, 1, nil)
else { fatalError("could not create \(output.path)") }
CGImageDestinationAddImage(destination, image, nil)
CGImageDestinationFinalize(destination)
print("wrote \(output.path)")
