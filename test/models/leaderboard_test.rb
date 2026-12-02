require "test_helper"

class LeaderboardTest < ActiveSupport::TestCase
  GIB = 1024**3

  # alice_redacted (fixtures): uploaded 10, downloaded 5 GiB 3 days ago; 15 and 6 GiB 2 hours ago, at a
  # required ratio of 0.6. bob gains 1 GiB of net upload on Redacted today after 10 GiB the day before,
  # and adds Orpheus 2 hours ago with 500 GiB net already on it, then gains 2 GiB there.
  setup do
    users(:alice).update!(is_on_leaderboard: true)
    users(:bob).update!(is_on_leaderboard: true)
    snapshot(connections(:bob_redacted), 90, 50.hours.ago)
    snapshot(connections(:bob_redacted), 100, 30.hours.ago)
    snapshot(connections(:bob_redacted), 101, 1.hour.ago)
    @bob_orpheus = users(:bob).connections.create!(site: sites(:orpheus), credential: "bob-ops-key", external_username: "bob_ops", external_user_id: "1")
    snapshot(@bob_orpheus, 500, 2.hours.ago, required_ratio: 0.6)
    snapshot(@bob_orpheus, 502, 1.hour.ago, required_ratio: 0.6)
  end

  test "a period ranks the net upload each user gained on that tracker, whatever their required ratio" do
    entries = Leaderboard.new(site: sites(:redacted), range: "day").entries

    assert_equal [ [ "alice", 1, 5 * GIB, 1 * GIB, 4 * GIB ], [ "bob", 2, 1 * GIB, 0, 1 * GIB ] ],
      entries.map { [ _1.user.username, _1.rank, _1.uploaded, _1.downloaded, _1.net_upload ] }
  end

  test "a tracker added during the period counts only what it gained since" do
    entries = Leaderboard.new(site: sites(:orpheus), range: "day").entries

    assert_equal [ [ "bob", 2 * GIB ] ], entries.map { [ _1.user.username, _1.net_upload ] }
  end

  test "the change is against the ranking one period earlier" do
    alice, bob = Leaderboard.new(site: sites(:redacted), range: "day").entries

    assert_equal [ 2, 1 ], [ alice.previous_rank, alice.rank_change ], "alice gained nothing the day before, bob 10 GiB"
    assert_equal [ 1, -1 ], [ bob.previous_rank, bob.rank_change ]
  end

  test "all time ranks the totals and compares with 24 hours ago" do
    bob, alice = Leaderboard.new(site: sites(:redacted), range: "all").entries

    assert_equal [ "bob", 1, 101 * GIB, 1 ], [ bob.user.username, bob.rank, bob.net_upload, bob.previous_rank ]
    assert_equal [ "alice", 2, 9 * GIB, 2 ], [ alice.user.username, alice.rank, alice.net_upload, alice.previous_rank ]
  end

  test "someone not ranked a period earlier has no previous rank" do
    bob = Leaderboard.new(site: sites(:orpheus), range: "week").entry_for(users(:bob))

    assert_nil bob.previous_rank
    assert_nil bob.rank_change
  end

  test "a member whose opt-in link is gone from their profile is off it" do
    connections(:alice_redacted).update!(status: "needs_check")
    assert_equal [ users(:bob) ], Leaderboard.new(site: sites(:redacted), range: "week").entries.map(&:user)
  end

  test "only enabled users who opted in are on it" do
    users(:alice).update!(is_on_leaderboard: false)
    assert_equal [ users(:bob) ], Leaderboard.new(site: sites(:redacted), range: "week").entries.map(&:user)

    users(:bob).disable!
    assert_empty Leaderboard.new(site: sites(:redacted), range: "week").entries
  end

  private
    def snapshot(connection, net_gib, at, required_ratio: nil)
      connection.snapshots.create!(uploaded: (net_gib + 10) * GIB, downloaded: 10 * GIB, required_ratio:, created_at: at)
    end
end
