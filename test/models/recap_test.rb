require "test_helper"

class RecapTest < ActiveSupport::TestCase
  GIB = 1024**3

  setup { @connection = connections(:alice_redacted) }

  test "counts from the last snapshot at or before each end, with a series from 0 to the total" do
    @connection.snapshots.create!(uploaded: 40 * GIB, downloaded: 6 * GIB, ratio: 6.6, created_at: 1.minute.ago)
    tracker = Recap.new([ @connection ], from: 2.days.ago, to: 1.hour.ago).trackers.sole

    assert_equal [ snapshots(:alice_old).created_at, snapshots(:alice_new).created_at ], [ tracker.started_at, tracker.ended_at ]
    assert_equal [ 5 * GIB, 1 * GIB ], [ tracker.uploaded, tracker.downloaded ], "the snapshot after to isn't counted"
    assert_equal (5 * GIB / 0.4r).floor - 1 * GIB, tracker.buffer, "at 0.4, the required ratio once alice's buffer on Redacted is used up"
    assert_equal [ BigDecimal("2.0"), BigDecimal("2.5") ], [ tracker.ratio_from, tracker.ratio_to ]
    assert_equal [ 0, tracker.buffer ], tracker.series.map(&:last)
  end

  test "a tracker starts at its first snapshot when tracking began later, and needs two snapshots in the span" do
    recap = Recap.new([ @connection ], from: 10.days.ago, to: Time.current)
    assert_equal snapshots(:alice_old).created_at, recap.started_at

    assert_empty Recap.new([ @connection ], from: 1.hour.ago, to: Time.current).trackers, "only the 2 hour old snapshot is in reach"
  end
end
