# Sends one push to one channel right away. It doesn't count towards the hourly cap, so it has a limit of
# its own, per user: every user's pushes leave from this server and share its quota at ntfy.sh and Pushover.
class Settings::NotificationTestsController < ApplicationController
  rate_limit to: 5, within: 10.minutes, by: -> { Current.user.id },
    with: -> { redirect_to settings_notifications_path, alert: "Too many tests. Wait a few minutes and try again." }

  def create
    channel = Current.user.notification_channels.find_by!(kind: params[:channel_kind])
    if channel.deliver(title: "Sherlock test", message: "Status alerts reach this device.")
      redirect_to settings_notifications_path, notice: "Test sent."
    else
      redirect_to settings_notifications_path, alert: channel.last_error
    end
  end
end
