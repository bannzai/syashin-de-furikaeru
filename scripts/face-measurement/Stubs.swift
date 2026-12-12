import CoreGraphics
import Foundation

/// 測定のコマンドでは写真ライブラリを使わないため、アプリの PhotoLibraryReading.swift (Photos と PCC の処理を含む) の代わりに置く、写真を読まない版。
/// PhotoContentScan.swift の写真ライブラリから読む処理がこの名前を参照するためだけにあり、測定では呼ばない
nonisolated func loadPhotoImage(localIdentifier: String, longEdgePixels: Int) async throws -> CGImage {
    throw CocoaError(.featureUnsupported)
}
