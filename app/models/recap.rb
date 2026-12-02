# What trackers gained between two times, for share cards. Each tracker counts from its last snapshot at
# or before from (its first one after, when tracking began later) to its last one at or before to, so
# the times it reports are the snapshots it used. A tracker without two snapshots in that span is left out.
class Recap
  # Most points a sparkline needs: a 30-day span has 720 hourly snapshots.
  SERIES_POINTS = 240

  Tracker = Data.define(:connection, :started_at, :ended_at, :uploaded, :downloaded, :buffer, :ratio_from, :ratio_to, :series)

  attr_reader :from, :to

  def initialize(connections, from:, to:)
    @connections, @from, @to = connections, from, to
  end

  def trackers
    @trackers ||= @connections.filter_map { tracker_for(_1) }
  end

  def buffer = trackers.sum(&:buffer)
  def started_at = trackers.map(&:started_at).min
  def ended_at = trackers.map(&:ended_at).max

  private
    def tracker_for(connection)
      first = connection.snapshots.where(created_at: ..from).order(created_at: :desc).first ||
        connection.snapshots.where(created_at: from..to).chronological.first
      last = connection.snapshots.where(created_at: ..to).order(created_at: :desc).first
      return if first.nil? || last.nil? || last.created_at <= first.created_at

      # At the required ratio at the end for the whole span, as History.change counts the 24-hour change.
      required_ratio = last.counted_required_ratio
      gained = ->(uploaded, downloaded) { Snapshot.buffer(uploaded - first.uploaded, downloaded - first.downloaded, required_ratio) }
      rows = connection.snapshots.where(created_at: first.created_at..last.created_at).chronological.pluck(:created_at, :uploaded, :downloaded)
      rows = [ rows.first, *rows.drop(1).each_slice(rows.size.fdiv(SERIES_POINTS).ceil).map(&:last) ]

      Tracker.new(
        connection:,
        started_at: first.created_at,
        ended_at: last.created_at,
        uploaded: last.uploaded - first.uploaded,
        downloaded: last.downloaded - first.downloaded,
        buffer: gained.(last.uploaded, last.downloaded),
        ratio_from: first.ratio,
        ratio_to: last.ratio,
        series: rows.map { |time, uploaded, downloaded| [ time, gained.(uploaded, downloaded) ] }
      )
    end
end
