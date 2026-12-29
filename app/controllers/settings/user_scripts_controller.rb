# The user script in one place: setting it up in this browser, unlinking browsers, and its two features,
# sending stats to Sherlock and showing the buffer on the tracker. Each tracker's own settings link here.
class Settings::UserScriptsController < ApplicationController
  def show
    @connections = Current.user.connections.includes(:site).ordered.select(&:reported?)
    @script_sites = Site.reported_by(Current.user).sort_by(&:name)
    @buffer_sites = Site.user_script_buffer.order(:name)
  end
end
