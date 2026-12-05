class LeaderboardsController < ApplicationController
  # Only the trackers the user is on and may use, so nobody learns who else uses a tracker they aren't on.
  # Not those whose members' stats come from the user script, which they could have changed before sending.
  def show
    available = Site.available_to(Current.user).where.not(key_owner: :user_script).ids
    @sites = Current.user.connections.includes(:site).ordered.map(&:site).select { available.include?(_1.id) }
    @site = @sites.find { _1.slug == params[:site] } || @sites.first
    @leaderboard = Leaderboard.new(site: @site, range: params[:range]) if @site
  end
end
