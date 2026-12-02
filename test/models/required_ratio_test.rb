require "test_helper"

class RequiredRatioTest < ActiveSupport::TestCase
  GIB = 1024**3

  test "a low required ratio from seeding rises to 0.6 past 100 GiB down" do
    # The first report: 577.59 GiB up and 27.09 GiB down at 0.05 showed 11.2 TiB, at 0.05.
    rules = rules(uploaded: 57_759 * GIB / 100, downloaded: 2_709 * GIB / 100, required_ratio: 0.05)
    assert_equal (57_759 * GIB / 100 / 0.6r).floor - 2_709 * GIB / 100, rules.buffer, "935.56 GiB"
    assert_equal (57_759 * GIB / 100 / 0.65r).floor - 2_709 * GIB / 100, rules.tracker_buffer, "861.51 GiB, as Redacted shows"
    assert_equal [ 30 * GIB, 0.1r ], rules.next_rise
  end

  test "past 100 GiB down the buffer counts at 0.6, while Redacted's own is below zero" do
    # The second report: 140.003 TiB up, 231.701 TiB down.
    rules = rules(uploaded: 140_003 * 1024 * GIB / 1000, downloaded: 231_701 * 1024 * GIB / 1000, required_ratio: 0.6)
    assert_in_delta 1.637 * 1024 * GIB, rules.buffer, GIB
    assert_in_delta(-16.312 * 1024 * GIB, rules.tracker_buffer, GIB)
    assert_nil rules.next_rise, "it stays at 0.6"
  end

  test "a small account that seeds everything is well within its ratio" do
    # 0.05 at 20 GiB: 0.2 from 40 GiB, which 10 GiB up meets until 50 GiB, where 0.3 starts. 0.6 would say −3.3 GiB.
    assert_equal 50 * GIB - 1 - 20 * GIB, rules(uploaded: 10 * GIB, downloaded: 20 * GIB, required_ratio: 0.05).buffer
  end

  test "the seeding share the required ratio shows carries into higher brackets" do
    # 0.15 of 0.30 at 25 GiB means half seeded, so 0.25 from 40 GiB, where 12 GiB up runs out.
    rules = rules(uploaded: 12 * GIB, downloaded: 25 * GIB, required_ratio: 0.15)
    assert_equal 48 * GIB - 25 * GIB, rules.buffer
    assert_equal [ 30 * GIB, 0.2r ], rules.next_rise
  end

  test "the buffer can end where the next bracket starts" do
    # Seeding nothing, 16 GiB up covers 0.4 to 40 GiB, but not the 0.5 that starts there.
    assert_equal 40 * GIB - 1 - 6 * GIB, rules(uploaded: 16 * GIB, downloaded: 6 * GIB, required_ratio: 0.15).buffer
  end

  test "below 5 GiB down the seeding and snatched counts give the seeding share" do
    # Half seeded: 0.075 to 10 GiB, then 0.1, which 1 GiB up meets at exactly 10 GiB.
    assert_equal 8 * GIB, rules(uploaded: 1 * GIB, downloaded: 2 * GIB, required_ratio: 0, seeding: 50, snatched: 100).buffer
    assert_equal (1 * GIB / 0.15r).floor - 2 * GIB, rules(uploaded: 1 * GIB, downloaded: 2 * GIB, required_ratio: 0).buffer, "without them, nothing seeded"
  end

  test "a member already under their required ratio has a negative buffer" do
    assert_equal (100 * GIB / 0.6r).floor - 200 * GIB, rules(uploaded: 100 * GIB, downloaded: 200 * GIB, required_ratio: 0.6).buffer
  end

  test "only Redacted's rules are known" do
    assert_nil RequiredRatio.for(sites(:gazellegames), uploaded: 1, downloaded: 1, required_ratio: 0.5, seeding: nil, snatched: nil)
  end

  private
    def rules(seeding: nil, snatched: nil, **stats)
      RequiredRatio.for(sites(:redacted), seeding:, snatched:, **stats)
    end
end
