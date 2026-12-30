require "test_helper"

# Luminarr runs UNIT3D 9.2.0 and UNIT3D-Announce. It is registered in db/seeds.rb, so these run the
# seeds. Every answer is made up and nothing reaches Luminarr.
class LuminarrTest < ActiveSupport::TestCase
  setup do
    @resolver = Engines::Http.resolver
    Engines::Http.resolver = ->(_) { [ "93.184.216.34" ] }
    silence_warnings { Rails.application.load_seed }
    @site = Site.find_by!(slug: "luminarr")
  end

  teardown { Engines::Http.resolver = @resolver }

  test "it is seeded as a UNIT3D tracker that starts off" do
    assert_equal [ "Luminarr", "LUME", "unit3d", "beta", "off" ], @site.values_at(:name, :short_name, :engine, :tier, :availability)
    assert_equal "https://luminarr.me", @site.base_url
    assert_equal "https://luminarr.me", @site.api_key_url
    assert_equal "#7891d1", @site.default_color
    assert_equal 1, @site.requests_per_poll
    assert @site.tracker_host?("luminarr.me")
  end

  test "status checks start off, with the website and IRC filled in and no guessed announce URL" do
    targets = @site.status_targets.index_by(&:kind)

    assert_equal "https://luminarr.me", targets["website"].url
    assert_equal "ircs://irc.luminarr.me:6697", targets["irc"].url
    assert_nil targets["tracker"].url
    assert targets.values.none?(&:is_enabled?)
  end

  test "a poll is one GET /api/user with the key as a Bearer token" do
    stub_tracker({ "/api/user" => tracker_file("unit3d", "user") }) do |requests|
      stats = @site.adapter.fetch("fake-key")

      assert_equal "moriarty", stats.external_username
      assert_equal 1_352_399_302_164, stats.uploaded
      assert_equal 550_292_684_800, stats.downloaded
      assert_equal 1, requests.size
      assert_equal "https://luminarr.me/api/user", requests.first[:uri].to_s
      assert_equal "Bearer fake-key", requests.first[:headers]["Authorization"]
    end
  end

  # UNIT3D-Announce answers a request without a real passkey with HTTP 200 and a bencoded failure.
  test "a tracker check against UNIT3D-Announce counts its bencoded failure as up" do
    url = "https://luminarr.me/announce/#{"x" * 32}"
    target = @site.status_targets.find_by!(kind: "tracker")
    target.update!(url:)

    body = "d14:failure reason18:Invalid 'info_hash'.8:intervali5400e12:min intervali5400ee"
    sent = []
    assert_equal "up", answering(body, sent) { target.test.result }
    assert_equal [ "luminarr.me", "/announce/#{"x" * 32}" ], [ sent.first["host"], sent.first.path ]
  end

  private
    # Answers every request with a 200 and this body, without opening a connection.
    def answering(body, sent)
      response = Net::HTTPOK.new("1.1", "200", "OK")
      response.define_singleton_method(:body) { body }
      original = Net::HTTP.instance_method(:request)
      Net::HTTP.define_method(:request) { |request| sent << request and response }
      yield
    ensure
      Net::HTTP.define_method(:request, original)
    end
end
