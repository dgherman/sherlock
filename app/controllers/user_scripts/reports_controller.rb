# Stats a member's user script read on a tracker in their browser (app/views/user_scripts). The member
# could have changed the numbers before the script sent them, so they're saved as self-reported
# (Snapshot#source_user_script?).
class UserScripts::ReportsController < UserScripts::BaseController
  INTEGER_STATS = %i[uploaded downloaded seeding leeching snatched hit_and_runs uploads forum_posts torrent_comments].freeze
  DECIMAL_STATS = %i[ratio required_ratio bonus_points].freeze

  class InvalidReport < StandardError; end

  # Also says whether the script found history on the tracker (history_available), and answers what the
  # member chose for it, so the script asks about it or sends it (UserScripts::HistoriesController).
  # A report with only an error is the script saying it couldn't read the tracker, like after a redesign.
  # That and a refused report show on the tracker's settings until the next saved one.
  def create
    @site = script_site
    return answer(error: "Sherlock doesn't take reports for that tracker.", status: :not_found) unless @site
    return failed(params[:error].to_s.strip.first(200).presence || "The script couldn't read the tracker.") if params.key?(:error)

    saved = Connection.report!(user: @user, site: @site, stats:)
    connection = @user.connections.find_by!(site: @site)
    connection.update!(is_history_available: params[:history_available] == true) if params.key?(:history_available)
    answer(saved:, history: connection.history_import, history_needed: connection.history_needed?)
  rescue Engines::Error, InvalidReport => error
    failed(error.message, status: :unprocessable_entity)
  rescue ActiveRecord::RangeError
    failed("Those numbers are too large.", status: :unprocessable_entity)
  end

  private
    def failed(message, status: :ok)
      @user.connections.find_by(site: @site)&.then { _1.update!(error_message: message) if _1.reported? }
      answer(error: message, saved: false, status:)
    end

    def stats
      values = params.fetch(:stats, {}).permit(*INTEGER_STATS, *DECIMAL_STATS, :user_class)
      Engines::Stats.new(
        external_user_id: text(:user_id, 64), external_username: text(:username, 100),
        **INTEGER_STATS.index_with { number(values[_1]) { |value| Integer(value) } },
        **DECIMAL_STATS.index_with { number(values[_1]) { |value| BigDecimal(value).round(4) } },
        user_class: values[:user_class].to_s.strip.first(100).presence
      )
    end

    # nil stays nil: the tracker doesn't show it.
    def number(value)
      return if value.nil?

      yield(value.to_s).tap { raise InvalidReport, "Stats must be numbers of 0 or more." unless _1.finite? && !_1.negative? }
    rescue ArgumentError, TypeError, FloatDomainError
      raise InvalidReport, "Stats must be numbers."
    end

    def text(key, limit)
      params[key].to_s.strip.presence&.then { _1.length <= limit ? _1 : nil } || raise(InvalidReport, "The report has no #{key.to_s.humanize(capitalize: false)}.")
    end
end
