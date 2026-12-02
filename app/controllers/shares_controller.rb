class SharesController < ApplicationController
  PRESETS = %w[day week month].freeze
  WIDTH, HEIGHT = 1200, 630
  # More rows than this get too small to read on the card.
  MAX_TRACKERS = 10
  TITLE_LENGTH = 60

  def show
    @connections = Current.user.connections.includes(:site).ordered.to_a
    selected = Array(params[:ids]).map(&:to_i)
    @selected = selected.any? ? @connections.select { selected.include?(_1.id) } : @connections.first(MAX_TRACKERS)
    @preset = params[:range].presence_in(PRESETS) || ("week" unless params[:from] || params[:to])
    @to = (time_param(:to) unless @preset) || Time.current
    @from = (time_param(:from) unless @preset) || @to - History::DURATIONS[@preset || "week"]
    if @from < @to
      @recap = Recap.new(@selected.first(MAX_TRACKERS), from: @from, to: @to)
      # Each tracker's gain in the period, shown in the picker before it's on the card.
      @gains = Recap.new(@connections, from: @from, to: @to).trackers.to_h { [ _1.connection, _1.buffer ] }
    end
    @title = params[:title].to_s.squish.first(TITLE_LENGTH)
    @style = params[:style].presence_in(SharesHelper::CARD_STYLES.keys) || (Current.user.theme_dark? ? "sherlock_dark" : "sherlock")
  end

  private
    # A datetime-local value in the user's time zone. Blank or impossible dates fall back to the default.
    def time_param(key)
      Time.zone.parse(params[key].to_s)
    rescue ArgumentError
      nil
    end
end
