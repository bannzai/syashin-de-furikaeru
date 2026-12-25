# frozen_string_literal: true

# fastlane/lib/store_info.rb のテスト。App Store Connect には接続せず、client を記録用の偽物に差し替える。
# 実行: ruby fastlane/test/store_info_test.rb

require 'json'
require 'minitest/autorun'
require 'ostruct'
require 'tmpdir'

# fastlane の無い環境 (CI の ubuntu) でも読めるよう、store_info.rb が rescue する例外だけを用意する
module Spaceship
  # spaceship が 2xx 以外の応答で投げる例外の代わり
  class UnexpectedResponse < StandardError; end
end

require_relative '../lib/store_info'

# client (tunes_request_client) の代わり。get の応答を path ごとに決め、post と patch を記録する
class FakeClient
  # posts: post の [path, body] の一覧。patches: patch の [path, body] の一覧
  attr_reader :posts, :patches

  # responses: get の path => body (Hash) か、投げる例外 (Exception)。post と patch の記録は空から始める
  def initialize(responses)
    @responses = responses
    @posts = []
    @patches = []
  end

  # path の応答を返す。responses に無い path は失敗にする
  def get(path, _params = {})
    response = @responses.fetch(path) { raise "想定していない GET: #{path}" }
    raise response if response.is_a?(Exception)

    OpenStruct.new(body: response)
  end

  # 記録して空の応答を返す
  def post(path, body)
    @posts << [path, body]
    OpenStruct.new(body: {})
  end

  # 記録して空の応答を返す
  def patch(path, body)
    @patches << [path, body]
    OpenStruct.new(body: {})
  end
end

# spaceship の AppStoreVersion の代わり。審査の情報を作った時の attributes を記録する
class FakeVersion
  # create_app_store_review_detail に渡された attributes (呼ばれた順)
  attr_reader :created_attributes

  # 記録を空にして作る
  def initialize
    @created_attributes = []
  end

  # 審査の情報を作る代わりに attributes を記録する
  def create_app_store_review_detail(attributes:)
    @created_attributes << attributes
  end
end

# spaceship の App の代わり。呼ばれた順を記録し、fetch_edit_app_info は渡した値を順に返す (尽きたら nil)
class FakeApp
  # calls: 呼ばれた操作の一覧 (ensure_version! は引数つき)
  attr_reader :calls

  # app_infos: fetch_edit_app_info が順に返す値
  def initialize(app_infos)
    @app_infos = app_infos
    @calls = []
  end

  # 版を用意したことを記録する
  def ensure_version!(version, platform:)
    @calls << [:ensure_version!, version, platform]
  end

  # 次のアプリ情報を返す
  def fetch_edit_app_info
    @calls << :fetch_edit_app_info
    @app_infos.shift
  end
end

# spaceship の AppStoreReviewDetail の代わり。メモと連絡先を持ち、書き直した時の attributes を記録する
class FakeReviewDetail < OpenStruct
  # update に渡された attributes (呼ばれた順)
  def updated_attributes
    self[:updated_attributes] ||= []
  end

  # 書き直す代わりに attributes を記録する
  def update(attributes:)
    updated_attributes << attributes
  end
end

# StoreInfo の各関数のテスト
class StoreInfoTest < Minitest::Test
  # MARKETING_VERSION が 1 つだけの時はその値を返す
  def test_marketing_version_reads_the_single_version
    assert_equal '1.0.0', StoreInfo.marketing_version("MARKETING_VERSION = 1.0.0;\nMARKETING_VERSION = 1.0.0;\n")
  end

  # MARKETING_VERSION が 2 つの値に分かれている時は ArgumentError
  def test_marketing_version_rejects_two_versions
    assert_raises(ArgumentError) { StoreInfo.marketing_version("MARKETING_VERSION = 1.0.0;\nMARKETING_VERSION = 1.1.0;\n") }
  end

  # MARKETING_VERSION が無い時は ArgumentError
  def test_marketing_version_rejects_missing_version
    assert_raises(ArgumentError) { StoreInfo.marketing_version('') }
  end

  # 年齢制限の回答は、今の回答と違う項目だけを送る
  def test_age_rating_patches_only_changed_answers
    with_age_rating_file('gambling' => false, 'violenceRealistic' => 'NONE') do |path|
      client = FakeClient.new('v1/appInfos/info/ageRatingDeclaration' => { 'data' => { 'id' => 'rating', 'attributes' => { 'gambling' => false, 'violenceRealistic' => nil } } })
      assert_equal ['violenceRealistic'], StoreInfo.apply_age_rating(client: client, app_info_id: 'info', age_rating_path: path)
      assert_equal [['v1/ageRatingDeclarations/rating', { data: { type: 'ageRatingDeclarations', id: 'rating', attributes: { 'violenceRealistic' => 'NONE' } } }]], client.patches
    end
  end

  # 年齢制限の回答が全部同じ時は送らない
  def test_age_rating_does_not_patch_when_answers_match
    with_age_rating_file('gambling' => false) do |path|
      client = FakeClient.new('v1/appInfos/info/ageRatingDeclaration' => { 'data' => { 'id' => 'rating', 'attributes' => { 'gambling' => false } } })
      assert_empty StoreInfo.apply_age_rating(client: client, app_info_id: 'info', age_rating_path: path)
      assert_empty client.patches
    end
  end

  # リポジトリの age_rating.json は、未回答でも通る 3 項目のほかを全部 nil でなく答えている
  def test_repository_age_rating_answers_every_question_except_optional_three
    answers = JSON.parse(File.read(File.expand_path('../age_rating.json', __dir__)))
    # App Store Connect が未回答でも提出を止めない 3 項目 (release-app skill の Phase 4)。答えると誤った申告になるため入れない
    refute_empty answers
    assert_empty answers.keys & %w[developerAgeRatingInfoUrl gracRatingClassificationNumber kidsAgeBand]
    assert(answers.values.none?(&:nil?))
  end

  # コンテンツの権利の申告が未設定の時は入れる
  def test_content_rights_patches_when_unset
    client = FakeClient.new('v1/apps/app' => { 'data' => { 'attributes' => { 'contentRightsDeclaration' => nil } } })
    assert StoreInfo.apply_content_rights(client: client, app_id: 'app')
    assert_equal [['v1/apps/app', { data: { type: 'apps', id: 'app', attributes: { contentRightsDeclaration: 'USES_THIRD_PARTY_CONTENT' } } }]], client.patches
  end

  # コンテンツの権利の申告が入っている時は送らない
  def test_content_rights_does_nothing_when_set
    client = FakeClient.new('v1/apps/app' => { 'data' => { 'attributes' => { 'contentRightsDeclaration' => 'USES_THIRD_PARTY_CONTENT' } } })
    refute StoreInfo.apply_content_rights(client: client, app_id: 'app')
    assert_empty client.patches
  end

  # 無料とみなすのは 0.0 の価格 1 つだけの時に限る
  def test_free_means_single_zero_price
    assert StoreInfo.free?(['0.0'])
    refute StoreInfo.free?([])
    refute StoreInfo.free?(['0.99'])
    refute StoreInfo.free?(['0.0', '0.99'])
  end

  # 既に無料の時は価格の予定を作らない
  def test_free_price_does_nothing_when_already_free
    client = FakeClient.new('v1/appPriceSchedules/app/manualPrices' => { 'included' => [{ 'attributes' => { 'customerPrice' => '0.0' } }] })
    refute StoreInfo.apply_free_price(client: client, app_id: 'app', base_territory_id: 'USA')
    assert_empty client.posts
  end

  # 価格の予定が無い (404) 時は、基準の国と地域の無料の価格で作る
  def test_free_price_creates_schedule_when_missing
    client = FakeClient.new(
      'v1/appPriceSchedules/app/manualPrices' => Spaceship::UnexpectedResponse.new('404'),
      'v1/apps/app/appPricePoints' => { 'data' => [{ 'id' => 'paid', 'attributes' => { 'customerPrice' => '0.99' } }, { 'id' => 'free', 'attributes' => { 'customerPrice' => '0.0' } }] }
    )
    assert StoreInfo.apply_free_price(client: client, app_id: 'app', base_territory_id: 'USA')
    path, body = client.posts.fetch(0)
    assert_equal 'v1/appPriceSchedules', path
    assert_equal 'USA', body.dig(:data, :relationships, :baseTerritory, :data, :id)
    assert_equal 'free', body.dig(:included, 0, :relationships, :appPricePoint, :data, :id)
  end

  # 無料の価格が見つからない時は失敗する
  def test_free_price_fails_without_free_price_point
    client = FakeClient.new(
      'v1/appPriceSchedules/app/manualPrices' => Spaceship::UnexpectedResponse.new('404'),
      'v1/apps/app/appPricePoints' => { 'data' => [{ 'id' => 'paid', 'attributes' => { 'customerPrice' => '0.99' } }] }
    )
    assert_raises(RuntimeError) { StoreInfo.apply_free_price(client: client, app_id: 'app', base_territory_id: 'USA') }
    assert_empty client.posts
  end

  # 配信の設定が既にある時は作らない
  def test_availability_does_nothing_when_already_set
    client = FakeClient.new('v1/apps/app/appAvailabilityV2' => { 'data' => { 'id' => 'app' } })
    refute StoreInfo.apply_availability(client: client, app_id: 'app')
    assert_empty client.posts
  end

  # 配信の設定を作る時は、全部の国と地域を並べ、中国本土だけを配信しない
  def test_availability_lists_every_territory_and_excludes_china
    client = FakeClient.new(
      'v1/apps/app/appAvailabilityV2' => Spaceship::UnexpectedResponse.new('404'),
      'v1/territories' => { 'data' => [{ 'id' => 'JPN' }, { 'id' => 'CHN' }, { 'id' => 'USA' }] }
    )
    assert StoreInfo.apply_availability(client: client, app_id: 'app')
    path, body = client.posts.fetch(0)
    assert_equal 'v2/appAvailabilities', path
    assert_equal({ 'JPN' => true, 'CHN' => false, 'USA' => true }, body[:included].to_h { |item| [item.dig(:relationships, :territory, :data, :id), item.dig(:attributes, :available)] })
    assert_equal body[:included].map { |item| item[:id] }, body.dig(:data, :relationships, :territoryAvailabilities, :data).map { |item| item[:id] }
  end

  # 審査の情報が無い時は、メモだけを入れて作る
  def test_review_notes_create_review_detail_when_missing
    version = FakeVersion.new
    assert_equal :create, StoreInfo.apply_review_notes(version: version, review_detail: nil, notes: 'notes')
    assert_equal [{ notes: 'notes' }], version.created_attributes
  end

  # 同じメモが入っている時は、連絡先が空でも書かない
  def test_review_notes_are_unchanged_when_same_even_without_contact
    detail = review_detail(notes: "notes\n", contact_phone: nil)
    assert_equal :unchanged, StoreInfo.apply_review_notes(version: FakeVersion.new, review_detail: detail, notes: 'notes')
    assert_empty detail.updated_attributes
  end

  # メモが違い連絡先が揃っている時は書き直す
  def test_review_notes_are_updated_when_different_with_contact
    detail = review_detail(notes: 'old')
    assert_equal :update, StoreInfo.apply_review_notes(version: FakeVersion.new, review_detail: detail, notes: 'notes')
    assert_equal [{ notes: 'notes' }], detail.updated_attributes
  end

  # メモが違い連絡先のどれかが空の時は書かない
  def test_review_notes_are_blocked_when_any_contact_is_empty
    %i[contact_first_name contact_last_name contact_phone contact_email].each do |key|
      detail = review_detail(notes: 'old', key => ' ')
      assert_equal :blocked_by_contact, StoreInfo.apply_review_notes(version: FakeVersion.new, review_detail: detail, notes: 'notes'), key
      assert_empty detail.updated_attributes, key
    end
  end

  # 公開済みの版しか無いアプリでは、版を作った後に、読めるようになったアプリ情報を返す
  def test_edit_app_info_ensures_version_before_reading_and_retries
    app = FakeApp.new([nil, 'app-info'])
    assert_equal 'app-info', StoreInfo.ensure_edit_app_info(app: app, version: '1.0.1', platform: 'IOS', max_attempts: 2, wait_seconds: 0)
    assert_equal [[:ensure_version!, '1.0.1', 'IOS'], :fetch_edit_app_info, :fetch_edit_app_info], app.calls
  end

  # 上限の回数まで読めない時は、続きの処理に nil を渡さずに止める
  def test_edit_app_info_fails_when_never_readable
    app = FakeApp.new([])
    assert_raises(RuntimeError) { StoreInfo.ensure_edit_app_info(app: app, version: '1.0.1', platform: 'IOS', max_attempts: 3, wait_seconds: 0) }
    assert_equal 3, app.calls.count(:fetch_edit_app_info)
  end

  private

  # 審査の情報の代わり。既定は 4 つの連絡先がすべて入っている
  def review_detail(notes:, **contact)
    FakeReviewDetail.new({ notes: notes, contact_first_name: 'first', contact_last_name: 'last', contact_phone: '+1 555 0100', contact_email: 'review@example.com' }.merge(contact))
  end


  # answers を書いた年齢制限の回答の JSON のパスを渡して block を実行する
  def with_age_rating_file(answers)
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'age_rating.json')
      File.write(path, JSON.generate(answers))
      yield path
    end
  end
end
