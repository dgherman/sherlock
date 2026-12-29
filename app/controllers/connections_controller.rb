class ConnectionsController < ApplicationController
  def show
    return redirect_to_tracker(params[:id]) unless params[:id].match?(/\A\d+\z/)

    @connection = Current.user.connections.find(params[:id])
    @history = @connection.history(params[:range] || Current.user.default_range)
    @patterns = Patterns.new(@connection)
  end

  private
    # /trackers/redacted, which the user script links to: it doesn't know the member's connection id.
    def redirect_to_tracker(slug)
      connection = Current.user.connections.joins(:site).find_by(sites: { slug: })
      redirect_to connection ? connection_path(connection) : settings_tracker_path(slug)
    end
end
