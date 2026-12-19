import CoreGraphics
import Foundation
import ImageIO
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import Pull_State

/// The crop step's photo maths (`PSPhotoCrop`): preparing a photo once for
/// the crop screen (downsampled, upright), the square to cut, and the stored
/// JPEG. Images are generated here; no photo library is involved.
struct PhotoCropTests {
    // MARK: - Generated images

    /// An opaque `width` × `height` bitmap: blue, with a red block in the
    /// top-left corner (in its own pixel order) to tell orientation by.
    private func bitmap(_ width: Int, _ height: Int) throws -> CGImage {
        let ctx = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // CGContext's origin is bottom-left, so this is the image's top-left.
        ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: height - height / 4, width: width / 4, height: height / 4))
        return try #require(ctx.makeImage())
    }

    /// `image` as JPEG bytes carrying an EXIF orientation tag.
    private func jpeg(_ image: CGImage, orientation: CGImagePropertyOrientation) throws -> Data {
        let data = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, image, [kCGImagePropertyOrientation: orientation.rawValue] as CFDictionary)
        #expect(CGImageDestinationFinalize(dest))
        return data as Data
    }

    /// The colour at (`x`, `y`) from the top-left, as (red, blue) 0–255.
    private func color(of image: CGImage, x: Int, y: Int) throws -> (red: Int, blue: Int) {
        var pixel = [UInt8](repeating: 0, count: 4)
        let ctx = try #require(CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        ctx.draw(image, in: CGRect(x: -x, y: y - image.height + 1, width: image.width, height: image.height))
        return (Int(pixel[0]), Int(pixel[2]))
    }

    // MARK: - Preparing the photo

    @Test func pickedBytesAreDownsampledOnceAndTurnedUpright() throws {
        // Stored 6000 × 4000 with "rotate 90° clockwise to display": a
        // portrait photo, as most iPhone portraits are stored.
        let bytes = try jpeg(try bitmap(6000, 4000), orientation: .right)
        let image = try #require(PSPhotoCrop.sourceImage(from: bytes))
        let cg = try #require(image.cgImage)
        #expect(image.imageOrientation == .up)
        #expect(image.scale == 1)
        #expect(cg.height == Int(PSPhotoCrop.maxSourceEdge))
        #expect(cg.width < cg.height)
        // The stored top-left (red) shows at the top-right once upright.
        #expect(try color(of: cg, x: cg.width - 10, y: 10).red > 200)
        #expect(try color(of: cg, x: 10, y: 10).blue > 200)
    }

    @Test func aSmallPhotoIsNotEnlarged() throws {
        let bytes = try jpeg(try bitmap(800, 600), orientation: .up)
        let cg = try #require(PSPhotoCrop.sourceImage(from: bytes)?.cgImage)
        #expect(cg.width == 800)
        #expect(cg.height == 600)
        // Already upright: the red block stays top-left (this also checks
        // the colour probe the orientation tests rely on).
        #expect(try color(of: cg, x: 10, y: 10).red > 200)
        #expect(try color(of: cg, x: cg.width - 10, y: 10).blue > 200)
        #expect(try color(of: cg, x: 10, y: cg.height - 10).blue > 200)
    }

    @Test func bytesThatAreNotAnImageGiveNothing() {
        #expect(PSPhotoCrop.sourceImage(from: Data("not a photo".utf8)) == nil)
        #expect(PSPhotoCrop.sourceImage(from: Data()) == nil)
    }

    @Test func aCameraImageIsDrawnUprightAndCapped() throws {
        let captured = UIImage(cgImage: try bitmap(6000, 4000), scale: 1, orientation: .right)
        let image = try #require(PSPhotoCrop.sourceImage(from: captured))
        let cg = try #require(image.cgImage)
        #expect(image.imageOrientation == .up)
        #expect(image.scale == 1)
        #expect(cg.width == 2731)
        #expect(cg.height == 4096)
        #expect(try color(of: cg, x: cg.width - 10, y: 10).red > 200)
    }

    // MARK: - The crop square

    /// A 4032 × 3024 landscape photo under a 300 pt outline: at scale 1 its
    /// height fills the outline, so it is drawn 400 × 300 pt.
    private let photo = CGSize(width: 4032, height: 3024)
    private let base = CGSize(width: 400, height: 300)

    @Test func centredAtScaleOneTheShortEdgeIsTheSide() throws {
        let r = try #require(PSPhotoCrop.cropRect(imagePixels: photo, base: base, scale: 1, offset: .zero, cropSide: 300))
        #expect(r == CGRect(x: 504, y: 0, width: 3024, height: 3024))
    }

    @Test func zoomingInCutsASmallerSquareAroundTheCentre() throws {
        let r = try #require(PSPhotoCrop.cropRect(imagePixels: photo, base: base, scale: 2, offset: .zero, cropSide: 300))
        #expect(r == CGRect(x: 1260, y: 756, width: 1512, height: 1512))
    }

    @Test func draggingRightShowsTheLeftEdgeAndNeverLeavesTheImage() throws {
        // The view allows 50 pt of slack; more is clamped to the edge.
        for drag in [50.0, 80.0] {
            let r = try #require(PSPhotoCrop.cropRect(
                imagePixels: photo, base: base, scale: 1, offset: CGSize(width: drag, height: 0), cropSide: 300))
            #expect(r.minX == 0)
            #expect(r.maxX <= photo.width)
        }
        let left = try #require(PSPhotoCrop.cropRect(
            imagePixels: photo, base: base, scale: 1, offset: CGSize(width: -80, height: 0), cropSide: 300))
        #expect(left.maxX == photo.width)
    }

    @Test(arguments: [1.0, 1.37, 2.9, 6.0])
    func theSquareIsWholePixelsAndExactlySquare(scale: Double) throws {
        // Odd sizes, so the point-to-pixel factor isn't a whole number.
        let odd = CGSize(width: 3001, height: 1999)
        let drawn = CGSize(width: 300 * 3001 / 1999, height: 300)
        let r = try #require(PSPhotoCrop.cropRect(
            imagePixels: odd, base: drawn, scale: scale, offset: CGSize(width: 13.3, height: -7.7), cropSide: 300))
        #expect(r.width == r.height)
        #expect(r == r.integral)
        #expect(r.minX >= 0 && r.minY >= 0)
        #expect(r.maxX <= odd.width && r.maxY <= odd.height)
    }

    @Test func emptyGeometryGivesNoSquare() {
        #expect(PSPhotoCrop.cropRect(imagePixels: .zero, base: base, scale: 1, offset: .zero, cropSide: 300) == nil)
        #expect(PSPhotoCrop.cropRect(imagePixels: photo, base: .zero, scale: 1, offset: .zero, cropSide: 300) == nil)
    }

    // MARK: - The stored JPEG

    @Test func aLargeCropIsStoredAt1200PixelsSquare() throws {
        let source = try bitmap(4032, 3024)
        let data = try #require(PSPhotoCrop.jpeg(from: source, cropping: CGRect(x: 504, y: 0, width: 3024, height: 3024)))
        let stored = try #require(UIImage(data: data)?.cgImage)
        #expect(stored.width == 1200)
        #expect(stored.height == 1200)
    }

    @Test func aSmallCropKeepsItsSize() throws {
        let source = try bitmap(4032, 3024)
        let data = try #require(PSPhotoCrop.jpeg(from: source, cropping: CGRect(x: 100, y: 100, width: 700, height: 700)))
        let stored = try #require(UIImage(data: data)?.cgImage)
        #expect(stored.width == 700)
        #expect(stored.height == 700)
    }

    /// The whole path, as the app runs it: bytes → upright source → square →
    /// JPEG, which then decodes as a square no bigger than 1200 px.
    @Test func endToEndAPortraitPhotoBecomesASquareJPEG() throws {
        let bytes = try jpeg(try bitmap(4000, 3000), orientation: .right)
        let image = try #require(PSPhotoCrop.sourceImage(from: bytes))
        let cg = try #require(image.cgImage)
        let drawn = CGSize(width: 300, height: 300 * image.size.height / image.size.width)
        let rect = try #require(PSPhotoCrop.cropRect(
            imagePixels: CGSize(width: cg.width, height: cg.height), base: drawn, scale: 1.5,
            offset: CGSize(width: 20, height: -40), cropSide: 300))
        let data = try #require(PSPhotoCrop.jpeg(from: cg, cropping: rect))
        let stored = try #require(UIImage(data: data)?.cgImage)
        #expect(stored.width == stored.height)
        #expect(stored.width <= 1200)
    }
}
