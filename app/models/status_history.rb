# What the Status tab shows for one range, in the viewer's time zone: per target, one bar per bucket
# (outage, fine, or no data) and its uptime. Every range has about 90 buckets, so the bars look the same
# and only the time each one stands for changes. Buckets come from the checks, downtime from the incidents, so a bucket with only
# Cloudflare challenges counts as no data.
class StatusHistory
  # range => [bucket length, buckets]
  RANGES = { "24h" => [ 15.minutes, 96 ], "7d" => [ 2.hours, 84 ], "30d" => [ 8.hours, 90 ], "90d" => [ 1.day, 90 ] }.freeze

  Bucket = Data.define(:starts_at, :ends_at, :state, :uptime, :down_seconds, :reasons)
  Strip = Data.define(:target, :buckets, :uptime)

  attr_reader :range, :step, :starts_at, :ends_at

  # sites narrows it to those sites, like the ones on the public page.
  def initialize(range: "24h", ends_at: nil, sites: Site.all)
    @range = range
    @enabled = StatusTarget.where(is_enabled: true, site_id: sites.select(:id))
    @step, @count = RANGES.fetch(range)
    latest = following(boundary(Time.current))
    @ends_at = ends_at ? [ round_up(ends_at), latest ].min : latest
    # Walked back on the local clock, so buckets start at the same times every day, around a clock
    # change too. The bucket that holds the change is an hour longer or shorter.
    @edges = [ @ends_at ]
    @count.times { @edges.unshift(boundary(@edges.first - step)) }
    @starts_at = @edges.first
  end

  def latest?
    ends_at > Time.current
  end

  def earlier = starts_at
  def later = (1..@count).reduce(ends_at) { |time, _| following(time) }

  def daily?
    step >= 1.day
  end

  # Sites with at least one check on, each with a strip for every target that's on or has checks here.
  def sites
    @sites ||= begin
      targets = StatusTarget.where(id: target_ids).includes(:site).in_kind_order.to_a
      targets.select { _1.is_enabled? || checked_buckets.key?(_1.id) }.group_by(&:site).sort_by { |site, _| site.name }
        .map { |site, site_targets| [ site, site_targets.map { strip(_1) } ] }
    end
  end

  def ongoing
    StatusIncident.ongoing.joins(:status_target).merge(@enabled).includes(status_target: :site).order(:started_at)
  end

  def recent_incidents(limit = 10)
    incidents.sort_by(&:started_at).reverse.first(limit)
  end

  private
    def to = [ ends_at, Time.current ].min

    def starts = @edges[...-1]

    # The start of the bucket that holds time, by the local clock.
    def boundary(time)
      return time.beginning_of_day if daily?

      seconds = time.hour * 3600 + time.min * 60 + time.sec
      seconds -= seconds % step
      start = time.change(hour: seconds / 3600, min: seconds % 3600 / 60)
      # In the hour that repeats when the clocks go back, change can pick the later of the two.
      start > time ? start - 1.hour : start
    end

    # The start of the bucket after the one starting at time. Half a step more reaches past a clock change.
    def following(time)
      daily? ? time + 1.day : boundary(time + step * 1.5)
    end

    def round_up(time)
      boundary(time) == time ? time : following(boundary(time))
    end

    def target_ids
      @target_ids ||= StatusTarget.where(site_id: @enabled.select(:site_id)).ids
    end

    # { target id => Set of bucket indexes with at least one check that could tell }
    def checked_buckets
      @checked_buckets ||= begin
        bucket = Arel.sql(StatusCheck.sanitize_sql([ "width_bucket(checked_at, ARRAY[?]::timestamptz[])", starts ]))
        StatusCheck.where(status_target_id: target_ids, checked_at: starts_at...to).where.not(result: :unknown)
          .group(:status_target_id, bucket).count.keys
          .each_with_object(Hash.new { |hash, key| hash[key] = Set.new }) { |(id, index), found| found[id] << index - 1 }
      end
    end

    def incidents
      @incidents ||= StatusIncident.where(status_target_id: target_ids).where("started_at < ? AND (ended_at IS NULL OR ended_at > ?)", to, starts_at)
        .includes(status_target: :site).to_a
    end

    def strip(target)
      own = incidents.select { _1.status_target_id == target.id }
      buckets = starts.each_with_index.map { |starts, index| bucket(target, starts, @edges[index + 1], index, own) }
      covered = buckets.sum { _1.state == :none ? 0 : length(_1) }
      uptime = (1 - buckets.sum(&:down_seconds) / covered.to_f) * 100 if covered.positive?
      Strip.new(target:, buckets:, uptime:)
    end

    def bucket(target, starts, ends, index, own)
      until_now = [ ends, Time.current ].min
      overlapping = own.select { _1.started_at < until_now && (_1.ended_at.nil? || _1.ended_at > starts) }
      down = overlapping.sum { [ _1.ended_at || Time.current, until_now ].min - [ _1.started_at, starts ].max }.to_i
      state = if down.positive? then :down
      elsif checked_buckets[target.id].include?(index) then :up
      else :none
      end
      found = Bucket.new(starts_at: starts, ends_at: ends, state:, uptime: nil, down_seconds: down, reasons: overlapping.map(&:reason).uniq)
      state == :none ? found : found.with(uptime: (1 - down / length(found).to_f) * 100)
    end

    # How much of the bucket has passed: the current one is still running.
    def length(bucket)
      ([ bucket.ends_at, Time.current ].min - bucket.starts_at).clamp(1, nil)
    end
end
