require "test_helper"

class Probes::HttpTest < ActiveSupport::TestCase
  setup do
    @resolver = Engines::Http.resolver
    Engines::Http.resolver = ->(_) { [ "93.184.216.34" ] }
    @site = sites(:redacted)
  end

  teardown { Engines::Http.resolver = @resolver }

  test "tells up, down and can't-tell apart, with Cloudflare's own codes as outages" do
    challenge = Net::HTTPForbidden.new("1.1", "403", "Forbidden").tap { _1["cf-mitigated"] = "challenge" }
    {
      Net::HTTPOK.new("1.1", "200", "OK") => [ "up", nil ],
      Net::HTTPFound.new("1.1", "302", "Found") => [ "up", nil ],
      challenge => [ "unknown", "blocked" ],
      Net::HTTPForbidden.new("1.1", "403", "Forbidden") => [ "down", "service" ],
      Net::HTTPServiceUnavailable.new("1.1", "503", "Service Unavailable") => [ "down", "service" ],
      Net::HTTPResponse.new("1.1", "522", "") => [ "down", "connectivity" ],
      Net::HTTPResponse.new("1.1", "526", "") => [ "down", "tls" ]
    }.each do |response, (result, reason)|
      outcome = answering(response) { Probes::Http.new(@site).check("https://redacted.sh") }
      assert_equal [ result, reason, response.code.to_i ], [ outcome.result, outcome.reason, outcome.http_status ], response.code
      assert_operator outcome.total_ms, :>=, 0
    end

    assert_equal [ "down", "tls", nil ], failing_with(OpenSSL::SSL::SSLError).then { [ _1.result, _1.reason, _1.total_ms ] }
    assert_equal [ "down", "connectivity" ], failing_with(Net::OpenTimeout).then { [ _1.result, _1.reason ] }
  end

  test "a site being down doesn't pause it, but a 429 does" do
    answering(Net::HTTPServiceUnavailable.new("1.1", "503", "Service Unavailable")) { Probes::Http.new(@site).check("https://redacted.sh") }
    failing_with(Net::OpenTimeout)
    assert_equal 0, @site.reload.failure_streak
    assert_not @site.paused?

    assert_raises(Engines::RateLimited) do
      answering(Net::HTTPTooManyRequests.new("1.1", "429", "Too Many Requests")) { Probes::Http.new(@site).check("https://redacted.sh") }
    end
    assert @site.reload.paused_for_rate_limited?
    assert_raises(Engines::Paused) { Probes::Http.new(@site).check("https://redacted.sh") }
  end

  private
    def answering(response)
      original = Net::HTTP.instance_method(:request)
      Net::HTTP.define_method(:request) { |_request| response }
      yield
    ensure
      Net::HTTP.define_method(:request, original)
    end

    def failing_with(error)
      original = Net::HTTP.instance_method(:request)
      Net::HTTP.define_method(:request) { |_request| raise error }
      Probes::Http.new(@site).check("https://redacted.sh")
    ensure
      Net::HTTP.define_method(:request, original)
    end
end
