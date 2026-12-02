require "test_helper"

class CheckStatusTargetsJobTest < ActiveJob::TestCase
  test "hands each due check that's on to its own job, once" do
    site = sites(:redacted)
    due = site.status_targets.create!(kind: :website, url: "https://redacted.sh", is_enabled: true)
    site.status_targets.create!(kind: :tracker, url: "https://flacsfor.me/announce", is_enabled: false)
    site.status_targets.create!(kind: :irc, url: "ircs://irc.scratch-network.net:6697", is_enabled: true).update_columns(next_check_at: 1.minute.from_now)

    assert_enqueued_with(job: CheckStatusTargetJob, args: [ due ]) do
      assert_enqueued_jobs(1, only: CheckStatusTargetJob) { CheckStatusTargetsJob.perform_now }
    end
    assert_no_enqueued_jobs(only: CheckStatusTargetJob) { CheckStatusTargetsJob.perform_now }
  end
end
