# An outage of one target: from its first failed check to the first check that worked again.
class StatusIncident < ApplicationRecord
  enum :reason, { connectivity: "connectivity", tls: "tls", service: "service", blocked: "blocked" }

  belongs_to :status_target

  scope :ongoing, -> { where(ended_at: nil) }

  # Since when each of these sites is down, by site id: its oldest ongoing website or tracker outage.
  # IRC doesn't count, since chat being down doesn't stop updates.
  def self.down_since(site_ids)
    ongoing.joins(:status_target).where(status_targets: { site_id: site_ids, kind: %w[website tracker] })
      .group("status_targets.site_id").minimum(:started_at)
  end

  # What charts shade: each site's website and tracker outages since a time (nil: all of them), oldest
  # first. Outages of the two that overlap are one, from the first start to the last end. IRC doesn't count.
  Outage = Data.define(:site_id, :started_at, :ended_at, :kinds)

  def self.outages(site_ids, since: nil)
    incidents = joins(:status_target).where(status_targets: { site_id: site_ids, kind: %w[website tracker] })
    incidents = incidents.where("ended_at IS NULL OR ended_at > ?", since) if since
    incidents.order(:started_at).pluck("status_targets.site_id", "status_targets.kind", :started_at, :ended_at)
      .group_by(&:first).flat_map do |site_id, rows|
        rows.each_with_object([]) do |(_, kind, started_at, ended_at), merged|
          last = merged.last
          if last && (last.ended_at.nil? || started_at <= last.ended_at)
            ended = ended_at && last.ended_at && [ ended_at, last.ended_at ].max
            merged[-1] = last.with(ended_at: ended, kinds: last.kinds | [ kind ])
          else
            merged << Outage.new(site_id:, started_at:, ended_at:, kinds: [ kind ])
          end
        end
      end
  end
end
