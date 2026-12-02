# Users who opted in and are on one tracker, ranked by net upload there: uploaded minus downloaded,
# gained in the last 24 hours, 7 or 30 days, or in total for all time. No required ratio, so it counts
# the same on every tracker. Each entry also has its rank one period earlier (24 hours earlier for all
# time). Shows the Sherlock username, never the tracker username.
class Leaderboard
  RANGES = %w[day week month all].freeze
  SIZE = 10

  Entry = Data.define(:user, :rank, :previous_rank, :uploaded, :downloaded) do
    def net_upload = uploaded - downloaded

    # Positive when the user moved up. nil when they weren't ranked before.
    def rank_change = previous_rank && previous_rank - rank
  end

  attr_reader :site, :range

  def self.normalize_range(range)
    RANGES.include?(range.to_s) ? range.to_s : "week"
  end

  def initialize(site:, range:, now: Time.current)
    @site = site
    @range = self.class.normalize_range(range)
    @now = now
  end

  def entries
    @entries ||= begin
      current = ranks(totals(at: @now))
      previous = ranks(totals(at: @now - (duration || 1.day)))
      users = User.where(id: current.keys).index_by(&:id)
      current.map { |user_id, (rank, *totals)| Entry.new(users[user_id], rank, previous[user_id]&.first, *totals) }
        .sort_by { [ _1.rank, _1.user.username ] }
    end
  end

  def top
    entries.first(SIZE)
  end

  def entry_for(user)
    entries.find { _1.user == user }
  end

  private
    def duration
      History::DURATIONS[range]
    end

    # { user_id => [uploaded, downloaded] } at a moment: the last snapshot then. For a period, minus the
    # last snapshot before it began, or the first one if the tracker was added during the period, so
    # adding a tracker doesn't count everything on it as gained.
    def totals(at:)
      since = duration && at - duration
      base = since ? <<~SQL : "CROSS JOIN LATERAL (SELECT 0 AS uploaded, 0 AS downloaded) base"
        LEFT JOIN LATERAL (
          SELECT s.uploaded, s.downloaded FROM snapshots s
          WHERE s.connection_id = c.id AND s.created_at <= :since ORDER BY s.created_at DESC LIMIT 1
        ) before ON true
        CROSS JOIN LATERAL (
          SELECT COALESCE(before.uploaded, s.uploaded) AS uploaded, COALESCE(before.downloaded, s.downloaded) AS downloaded
          FROM snapshots s WHERE s.connection_id = c.id ORDER BY s.created_at LIMIT 1
        ) base
      SQL
      sql = <<~SQL
        SELECT c.user_id, latest.uploaded - base.uploaded, latest.downloaded - base.downloaded
        FROM connections c
        JOIN users u ON (u.id = c.user_id AND u.is_on_leaderboard AND NOT u.is_disabled)
        CROSS JOIN LATERAL (
          SELECT s.uploaded, s.downloaded FROM snapshots s
          WHERE s.connection_id = c.id AND s.created_at <= :at ORDER BY s.created_at DESC LIMIT 1
        ) latest
        #{base}
        -- A member who took their opt-in link off their tracker profile is off the leaderboard too.
        WHERE c.site_id = :site_id AND c.status <> 'needs_check'
      SQL
      Connection.connection.select_rows(Connection.sanitize_sql([ sql, { at:, since:, site_id: site.id } ]))
        .to_h { |user_id, uploaded, downloaded| [ user_id.to_i, [ uploaded.to_i, downloaded.to_i ] ] }
    end

    # { user_id => [rank, uploaded, downloaded] }, highest net upload first. Ties share a rank.
    def ranks(totals)
      rank = previous = nil
      totals.sort_by { |_, (uploaded, downloaded)| downloaded - uploaded }.each_with_index.to_h do |(user_id, values), index|
        net_upload = values[0] - values[1]
        rank = index + 1 unless net_upload == previous
        previous = net_upload
        [ user_id, [ rank, *values ] ]
      end
    end
end
