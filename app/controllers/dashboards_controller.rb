class DashboardsController < ApplicationController
  def show
    @connections = Current.user.connections.includes(:site).ordered.to_a
    @range = History.normalize_range(params[:range] || Current.user.default_range)
    # Totals, upload share and upload per day leave out the trackers the user excluded from them.
    @counted, @excluded = @connections.partition(&:is_included_in_totals?)
    @patterns = Patterns.new(@counted)
    @refreshing = refreshing?
  end

  private
    # From "Update all trackers now" until every tracker it asked has answered, or two minutes at most.
    # Trackers it left for their hourly poll aren't waited for. Each poll morphs the page, so the spinner
    # stops on the morph after the last one.
    def refreshing?
      requested = session[:refresh_requested_at]&.then { Time.zone.at(_1) }
      return false unless requested && requested > 2.minutes.ago

      asked = session[:refresh_connection_ids].to_a
      @connections.any? { asked.include?(_1.id) && (_1.ok? || _1.failing?) && (_1.polled_at.nil? || _1.polled_at < requested) }
    end
end
