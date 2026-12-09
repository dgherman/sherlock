# The Status page: whether each checked site's website, tracker and IRC were up, by hour or by day.
# Every member sees every check an admin turned on; only admins get the links to change them.
class StatusesController < ApplicationController
  def show
    range = params[:range].presence_in(StatusHistory::RANGES.keys) || "24h"
    ends_at = Time.zone.iso8601(params[:ends_at]) if params[:ends_at].present?
    @history = StatusHistory.new(range:, ends_at:)
    @last_checked = StatusTarget.where(is_enabled: true).group(:site_id).maximum(:checked_at)
    @is_status_public = Site.exists?(is_status_public: true)
  rescue ArgumentError
    head :bad_request
  end
end
