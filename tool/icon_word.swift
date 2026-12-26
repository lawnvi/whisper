// Prints the word inside the app icon's ring as an SVG, its letters as
// outlines, for app_icon/AppIcon.icon/Assets/word.svg. Run
// script/build_app_icon.py afterwards.
//
//   FONT=NotoSans-Regular.ttf swift tool/icon_word.swift 'wɪspə' > word.svg
//
// Noto Sans Regular (OFL, notofonts.github.io) has the phonetic letters. They
// are set by their ink, the same gap apart: their own spacing differs from the
// other letters'.
import CoreText
import Foundation

let word = Array(CommandLine.arguments[1].utf16)
let fontURL = URL(fileURLWithPath: ProcessInfo.processInfo.environment["FONT"]!) as CFURL
let descriptor = (CTFontManagerCreateFontDescriptorsFromURL(fontURL) as! [CTFontDescriptor])[0]

let center = 512.0
/// What the word is sized against: the clear middle of the glass.
let radius = 356.0
let xHeight = radius * 0.27
let gap = xHeight * 0.36
/// The middle of the x-height sits a little above the centre.
let baseline = center + xHeight / 2 - radius * 0.0094

let unit = CTFontCreateWithFontDescriptor(descriptor, 100, nil)
let font = CTFontCreateWithFontDescriptor(descriptor, xHeight / (CTFontGetXHeight(unit) / 100), nil)
var glyphs = [CGGlyph](repeating: 0, count: word.count)
guard CTFontGetGlyphsForCharacters(font, word, &glyphs, word.count) else {
  fatalError("The font lacks a letter of the word")
}
var boxes = [CGRect](repeating: .zero, count: glyphs.count)
CTFontGetBoundingRectsForGlyphs(font, .horizontal, glyphs, &boxes, glyphs.count)

var path = ""
var x = center - (boxes.reduce(0) { $0 + $1.width } + gap * Double(boxes.count - 1)) / 2
for (glyph, box) in zip(glyphs, boxes) {
  var place = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: x - box.minX, ty: baseline)
  x += box.width + gap
  CTFontCreatePathForGlyph(font, glyph, &place)!.applyWithBlock { element in
    let points = element.pointee.points
    func at(_ count: Int) -> String {
      (0..<count).map { String(format: "%.2f %.2f", points[$0].x, points[$0].y) }.joined(separator: " ")
    }
    switch element.pointee.type {
    case .moveToPoint: path += "M" + at(1)
    case .addLineToPoint: path += "L" + at(1)
    case .addQuadCurveToPoint: path += "Q" + at(2)
    case .addCurveToPoint: path += "C" + at(3)
    case .closeSubpath: path += "Z"
    @unknown default: break
    }
  }
}
print("""
  <svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
    <path d="\(path)"/>
  </svg>
  """)
