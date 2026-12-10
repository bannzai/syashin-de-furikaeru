import CoreGraphics
import Foundation
import ImageIO
import Testing
import Vision

@testable import SyashinDeFurikaeru

/// 写りの点 (CalculateImageAestheticsScoresRequest) と似ている度合い (GenerateImageFeaturePrintRequest) が、CI の simulator で結果を返すかを確かめる。
/// 同梱の見本の写真に掛けて、点・数値の要素数・秒数を出力する (CI のログで読む)
struct VisionOnSimulatorProbeTests {
    @Test func printsAestheticsAndFeaturePrints() async throws {
        let urls = samplePhotoURLs()
        try #require(!urls.isEmpty)
        var prints: [(String, FeaturePrintObservation)] = []
        for (url, maxPixelSize) in urls.map({ ($0, 512) }) + urls.prefix(3).map({ ($0, 256) }) {
            let image = try #require(
                CGImageSourceCreateWithURL(url as CFURL, nil).flatMap {
                    CGImageSourceCreateThumbnailAtIndex($0, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: maxPixelSize] as CFDictionary)
                }
            )
            let clock = ContinuousClock()
            let start = clock.now
            do {
                let aesthetics = try await CalculateImageAestheticsScoresRequest().perform(on: image)
                let aestheticsSeconds = (clock.now - start) / .seconds(1)
                let printStart = clock.now
                let featurePrint = try await GenerateImageFeaturePrintRequest().perform(on: image)
                let printSeconds = (clock.now - printStart) / .seconds(1)
                print("VISION_PROBE \(url.lastPathComponent) size=\(maxPixelSize) overall=\(aesthetics.overallScore) utility=\(aesthetics.isUtility) aestheticsSeconds=\(aestheticsSeconds) elements=\(featurePrint.elementCount) printSeconds=\(printSeconds)")
                if maxPixelSize == 512 { prints.append((url.lastPathComponent, featurePrint)) }
            } catch {
                print("VISION_PROBE \(url.lastPathComponent) error=\(error)")
            }
        }
        for (index, (name, featurePrint)) in prints.enumerated() {
            let distances = try prints.enumerated().filter { $0.offset != index }.map { try featurePrint.distance(to: $0.element.1) }
            print("VISION_PROBE_DISTANCE \(name) min=\(distances.min() ?? -1) max=\(distances.max() ?? -1) self=\(try featurePrint.distance(to: featurePrint))")
        }
    }
}
