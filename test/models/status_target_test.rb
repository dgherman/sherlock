require "test_helper"

class StatusTargetTest < ActiveSupport::TestCase
  setup do
    @target = sites(:redacted).status_targets.create!(kind: :website, url: "https://redacted.sh", is_enabled: true)
    @start = Time.zone.parse("2026-10-29 12:00")
  end

  test "goes down after three failures in a row, with the outage from the first one until it's back" do
    @target.record!(outcome("up"), at: @start)
    @target.record!(outcome("down", "connectivity"), at: @start + 5.minutes)
    assert @target.pending?
    assert_equal @start + 6.minutes, @target.next_check_at, "retries sooner than the interval"

    @target.record!(outcome("down", "service"), at: @start + 6.minutes)
    @target.record!(outcome("unknown", "blocked"), at: @start + 7.minutes)
    assert_equal 2, @target.failure_count, "a check that can't tell doesn't count either way"
    assert_empty @target.incidents

    @target.record!(outcome("down", "service"), at: @start + 8.minutes)
    assert @target.down?
    incident = @target.incidents.sole
    assert_equal [ @start + 5.minutes, nil, "service" ], [ incident.started_at, incident.ended_at, incident.reason ]
    assert_equal @start + 13.minutes, @target.next_check_at

    @target.record!(outcome("down", "service"), at: @target.next_check_at)
    assert_equal 1, @target.incidents.count

    @target.record!(outcome("up"), at: @start + 20.minutes)
    assert_equal [ "up", @start + 20.minutes, 0 ], [ @target.state, @target.state_since, @target.failure_count ]
    assert_equal @start + 20.minutes, incident.reload.ended_at
    assert_equal 7, @target.checks.count
  end

  test "the end of the site's last outage ends a pause for errors, but no other pause" do
    tracker = sites(:redacted).status_targets.create!(kind: :tracker, url: "https://flacsfor.me/#{"x" * 32}/announce", is_enabled: true)
    irc = sites(:redacted).status_targets.create!(kind: :irc, url: "ircs://irc.example.net:6697", is_enabled: true)
    [ @target, tracker, irc ].each { |target| 3.times { target.record!(outcome("down", "connectivity"), at: @start + _1.minutes) } }
    site = sites(:redacted)
    site.pause!(:errors, 4.hours)

    irc.record!(outcome("up"), at: @start + 10.minutes)
    @target.record!(outcome("up"), at: @start + 10.minutes)
    assert site.reload.paused_for_errors?, "the tracker is still down"

    tracker.record!(outcome("up"), at: @start + 11.minutes)
    assert_not site.reload.paused?

    3.times { @target.record!(outcome("down", "connectivity"), at: @start + (20 + _1).minutes) }
    site.pause!(:admin)
    @target.record!(outcome("up"), at: @start + 30.minutes)
    assert site.reload.paused_for_admin?
  end

  test "a failure that works again on retry records no outage" do
    @target.record!(outcome("up"), at: @start)
    @target.record!(outcome("down", "connectivity"), at: @start + 5.minutes)
    @target.record!(outcome("up"), at: @start + 6.minutes)

    assert_equal [ "up", @start + 6.minutes ], [ @target.state, @target.state_since ]
    assert_empty @target.incidents
  end

  test "turning a check off ends its outage, and on again starts it over" do
    3.times { @target.record!(outcome("down", "connectivity"), at: @start + _1.minutes) }
    assert @target.down?

    @target.update!(is_enabled: false)
    assert_not_nil @target.incidents.sole.ended_at
    assert_equal [ "unknown", 0 ], [ @target.state, @target.failure_count ]
  end

  test "a 429 records nothing and waits until the site's pause is over" do
    resolver = Engines::Http.resolver
    Engines::Http.resolver = ->(_) { [ "93.184.216.34" ] }
    original = Net::HTTP.instance_method(:request)
    Net::HTTP.define_method(:request) { |_request| Net::HTTPTooManyRequests.new("1.1", "429", "Too Many Requests").tap { _1["Retry-After"] = "3600" } }

    freeze_time do
      @target.check!
      assert_empty @target.checks
      assert @target.unknown?
      assert_equal 1.hour.from_now, @target.next_check_at
    end
  ensure
    Net::HTTP.define_method(:request, original)
    Engines::Http.resolver = resolver
  end

  test "keeps the last certificate when a check fails, and forgets it when the URL changes" do
    @target.record!(outcome("up", cert_expires_at: @start + 30.days), at: @start)
    @target.record!(outcome("down", "connectivity"), at: @start + 5.minutes)
    assert_equal @start + 30.days, @target.cert_expires_at

    @target.update!(url: "https://redacted.sh/ajax.php")
    assert_nil @target.cert_expires_at
  end

  test "never takes a passkey, and only https or ircs for its kind" do
    passkey_url = "https://flacsfor.me/#{"a1" * 16}/announce"
    assert_not @target.update(url: passkey_url)
    assert_not @target.update(url: "http://redacted.sh")
    assert_not sites(:redacted).status_targets.new(kind: :irc, url: "https://irc.scratch-network.net").valid?
    assert sites(:redacted).status_targets.new(kind: :irc, url: "ircs://irc.scratch-network.net:6697").valid?

    assert_raises(ActiveRecord::StatementInvalid) { @target.update_columns(url: passkey_url) }
  end

  private
    def outcome(result, reason = nil, cert_expires_at: nil)
      Probes::Outcome.new(result:, reason:, http_status: (200 if result == "up"), total_ms: 120, cert_expires_at:)
    end
end
