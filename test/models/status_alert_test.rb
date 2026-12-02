require "test_helper"

class StatusAlertTest < ActiveSupport::TestCase
  setup do
    Rails.configuration.x.pushover_app_token = "a" * 30
    @admin = users(:admin)
    @admin.update!(time_zone: "UTC")
    @admin.notification_channels.create!(kind: :pushover, credential: "u" * 30)
    @start = Time.zone.parse("2026-11-01 12:00")
    @website = target(:website)
    @sent = []
  end

  teardown { Rails.configuration.x.pushover_app_token = nil }

  test "pushes down once, and back up only after it stayed up, covering every drop in between" do
    down(@website, @start)
    push(@start + 2.minutes)
    assert_equal [ "Redacted website is down" ], titles

    push(@start + 5.minutes)
    up(@website, @start + 10.minutes)
    down(@website, @start + 15.minutes)
    up(@website, @start + 20.minutes)
    push(@start + 29.minutes)
    assert_equal 1, @sent.size, "dropped again inside the back-up window"

    push(@start + 30.minutes)
    assert_equal "Redacted website is back up", titles.last
    assert_equal "Redacted website is back up after 20m. Dropped 2 times.", @sent.last[:message]
    assert_equal -1, @sent.last[:priority]
  end

  test "an outage shorter than down for sends nothing" do
    @admin.update!(alert_down_after: 900)
    down(@website, @start)
    push(@start + 10.minutes)
    up(@website, @start + 12.minutes)
    push(@start + 40.minutes)
    assert_empty @sent
  end

  test "at the cap nothing goes out, and the next push says how things are by then" do
    @admin.update!(alert_max_per_hour: 3)
    tracker, irc = target(:tracker), target(:irc)
    [ @website, tracker ].each_with_index do |t, i|
      down(t, @start + (i * 10).minutes)
      push(@start + (i * 10 + 2).minutes)
    end
    up(@website, @start + 25.minutes)
    push(@start + 40.minutes)
    assert_match "More alerts after 13:02.", @sent.last[:message], "the last push the cap allows says when more can come"

    down(irc, @start + 45.minutes)
    up(irc, @start + 50.minutes)
    push(@start + 61.minutes)
    assert_equal 3, @sent.size

    push(@start + 62.minutes + 1.second)
    assert_equal 4, @sent.size
    assert_match "Redacted IRC was down 12:45–12:50 (no answer).", @sent.last[:message]
  end

  test "most checks going down at once is one push about Sherlock's own connection" do
    targets = [ @website, target(:tracker), target(:irc) ]
    targets.each { down(_1, @start) }
    push(@start + 2.minutes)
    assert_equal [ "3 of 3 checks down" ], titles
    assert_match "Sherlock's own connection", @sent.last[:message]
  end

  test "a failed push is tried again a minute later" do
    down(@website, @start)
    stub_tracker_post([ 500, "" ]) { StatusAlert.send_due!(at: @start + 2.minutes) }
    assert @admin.status_alerts.sole.notified_up?
    assert_empty @admin.notification_deliveries

    push(@start + 3.minutes)
    assert_equal [ "Redacted website is down" ], titles
  end

  test "turning a check off ends its outage without a push" do
    down(@website, @start)
    push(@start + 2.minutes)
    @website.update!(is_enabled: false)
    @website.update!(is_enabled: true)
    push(@start + 1.day)
    assert_equal 1, @sent.size
  end

  test "members get pushes, disabled users don't" do
    @admin.update!(is_admin: false)
    down(@website, @start)
    push(@start + 2.minutes)
    assert_equal [ "Redacted website is down" ], titles

    @admin.update!(is_disabled: true)
    up(@website, @start + 3.minutes)
    push(@start + 30.minutes)
    assert_equal 1, @sent.size
  end

  private
    def target(kind)
      url = kind == :irc ? "ircs://irc.example.net:6697" : "https://redacted.sh/#{kind}"
      sites(:redacted).status_targets.create!(kind:, url:, is_enabled: true).tap { @admin.status_alerts.create!(status_target: _1, notified_at: @start - 1.hour) }
    end

    def down(target, at)
      3.times { target.record!(outcome("down"), at: at + _1.seconds) }
    end

    def up(target, at)
      target.record!(outcome("up"), at:)
    end

    def push(at)
      stub_tracker_post([ 200, %({"status":1}) ]) do |requests|
        StatusAlert.send_due!(at:)
        @sent.concat(requests.map { _1[:body].slice(:title, :message, :priority) })
      end
    end

    def titles
      @sent.map { _1[:title] }
    end

    def outcome(result)
      Probes::Outcome.new(result:, reason: (result == "up" ? nil : "connectivity"), http_status: nil, total_ms: 1, cert_expires_at: nil)
    end
end
