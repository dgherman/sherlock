# One status check of one target. Only stored facts, no text: views say what they mean.
class StatusCheck < ApplicationRecord
  enum :result, { up: "up", down: "down", unknown: "unknown" }, prefix: true
  enum :reason, { connectivity: "connectivity", tls: "tls", service: "service", blocked: "blocked" }, prefix: true

  belongs_to :status_target

  # Each target's newest check, by target id.
  def self.latest_by_target(targets)
    select("DISTINCT ON (status_target_id) *").where(status_target: targets)
      .order(:status_target_id, checked_at: :desc).index_by(&:status_target_id)
  end

  # Checks are only ever added. Rows go away through the ON DELETE CASCADE on status_targets.
  def readonly?
    persisted? || super
  end
end
