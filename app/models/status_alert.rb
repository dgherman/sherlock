# One user following one status check, and what they were last told about it. Alerts only come from
# incidents, which already need FAILURES_BEFORE_DOWN failed checks in a row, and only once a change has
# lasted: down for the user's alert_down_after, back up for their alert_up_after. A check that drops
# again before it has been up that long is still down, so flapping sends nothing until it settles.
class StatusAlert < ApplicationRecord
  enum :notified_state, { up: "up", down: "down" }, prefix: :notified

  DOWN_AFTER = { 0 => "Right away", 300 => "5 minutes", 900 => "15 minutes", 1800 => "30 minutes" }.freeze
  UP_AFTER = { 600 => "10 minutes", 1800 => "30 minutes", 3600 => "1 hour" }.freeze
  MAX_PER_HOUR = [ 3, 6, 12 ].freeze

  belongs_to :user
  belongs_to :status_target

  # What one push says about one check. event: :down, :up, or :was_down for an outage that came and
  # went between pushes, like while the user was at their cap. drops: the incidents it covers.
  Change = Data.define(:alert, :event, :started_at, :ended_at, :reason, :drops)

  # Every minute (NotifyStatusChangesJob), to every user with a channel on.
  def self.send_due!(at: Time.current)
    users = User.enabled.where(id: NotificationChannel.deliverable.select(:user_id))
    users.find_each { send_to(_1, at:) }
  end

  # One push with everything that changed, unless the user is at their cap. Nothing waits in a queue
  # while they are: the next push says how things are then. What the user was told only moves once a
  # channel took the push, so a failed one is tried again a minute later.
  def self.send_to(user, at:)
    sent = user.notification_deliveries.where(sent_at: (at - 1.hour)..).order(:sent_at).pluck(:sent_at)
    return if sent.size >= user.alert_max_per_hour

    alerts = user.status_alerts.joins(:status_target).where(status_targets: { is_enabled: true }).includes(status_target: :site).to_a
    changes = alerts.filter_map { _1.change(at) }
    return if changes.empty?

    digest = StatusDigest.new(user, changes, at:, following: alerts.size,
      down: StatusIncident.ongoing.where(status_target_id: alerts.map(&:status_target_id)).count,
      more_after: (sent.first + 1.hour if sent.size == user.alert_max_per_hour - 1))
    # map, not any?: every channel gets the push, even after one took it.
    return unless user.notification_channels.deliverable.map { _1.deliver(**digest.to_h) }.any?

    transaction do
      changes.each { _1.alert.notified!(_1, at) }
      user.notification_deliveries.create!(sent_at: at)
    end
  end

  # What to tell the user about this check at this time, or nil. Only incidents since the user last
  # heard count: ongoing ones, and ones that ended after that.
  def change(at)
    incidents = status_target.incidents.where("ended_at IS NULL OR ended_at > ?", notified_down? ? outage_started_at : notified_at)
      .order(:started_at).to_a
    ongoing = incidents.find { _1.ended_at.nil? }
    settled = incidents.any? && !ongoing && incidents.last.ended_at <= at - user.alert_up_after

    if notified_down?
      Change.new(self, :up, outage_started_at, incidents.last.ended_at, nil, incidents.size) if settled
    elsif ongoing
      Change.new(self, :down, ongoing.started_at, nil, ongoing.reason, 1) if ongoing.started_at <= at - user.alert_down_after
    elsif settled
      missed = incidents.select { _1.ended_at - _1.started_at >= user.alert_down_after }
      Change.new(self, :was_down, missed.first.started_at, missed.last.ended_at, missed.first.reason, missed.size) if missed.any?
    end
  end

  def notified!(change, at)
    case change.event
    when :down then update!(notified_state: :down, outage_started_at: change.started_at, notified_at: at)
    when :up then update!(notified_state: :up, outage_started_at: nil, notified_at: at)
    else update!(notified_at: at)
    end
  end
end
