# Runs every minute (config/recurring.yml) and pushes status changes that have lasted long enough. Runs
# that overlap are dropped, so nobody hears about a change twice.
class NotifyStatusChangesJob < ApplicationJob
  limits_concurrency key: "all", on_conflict: :discard

  def perform
    StatusAlert.send_due!
  end
end
