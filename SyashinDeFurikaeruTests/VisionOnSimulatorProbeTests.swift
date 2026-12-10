import CoreGraphics
import Foundation
import ImageIO
import Testing
import Vision

@testable import SyashinDeFurikaeru

/// 写りの点 (CalculateImageAestheticsScoresRequest) と似ている度合い (GenerateImageFeaturePrintRequest) が、CI の simulator で結果を返すかを確かめる。
/// 同梱の見本の写真に掛けて、点・数値の要素数・秒数と、写真どうしの近さ (Vision の distance(to:) と featurePrintDistance) を出力する (CI のログで読む)。
/// 似た写真の近さの見当には、同じ写真を長辺 256 に縮めたものと、真ん中の 8 割を切り抜いたものとの近さを使う
struct VisionOnSimulatorProbeTests {
    @Test func printsAestheticsAndFeaturePrints() async throws {
        let urls = samplePhotoURLs()
        try #require(!urls.isEmpty)
        var prints: [(name: String, observation: FeaturePrintObservation)] = []
        let clock = ContinuousClock()
        for url in urls {
            let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            let image = try #require(thumbnail(source: source, maxPixelSize: 512))
            let start = clock.now
            do {
                let aesthetics = try await CalculateImageAestheticsScoresRequest().perform(on: image)
                let aestheticsSeconds = (clock.now - start) / .seconds(1)
                let printStart = clock.now
                let featurePrint = try await GenerateImageFeaturePrintRequest().perform(on: image)
                print(
                    "VISION_PROBE \(url.lastPathComponent) overall=\(aesthetics.overallScore) utility=\(aesthetics.isUtility) aestheticsSeconds=\(aestheticsSeconds) elements=\(featurePrint.elementCount) type=\(featurePrint.elementType) printSeconds=\((clock.now - printStart) / .seconds(1))"
                )
                let small = try await GenerateImageFeaturePrintRequest().perform(on: try #require(thumbnail(source: source, maxPixelSize: 256)))
                let cropped = try await GenerateImageFeaturePrintRequest().perform(
                    on: try #require(image.cropping(to: CGRect(x: image.width / 10, y: image.height / 10, width: image.width * 8 / 10, height: image.height * 8 / 10)))
                )
                print(
                    "VISION_PROBE_NEAR \(url.lastPathComponent) small=\(try featurePrint.distance(to: small)) cropped=\(try featurePrint.distance(to: cropped)) ownSmall=\(featurePrintDistance(first: values(observation: featurePrint), second: values(observation: small))) ownCropped=\(featurePrintDistance(first: values(observation: featurePrint), second: values(observation: cropped)))"
                )
                prints.append((url.lastPathComponent, featurePrint))
            } catch {
                print("VISION_PROBE \(url.lastPathComponent) error=\(error)")
            }
        }
        for (index, entry) in prints.enumerated() {
            let others = prints.enumerated().filter { $0.offset != index }.map(\.element.observation)
            let visionDistances = try others.map { try entry.observation.distance(to: $0) }
            let ownDistances = others.map { featurePrintDistance(first: values(observation: entry.observation), second: values(observation: $0)) }
            print(
                "VISION_PROBE_DISTANCE \(entry.name) visionMin=\(visionDistances.min() ?? -1) visionMax=\(visionDistances.max() ?? -1) ownMin=\(ownDistances.min() ?? -1) ownMax=\(ownDistances.max() ?? -1)"
            )
        }
    }

    /// source の画像を、長辺が maxPixelSize を超えないよう縮めて返す
    private func thumbnail(source: CGImageSource, maxPixelSize: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(
            source,
            0,
            [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: maxPixelSize] as CFDictionary
        )
    }

    /// observation の数値の並び
    private func values(observation: FeaturePrintObservation) -> [Float] {
        featurePrintValues(data: observation.data, elementType: observation.elementType)
    }
}
