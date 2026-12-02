require "test_helper"

class StatusIncidentTest < ActiveSupport::TestCase
  test "outages merge a site's overlapping website and tracker incidents and leave out IRC and older ones" do
    travel_to Time.utc(2026, 10, 30, 12) do
      targets = %w[website tracker irc].to_h { [ _1, sites(:redacted).status_targets.create!(kind: _1) ] }
      at = ->(day, hour) { Time.utc(2026, 10, day, hour) }
      targets["website"].incidents.create!(reason: :connectivity, started_at: at.(10, 8), ended_at: at.(10, 9))
      targets["website"].incidents.create!(reason: :connectivity, started_at: at.(20, 8), ended_at: at.(20, 10))
      # Starts inside the website's outage and ends after it: one outage until 11:00.
      targets["tracker"].incidents.create!(reason: :service, started_at: at.(20, 9), ended_at: at.(20, 11))
      targets["tracker"].incidents.create!(reason: :service, started_at: at.(25, 8), ended_at: at.(25, 9))
      # Still going, and swallows the website outage that starts after it.
      targets["tracker"].incidents.create!(reason: :connectivity, started_at: at.(29, 8))
      targets["website"].incidents.create!(reason: :connectivity, started_at: at.(29, 9), ended_at: at.(29, 10))
      targets["irc"].incidents.create!(reason: :tls, started_at: at.(22, 8), ended_at: at.(22, 9))
      sites(:orpheus).status_targets.create!(kind: :website).incidents.create!(reason: :service, started_at: at.(21, 8), ended_at: at.(21, 9))

      assert_equal [
        [ at.(20, 8), at.(20, 11), %w[website tracker] ],
        [ at.(25, 8), at.(25, 9), %w[tracker] ],
        [ at.(29, 8), nil, %w[tracker website] ]
      ], StatusIncident.outages([ sites(:redacted).id ], since: at.(15, 0)).map { [ _1.started_at, _1.ended_at, _1.kinds ] }
      assert_equal 4, StatusIncident.outages([ sites(:redacted).id ]).size, "without a since, every one"
    end
  end
end
