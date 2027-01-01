import AppKit
import Foundation
import Testing
@testable import Kylmora

@Suite("Tab group appearance")
struct TabGroupAppearanceTests {
    @Test("Group accents follow the selected fill and reset to the space tint")
    @MainActor
    func groupAccent() {
        let group = TabGroup(name: "Test", tint: .blue)
        let original = group.displayTint.hexString
        group.appearance = TabGroupAppearance(fill: .solid, startColorHex: "#ff0000")
        #expect(group.displayTint.hexString == "#ff0000")
        group.appearance = TabGroupAppearance(fill: .gradient, startColorHex: "#00ff00", endColorHex: "#0000ff")
        #expect(group.displayTint.hexString == "#00ff00")
        group.appearance = .standard
        #expect(group.displayTint.hexString == original)
    }
    @Test("The default is standard, and only a fill or an edge makes it custom")
    func standard() {
        #expect(TabGroupAppearance.standard.isStandard)
        #expect(TabGroupAppearance().isStandard)
        #expect(!TabGroupAppearance(fill: .solid).isStandard)
        #expect(!TabGroupAppearance(elevation: .soft).isStandard)
        // A direction alone is not custom: it only matters once there is a
        // gradient to point.
        #expect(TabGroupAppearance(direction: .upRight).isStandard)
    }

    @Test("A standard fill has no gradient; a coloured one does")
    func gradientPresence() {
        let fallback = NSColor.gray
        #expect(TabGroupAppearance.standard.gradient(fallback: fallback) == nil)
        #expect(TabGroupAppearance(fill: .solid, startColorHex: "#ff0000").gradient(fallback: fallback) != nil)
        #expect(TabGroupAppearance(fill: .gradient, startColorHex: "#ff0000", endColorHex: "#00ff00")
            .gradient(fallback: fallback) != nil)
    }

    @Test("Colours resolve from hex, and fall back when unset")
    func colourResolution() {
        let fallback = NSColor(srgbRed: 0.1, green: 0.2, blue: 0.3, alpha: 1)
        let solid = TabGroupAppearance(fill: .solid, startColorHex: "#ff0000")
        #expect(solid.startColor(fallback: fallback).hexString == "#ff0000")
        // A solid fill's second stop is its own colour, so both stops are set.
        #expect(solid.endColor(fallback: fallback).hexString == "#ff0000")

        // A half-set gradient leans on the fallback for the missing stop.
        let half = TabGroupAppearance(fill: .gradient, startColorHex: nil, endColorHex: "#00ff00")
        #expect(half.startColor(fallback: fallback).hexString == fallback.hexString)
        #expect(half.endColor(fallback: fallback).hexString == "#00ff00")
    }

    @Test("Every direction has a distinct angle, top-to-bottom at 90 in the flipped view")
    func directionAngles() {
        #expect(TabGroupAppearance.Direction.down.angle == 90)
        #expect(TabGroupAppearance.Direction.up.angle == 270)
        #expect(TabGroupAppearance.Direction.right.angle == 0)
        #expect(TabGroupAppearance.Direction.left.angle == 180)
        let angles = TabGroupAppearance.Direction.allCases.map(\.angle)
        #expect(Set(angles).count == angles.count)
    }

    @Test("Elevation rims grow with the level, and flat has none")
    func elevationRims() throws {
        #expect(TabGroupAppearance.Elevation.none.rim == nil)
        let soft = try #require(TabGroupAppearance.Elevation.soft.rim)
        let bold = try #require(TabGroupAppearance.Elevation.bold.rim)
        #expect(bold.alpha > soft.alpha)
        #expect(bold.width >= soft.width)
    }

    @Test("Encoding is tolerant: unknown values and missing keys fall back")
    func tolerantDecoding() throws {
        // A full appearance round-trips byte for byte.
        let full = TabGroupAppearance(fill: .gradient, startColorHex: "#112233",
                                      endColorHex: "#445566", direction: .downRight, elevation: .bold)
        let data = try JSONEncoder().encode(full)
        #expect(try JSONDecoder().decode(TabGroupAppearance.self, from: data) == full)

        // A junk fill and direction land on the defaults rather than throwing.
        let junk = Data(#"{"fill":"spooky","direction":"sideways","elevation":"soft"}"#.utf8)
        let decoded = try JSONDecoder().decode(TabGroupAppearance.self, from: junk)
        #expect(decoded.fill == .standard)
        #expect(decoded.direction == .down)
        #expect(decoded.elevation == .soft)

        // An empty object is the standard appearance.
        #expect(try JSONDecoder().decode(TabGroupAppearance.self, from: Data("{}".utf8)).isStandard)
    }
}

@Suite("Folder plate geometry")
struct FolderPlateGeometryTests {
    @Test("One plate's rows share a height and stack their offsets from the top")
    func stackedOffsets() {
        // A header (38 = 32 header + 6 gap) and two 32-point child rows.
        let placed = FolderPlateGeometry.slices(rowHeights: [38, 32, 32], gap: 6)
        #expect(placed.count == 3)
        // The plate is header content (32) plus the two children: 96 tall.
        #expect(placed.allSatisfy { $0.plateHeight == 96 })
        // The header's plate starts a gap below its own top.
        #expect(placed[0].plateTop == 6)
        // The first child sits one header-content down from the plate top.
        #expect(placed[1].plateTop == -32)
        // The second another child-height further.
        #expect(placed[2].plateTop == -64)
    }

    @Test("A one-row plate is its header's content tall, anchored at the gap")
    func singleRow() {
        let placed = FolderPlateGeometry.slices(rowHeights: [38], gap: 6)
        #expect(placed.count == 1)
        #expect(placed.first?.plateTop == 6)
        #expect(placed.first?.plateHeight == 32)
    }

    @Test("A taller last row lengthens the plate rather than the rows above it")
    func tallerLastRowExtendsThePlate() {
        // The row that ends a plate carries the padding under its last pill, so
        // the card's bottom edge clears it: the plate is still the header's
        // content plus its children, with the extra height all at the end.
        let placed = FolderPlateGeometry.slices(rowHeights: [38, 32, 38], gap: 6)
        #expect(placed.allSatisfy { $0.plateHeight == 102 })
        // The rows above are unmoved; the last row starts where it always did.
        #expect(placed[1].plateTop == -32)
        #expect(placed[2].plateTop == -64)
    }

    @Test("No rows means no slices")
    func empty() {
        #expect(FolderPlateGeometry.slices(rowHeights: [], gap: 6).isEmpty)
    }

    @Test("A card leaves room under itself as well as over it")
    func gapBelowShortensThePlate() {
        // The last row is taller than the plate by the space under the card,
        // exactly as the header is taller than it by the space above.
        let withOut = FolderPlateGeometry.slices(rowHeights: [38, 32, 42], gap: 6)
        let withIn = FolderPlateGeometry.slices(rowHeights: [38, 32, 42], gap: 6, gapBelow: 10)
        #expect(withIn[0].plateHeight == withOut[0].plateHeight - 10)
        // Every row reports the same full height, so the fill stays one shape.
        #expect(Set(withIn.map(\.plateHeight)).count == 1)
        // And the rows above the last are unmoved: the space comes off the
        // bottom, not out of the middle.
        #expect(withIn[0].plateTop == withOut[0].plateTop)
        #expect(withIn[1].plateTop == withOut[1].plateTop)
        #expect(withIn[2].plateTop == withOut[2].plateTop)
    }

    @Test("A one-row card can carry both gaps at once")
    func singleRowCardTakesBothGaps() {
        let placed = FolderPlateGeometry.slices(rowHeights: [48], gap: 6, gapBelow: 10)
        #expect(placed.count == 1)
        #expect(placed[0].plateTop == 6)
        // Typed rather than written inline: an arithmetic literal inside
        // `#expect` is inferred independently of the value it is compared to.
        let expected: CGFloat = 48 - 6 - 10
        #expect(placed[0].plateHeight == expected)
    }
}

// The colour palette both panels show. It was four rows of near-duplicates --
// three reds, two yellows, three blues -- on a sheet that was already too tall.

@Suite("The solid colour palette")
@MainActor
struct SolidPaletteTests {
    @Test("It is two rows of six, the wheel included")
    func twoFullRows() {
        #expect(SolidPalette.colours.count + 1 == 12)
    }

    @Test("No colour is offered twice")
    func everySwatchIsItsOwn() {
        #expect(Set(SolidPalette.colours).count == SolidPalette.colours.count)
    }

    @Test("Every swatch is a colour the panel can draw")
    func everySwatchParses() {
        for hex in SolidPalette.colours {
            #expect(NSColor(hexString: hex) != nil, "\(hex)")
        }
    }

    @Test("No two swatches read as the same colour")
    func theyAreTellableApart() {
        // Measured the way an eye sees it, not the way a hex reads: two
        // colours a few degrees of hue apart can still be plainly different
        // (a pale sky beside a deep blue), and two with the same hue can be
        // the pair a user has to look at twice. CIE Lab distance answers the
        // question that matters -- 20 is comfortably past "which one was it?".
        func lab(_ hex: String) -> (CGFloat, CGFloat, CGFloat) {
            let colour = NSColor(hexString: hex)!.usingColorSpace(.sRGB)!
            func linear(_ c: CGFloat) -> CGFloat {
                c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            let r = linear(colour.redComponent)
            let g = linear(colour.greenComponent)
            let b = linear(colour.blueComponent)
            let x = (r * 0.4124 + g * 0.3576 + b * 0.1805) / 0.95047
            let y = r * 0.2126 + g * 0.7152 + b * 0.0722
            let z = (r * 0.0193 + g * 0.1192 + b * 0.9505) / 1.08883
            func f(_ t: CGFloat) -> CGFloat {
                t > 0.008856 ? pow(t, 1.0 / 3) : 7.787 * t + 16.0 / 116
            }
            return (116 * f(y) - 16, 500 * (f(x) - f(y)), 200 * (f(y) - f(z)))
        }

        let values = SolidPalette.colours.map(lab)
        for (i, a) in values.enumerated() {
            for b in values[(i + 1)...] {
                let distance = sqrt(
                    pow(a.0 - b.0, 2) + pow(a.1 - b.1, 2) + pow(a.2 - b.2, 2)
                )
                #expect(distance > 20)
            }
        }
    }
}
