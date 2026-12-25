import Photos
import Testing

@testable import SyashinDeFurikaeru

/// PCC の実測で候補の写真の識別子を返す処理 (candidatePhotoIdentifiers(usesSamplePhotos:candidateCount:requestAuthorization:loadRecapYearPhotoIdentifiers:)) のテスト
@MainActor struct CandidatePhotoIdentifiersTests {
    /// 写真へのアクセスが許可された時 (全部・一部) は、候補の枚数を上限にして振り返る年の写真の識別子を返す
    @Test(arguments: [PHAuthorizationStatus.authorized, .limited])
    func returnsRecapYearPhotosWhenAuthorized(status: PHAuthorizationStatus) async {
        var requestedLimits: [Int] = []
        #expect(
            await candidatePhotoIdentifiers(
                usesSamplePhotos: false,
                candidateCount: 3,
                requestAuthorization: { status },
                loadRecapYearPhotoIdentifiers: { limit in
                    requestedLimits.append(limit)
                    return ["new", "old"]
                }
            )
                == ["new", "old"]
        )
        #expect(requestedLimits == [3])
    }

    /// 写真へのアクセスが許可されなかった時 (拒否・機能制限・未決定) は、写真ライブラリを読まずに nil を返す
    @Test(arguments: [PHAuthorizationStatus.denied, .restricted, .notDetermined])
    func returnsNilWithoutReadingLibraryWhenNotAuthorized(status: PHAuthorizationStatus) async {
        var loadCount = 0
        #expect(
            await candidatePhotoIdentifiers(
                usesSamplePhotos: false,
                candidateCount: 3,
                requestAuthorization: { status },
                loadRecapYearPhotoIdentifiers: { _ in
                    loadCount += 1
                    return ["new"]
                }
            )
                == nil
        )
        #expect(loadCount == 0)
    }

    /// 見本の写真を使う時は、許可を求めず写真ライブラリも読まずに、見本の識別子を候補の枚数だけ返す
    @Test func returnsSampleIdentifiersWithoutAuthorizationForSamplePhotos() async {
        var authorizationCount = 0
        var loadCount = 0
        #expect(
            await candidatePhotoIdentifiers(
                usesSamplePhotos: true,
                candidateCount: 3,
                requestAuthorization: {
                    authorizationCount += 1
                    return .authorized
                },
                loadRecapYearPhotoIdentifiers: { _ in
                    loadCount += 1
                    return ["new"]
                }
            )
                == ["sample-1", "sample-2", "sample-3"]
        )
        #expect(authorizationCount == 0)
        #expect(loadCount == 0)
    }
}
