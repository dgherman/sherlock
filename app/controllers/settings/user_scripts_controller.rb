# The user script in one place: setting it up in this browser, its messages, the trackers it sends and
# unlinking browsers. Each tracker's own settings link here.
class Settings::UserScriptsController < ApplicationController
  def show
    @connections = Current.user.connections.includes(:site).ordered.select(&:reported?)
  end
end
