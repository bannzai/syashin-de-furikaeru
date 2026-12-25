# frozen_string_literal: true

require 'json'

# ストアの情報を上げる lane (fastlane/Fastfile の upload_store_info) のうち、deliver (upload_to_app_store) が扱わない
# App Store Connect の項目 (年齢制限の回答・コンテンツの権利の申告・価格・配信する国と地域) を、App Store Connect API で入れる。
# どの関数も、今の値を読んで、入れたい値と違う時だけ書く (同じ lane を何度実行しても同じ状態になる)。
# client は Spaceship::ConnectAPI の tunes_request_client (get / post / patch を持ち、応答の body を返す)。
module StoreInfo
  # 配信しない国と地域 (App Store Connect の territory の ID)。CHN は中国本土で、除く理由は documents/DIRECTION.md「決めたこと」2026-12-16
  EXCLUDED_TERRITORY_IDS = ['CHN'].freeze

  # コンテンツの権利の申告。同梱した書体・曲・地図の陸地の形 (assets/CREDITS.md) は第三者のもので、
  # どれも配布元のライセンスで使う権利がある
  CONTENT_RIGHTS_DECLARATION = 'USES_THIRD_PARTY_CONTENT'

  # project.pbxproj の文 (pbxproj) から MARKETING_VERSION を読む。値が 1 つに定まらない時は ArgumentError
  def self.marketing_version(pbxproj)
    versions = pbxproj.scan(/MARKETING_VERSION = ([^;]+);/).flatten.map(&:strip).uniq
    raise ArgumentError, "MARKETING_VERSION が 1 つに定まりません: #{versions.inspect}" unless versions.size == 1

    versions.first
  end

  # app (spaceship の App) に編集できる版が無ければ version の版を作り、編集できるアプリ情報 (年齢制限の回答などを持つ AppInfo) を返す。
  # 前の版が公開済みで次の版をまだ作っていないアプリには、編集できるアプリ情報も無い (2026-12-26 に 1.0.0 の公開後の 1.0.1 で実測)。
  # 版を作った直後はアプリ情報がまだ読めないことがあるため (deliver の fetch_edit_app_info も再試行する)、読めるまで wait_seconds の間隔で max_attempts 回まで読み、読めなければ RuntimeError
  # max_attempts 10・wait_seconds 6: 合わせて約 1 分待つ。必要な時間の実測は無い
  def self.ensure_edit_app_info(app:, version:, platform:, max_attempts: 10, wait_seconds: 6)
    app.ensure_version!(version, platform: platform)
    max_attempts.times do |attempt|
      sleep(wait_seconds) if attempt.positive?
      app_info = app.fetch_edit_app_info
      return app_info if app_info
    end
    raise "版 #{version} を用意しましたが、編集できるアプリ情報を App Store Connect から読めません"
  end

  # 年齢制限の回答 (age_rating_path の JSON。キーは App Store Connect API の ageRatingDeclarations の属性名) のうち、
  # 今の回答 (current の attributes) と違う項目だけを返す
  def self.age_rating_changes(age_rating_path:, current:)
    JSON.parse(File.read(age_rating_path)).reject { |key, value| current[key] == value }
  end

  # app_info_id の年齢制限の回答を age_rating_path の JSON にそろえる。変えた項目の名前を返す
  def self.apply_age_rating(client:, app_info_id:, age_rating_path:)
    declaration = client.get("v1/appInfos/#{app_info_id}/ageRatingDeclaration").body['data']
    changes = age_rating_changes(age_rating_path: age_rating_path, current: declaration['attributes'])
    unless changes.empty?
      client.patch("v1/ageRatingDeclarations/#{declaration['id']}", { data: { type: 'ageRatingDeclarations', id: declaration['id'], attributes: changes } })
    end
    changes.keys
  end

  # app_id のコンテンツの権利の申告を CONTENT_RIGHTS_DECLARATION にそろえる。変えた時 true
  def self.apply_content_rights(client:, app_id:)
    return false if client.get("v1/apps/#{app_id}", { 'fields[apps]' => 'contentRightsDeclaration' }).body.dig('data', 'attributes', 'contentRightsDeclaration') == CONTENT_RIGHTS_DECLARATION

    client.patch("v1/apps/#{app_id}", { data: { type: 'apps', id: app_id, attributes: { contentRightsDeclaration: CONTENT_RIGHTS_DECLARATION } } })
    true
  end

  # 価格の予定 (manualPrices の appPricePoint の customerPrice の一覧) が無料 (0.0 の 1 つだけ) か
  def self.free?(customer_prices)
    customer_prices == ['0.0']
  end

  # app_id の価格を、基準の国と地域 base_territory_id の無料にそろえる (owner の決定「無料で出す」。documents/DIRECTION.md「決めたこと」2026-12-05)。変えた時 true。
  # 価格の予定がまだ無いアプリでは、manualPrices の読み出しが 404 (Spaceship::UnexpectedResponse) になるため、無料でないものとして作る
  def self.apply_free_price(client:, app_id:, base_territory_id:)
    return false if free?(
      begin
        client.get("v1/appPriceSchedules/#{app_id}/manualPrices", { include: 'appPricePoint' }).body.fetch('included', []).map { |point| point.dig('attributes', 'customerPrice') }
      rescue Spaceship::UnexpectedResponse
        []
      end
    )

    client.post('v1/appPriceSchedules', {
                  data: {
                    type: 'appPriceSchedules',
                    relationships: {
                      app: { data: { type: 'apps', id: app_id } },
                      baseTerritory: { data: { type: 'territories', id: base_territory_id } },
                      manualPrices: { data: [{ type: 'appPrices', id: '${price}' }] }
                    }
                  },
                  included: [{
                    type: 'appPrices',
                    id: '${price}',
                    attributes: { startDate: nil },
                    relationships: {
                      appPricePoint: {
                        data: {
                          type: 'appPricePoints',
                          # limit 200: API の 1 ページの上限。無料の価格は価格の安い順の先頭に来る (2026-12-16 に USA で読んで確かめた)
                          id: (client.get("v1/apps/#{app_id}/appPricePoints", { 'filter[territory]' => base_territory_id, limit: 200 }).body['data']
                                     .find { |point| point.dig('attributes', 'customerPrice').to_f.zero? } ||
                               raise("#{base_territory_id} の無料の価格が App Store Connect にありません"))['id']
                        }
                      }
                    }
                  }]
                })
    true
  end

  # app_id の配信する国と地域を、EXCLUDED_TERRITORY_IDS を除く全部にする。作った時 true。
  # 作る時は、配信しない国と地域も available: false で並べる (並べないと API が拒む。2026-12-16 に実測)。
  # 配信の設定 (appAvailabilities) は 1 つのアプリに 1 度しか作れないため、既にある時は変えずに false を返す
  # (後から国と地域を変える時は App Store Connect の「価格および配信状況」で変える)
  def self.apply_availability(client:, app_id:)
    begin
      client.get("v1/apps/#{app_id}/appAvailabilityV2")
      return false
    rescue Spaceship::UnexpectedResponse
      # まだ無い (404)。下で作る
    end

    # limit 200: API の 1 ページの上限。国と地域は 175 (2026-12-16 に読んだ数) で 1 ページに収まる
    territory_ids = client.get('v1/territories', { limit: 200 }).body['data'].map { |territory| territory['id'] }
    references = territory_ids.each_index.map { |index| "${territory#{index}}" }
    client.post('v2/appAvailabilities', {
                  data: {
                    type: 'appAvailabilities',
                    attributes: { availableInNewTerritories: true },
                    relationships: {
                      app: { data: { type: 'apps', id: app_id } },
                      territoryAvailabilities: { data: references.map { |reference| { type: 'territoryAvailabilities', id: reference } } }
                    }
                  },
                  included: territory_ids.zip(references).map do |territory_id, reference|
                    {
                      type: 'territoryAvailabilities',
                      id: reference,
                      attributes: { available: !EXCLUDED_TERRITORY_IDS.include?(territory_id) },
                      relationships: { territory: { data: { type: 'territories', id: territory_id } } }
                    }
                  end
                })
    true
  end

  # 審査の担当者へのメモ (notes) を、版 (version) の審査の情報にそろえ、どうしたかを返す。
  # version は spaceship の AppStoreVersion (create_app_store_review_detail を持つ)。review_detail は今の審査の情報
  # (spaceship の AppStoreReviewDetail。notes と 4 つの連絡先 contact_first_name・contact_last_name・contact_phone・contact_email と update を持つ。まだ無い時は nil)。
  # 返すのは :create (審査の情報を作った)・:unchanged (同じメモが入っている)・:update (書き直した)・
  # :blocked_by_contact (連絡先が空のため書かなかった。審査の情報が既にあり連絡先が空の時、App Store Connect は連絡先の 4 項目を必須としてメモの更新を拒む。2026-12-16 に実測) のどれか
  def self.apply_review_notes(version:, review_detail:, notes:)
    if review_detail.nil?
      version.create_app_store_review_detail(attributes: { notes: notes })
      return :create
    end
    return :unchanged if review_detail.notes.to_s.strip == notes
    return :blocked_by_contact if [review_detail.contact_first_name, review_detail.contact_last_name, review_detail.contact_phone, review_detail.contact_email].any? { |value| value.to_s.strip.empty? }

    review_detail.update(attributes: { notes: notes })
    :update
  end
end
