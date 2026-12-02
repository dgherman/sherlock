# Runs every minute (config/recurring.yml) and hands each status check that's due to its own job, so a
# slow site doesn't hold up the others.
class CheckStatusTargetsJob < ApplicationJob
  def perform
    StatusTarget.claim_due!.each { CheckStatusTargetJob.perform_later(_1) }
  end
end
