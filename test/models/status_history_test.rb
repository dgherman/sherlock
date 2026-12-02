require "test_helper"

class StatusHistoryTest < ActiveSupport::TestCase
  test "a day is down when an outage touched it, up when a check could tell, and empty otherwise" do
    travel_to Time.utc(2026, 10, 29, 12) do
      Time.use_zone("Europe/Berlin") do
        target = sites(:redacted).status_targets.create!(kind: :website, url: "https://redacted.sh", is_enabled: true)
        check = ->(at, result) { target.checks.create!(checked_at: at, result:, reason: ("blocked" unless result == "up")) }
        check.(Time.zone.parse("2026-10-26 09:00"), "up")
        check.(Time.zone.parse("2026-10-27 09:00"), "unknown")
        check.(Time.zone.parse("2026-10-28 09:00"), "up")
        # 23:00 to 01:00 Berlin, across midnight: an hour on each day.
        target.incidents.create!(reason: :connectivity, started_at: Time.zone.parse("2026-10-27 23:00"), ended_at: Time.zone.parse("2026-10-28 01:00"))

        days = StatusHistory.new(range: "90d").sites.sole.last.sole.buckets.last(4).index_by { _1.starts_at.to_date }
        assert_equal :up, days[Date.new(2026, 10, 26)].state
        assert_equal [ :down, 3600 ], days[Date.new(2026, 10, 27)].then { [ _1.state, _1.down_seconds ] }, "a challenge alone is no data, the outage is"
        assert_equal [ :down, 3600, [ "connectivity" ] ], days[Date.new(2026, 10, 28)].then { [ _1.state, _1.down_seconds, _1.reasons ] }
        assert_equal :none, days[Date.new(2026, 10, 29)].state
        assert_in_delta 100 - 100.0 / 24, days[Date.new(2026, 10, 28)].uptime, 0.01
      end
    end
  end

  test "short ranges come in buckets on the local clock that end with the one running now" do
    travel_to Time.utc(2026, 10, 30, 9, 13) do
      Time.use_zone("Europe/Berlin") do
        target = sites(:redacted).status_targets.create!(kind: :tracker, url: "https://flacsfor.me", is_enabled: true)
        target.checks.create!(checked_at: Time.zone.parse("2026-10-30 06:30"), result: "up")
        target.incidents.create!(reason: :connectivity, started_at: Time.zone.parse("2026-10-30 03:10"), ended_at: Time.zone.parse("2026-10-30 03:48"))

        # Berlin went back an hour on Oct 25; the buckets still start on even hours before it.
        history = StatusHistory.new(range: "7d")
        assert_equal [ Time.zone.parse("2026-10-23 12:00"), Time.zone.parse("2026-10-30 12:00") ], [ history.starts_at, history.ends_at ]
        buckets = history.sites.sole.last.sole.buckets.index_by { _1.starts_at.strftime("%H:%M") }.slice("02:00", "04:00", "06:00", "10:00")
        assert_equal({ "02:00" => [ :down, 38 * 60 ], "04:00" => [ :none, 0 ], "06:00" => [ :up, 0 ], "10:00" => [ :none, 0 ] },
          buckets.transform_values { [ _1.state, _1.down_seconds ] })

        day = StatusHistory.new(range: "24h")
        assert_equal [ Time.zone.parse("2026-10-29 10:15"), Time.zone.parse("2026-10-30 10:15") ], [ day.starts_at, day.ends_at ], "quarter hours, the last one running now"
      end
    end
  end
end
