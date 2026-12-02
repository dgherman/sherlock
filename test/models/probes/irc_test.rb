require "test_helper"

class Probes::IrcTest < ActiveSupport::TestCase
  Cert = Data.define(:not_after)

  setup do
    @resolver, @connector = Engines::Http.resolver, Probes::Irc.connector
    @site = sites(:redacted)
  end

  teardown do
    Engines::Http.resolver, Probes::Irc.connector = @resolver, @connector
  end

  test "a network is up while one of its servers answers, and down when none do" do
    Engines::Http.resolver = ->(_) { %w[93.184.216.1 93.184.216.2 93.184.216.3] }
    soon, later = 20.days.from_now.change(usec: 0), 60.days.from_now.change(usec: 0)
    reached = []
    Probes::Irc.connector = ->(ip, host, port) do
      reached << [ ip.to_s, host, port ]
      case ip.to_s
      when "93.184.216.1" then raise Errno::ECONNREFUSED
      when "93.184.216.2" then [ ":irc.example.net NOTICE * :*** Looking up your hostname...", Cert.new(later) ]
      else [ ":irc.example.net NOTICE * :hello", Cert.new(soon) ]
      end
    end

    outcome = Probes::Irc.new(@site).check("ircs://irc.example.net:6697")
    assert_equal [ "up", nil, soon ], [ outcome.result, outcome.reason, outcome.cert_expires_at ]
    assert_equal %w[93.184.216.1 93.184.216.2 93.184.216.3], reached.map(&:first).sort, "every server behind the name"
    assert_equal [ [ "irc.example.net", 6697 ] ], reached.map { _1.drop(1) }.uniq

    Probes::Irc.connector = ->(*) { raise OpenSSL::SSL::SSLError }
    assert_equal [ "down", "tls" ], Probes::Irc.new(@site).check("ircs://irc.example.net:6697").then { [ _1.result, _1.reason ] }

    Probes::Irc.connector = ->(ip, *) { ip.to_s.end_with?(".1") ? raise(OpenSSL::SSL::SSLError) : raise(Timeout::Error) }
    assert_equal [ "down", "connectivity" ], Probes::Irc.new(@site).check("ircs://irc.example.net:6697").then { [ _1.result, _1.reason ] }
  end

  test "never connects to a private address" do
    Engines::Http.resolver = ->(_) { %w[93.184.216.1 10.0.0.5] }
    Probes::Irc.connector = ->(*) { flunk "connected" }

    assert_equal "down", Probes::Irc.new(@site).check("ircs://irc.example.net:6697").result
  end

  test "sends nothing while the admin or a 429 paused the site, but checks through a pause for tracker errors" do
    Engines::Http.resolver = ->(_) { %w[93.184.216.1] }
    Probes::Irc.connector = ->(*) { flunk "connected" }
    @site.pause!(:admin)
    assert_raises(Engines::Paused) { Probes::Irc.new(@site).check("ircs://irc.example.net:6697") }

    @site.resume!
    @site.rate_limited!(3600)
    assert_raises(Engines::Paused) { Probes::Irc.new(@site).check("ircs://irc.example.net:6697") }

    @site.resume!
    @site.pause!(:errors, 1.hour)
    Probes::Irc.connector = ->(*) { [ "NOTICE * :hello\r\n", nil ] }
    assert_equal "up", Probes::Irc.new(@site).check("ircs://irc.example.net:6697").result
    assert_raises(Engines::Paused) { Current.set(tracker_purpose: "poll") { Engines::Http.take_slot(@site) } }
    assert @site.reload.paused_for_errors?, "a check that answered doesn't end the pause"
  end
end
