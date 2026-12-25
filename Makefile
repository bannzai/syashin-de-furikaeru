XCODEPROJ := SyashinDeFurikaeru.xcodeproj
SCHEME := SyashinDeFurikaeru
CONFIGURATION := Debug
DERIVED_DATA := tmp/DerivedData
APP := $(DERIVED_DATA)/Build/Products/$(CONFIGURATION)-iphonesimulator/SyashinDeFurikaeru.app
IOS_APP := $(DERIVED_DATA)/Build/Products/$(CONFIGURATION)-iphoneos/SyashinDeFurikaeru.app
BUNDLE_ID := com.bannzai.syashin-de-furikaeru
SIMULATOR_UDID ?= $(shell SCRIPT_QUIET=1 sim-boot | sed -n 's/^DEVICE_UDID=//p' | tail -n 1)
DESTINATION ?= platform=iOS Simulator,id=$(SIMULATOR_UDID)
# 実機ビルドの署名に使う Team ID。public リポジトリのため project.pbxproj に書かず、fastlane と同じ環境変数から渡す
DEVELOPMENT_TEAM ?= $(FASTLANE_TEAM_ID)

.PHONY: build-ios build-ios-device device install-device ios test clean

# Simulator 向けビルド。generic destination なら simulator の起動なしでビルドできる
build-ios:
	xcodebuild -project $(XCODEPROJ) -scheme $(SCHEME) -configuration $(CONFIGURATION) -derivedDataPath $(DERIVED_DATA) -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build

# 実機向けの SDK でのビルドだけを、署名なしで行う (実機には入れられない)。配布と同じ構成のコンパイルを確かめる時は CONFIGURATION=Release を付ける
build-ios-device:
	xcodebuild -project $(XCODEPROJ) -scheme $(SCHEME) -configuration $(CONFIGURATION) -derivedDataPath $(DERIVED_DATA) -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build

# 実機向けビルド。code signing が必要なため、provisioning profile の自動生成とこの Mac へのデバイス登録を CLI から行えるようにする
device:
	@[ -n "$(DEVELOPMENT_TEAM)" ] || { echo "Error: DEVELOPMENT_TEAM が空です (FASTLANE_TEAM_ID を export するか DEVELOPMENT_TEAM=<Team ID> で指定してください)" >&2; exit 1; }
	xcodebuild -project $(XCODEPROJ) -scheme $(SCHEME) -configuration $(CONFIGURATION) -derivedDataPath $(DERIVED_DATA) -destination 'generic/platform=iOS' -allowProvisioningUpdates -allowProvisioningDeviceRegistration DEVELOPMENT_TEAM=$(DEVELOPMENT_TEAM) build

# 実機ビルドを実機にインストールする。インストール先の解決順: DEVICE 変数 (名前 / UDID) > 環境変数 IOS_DEVICE_UDID > devicectl の JSON から実機を自動解決 (決め方は scripts/resolve-physical-device.sh)
install-device: device
	@set -e; \
	mkdir -p tmp; \
	device="$(DEVICE)"; \
	[ -n "$$device" ] || device="$(IOS_DEVICE_UDID)"; \
	if [ -z "$$device" ]; then \
		xcrun devicectl list devices --json-output tmp/devices.json > /dev/null; \
		device=$$(bash scripts/resolve-physical-device.sh tmp/devices.json) || { code=$$?; [ "$$code" -eq 1 ] || exit "$$code"; }; \
	fi; \
	[ -n "$$device" ] || { echo "Error: 実機が見つかりません (IOS_DEVICE_UDID を export するか DEVICE=<名前|UDID> で指定してください)" >&2; exit 1; }; \
	xcrun devicectl device install app --device "$$device" "$(IOS_APP)"; \
	xcrun devicectl device process launch --device "$$device" $(BUNDLE_ID)

# Simulator 向けビルドを sim-boot で起動したプロジェクト固有 simulator にインストールして起動する
ios: build-ios
	@set -e; \
	simulator_udid="$(SIMULATOR_UDID)"; \
	[ -n "$$simulator_udid" ] || { echo "Error: sim-boot で Simulator を解決できません (sim-boot が PATH にあるか確認するか、SIMULATOR_UDID=<UDID> を指定してください)" >&2; exit 1; }; \
	xcrun simctl install "$$simulator_udid" $(APP); \
	xcrun simctl launch "$$simulator_udid" $(BUNDLE_ID)

# CI (.github/workflows/ci-test.yml) と同じ引数でテストする
# -testLanguage en -testRegion US: 英語の原文と比べるテスト (RecapUnavailableTextsTests) があり、simulator の言語 (言語が ja-JP の Mac で作った simulator は ja-JP だった。2026-12-19 に実測) に依らず英語で流すため
# -skip-testing:SyashinDeFurikaeruTests/AppScreenSnapshotTests: 基準画像は CI の snapshot-testing.yml の simulator で撮ったもので、ほかの機種・OS では描画が違って落ちるため
test:
	@set -e; \
	destination="$(DESTINATION)"; \
	[ -n "$$destination" ] && [ "$$destination" != "platform=iOS Simulator,id=" ] || { echo "Error: sim-boot で Simulator を解決できません (DESTINATION='<destination>' または SIMULATOR_UDID=<UDID> を指定してください)" >&2; exit 1; }; \
	xcodebuild test -project $(XCODEPROJ) -scheme $(SCHEME) -derivedDataPath $(DERIVED_DATA) -destination "$$destination" -testLanguage en -testRegion US -skip-testing:SyashinDeFurikaeruTests/AppScreenSnapshotTests CODE_SIGNING_ALLOWED=NO

clean:
	rm -rf $(DERIVED_DATA)

# 引数なしの make で ios を実行する (Simulator に入れて起動し、動作確認するための入口)
.DEFAULT_GOAL := ios

# build-ios・build-ios-device・test は同じ DerivedData を使うため、-j 指定でも並列に起動させない
.NOTPARALLEL:
