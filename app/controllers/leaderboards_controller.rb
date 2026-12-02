class LeaderboardsController < ApplicationController
  # Only the trackers the user is on and may use, so nobody learns who else uses a tracker they aren't on.
  def show
    available = Site.available_to(Current.user).ids
    @sites = Current.user.connections.includes(:site).ordered.map(&:site).select { available.include?(_1.id) }
    @site = @sites.find { _1.slug == params[:site] } || @sites.first
    @leaderboard = Leaderboard.new(site: @site, range: params[:range]) if @site
  end
end
