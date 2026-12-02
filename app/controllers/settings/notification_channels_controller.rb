# One channel's key and settings, by kind (/settings/notifications/channels/ntfy). Saving turns the
# channel back on after the service refused it.
class Settings::NotificationChannelsController < ApplicationController
  def update
    return head :not_found unless NotificationChannel.kinds.key?(params[:kind])

    channel = Current.user.notification_channels.find_or_initialize_by(kind: params[:kind])
    attributes = params.expect(notification_channel: Notifiers.classes.fetch(channel.kind)::FIELDS)
    # An empty key or token field keeps the saved one, so the rest can change without typing it again.
    %i[credential access_token].each { attributes.delete(_1) if attributes.key?(_1) && attributes[_1].blank? && channel.persisted? }
    attributes[:access_token] = nil if attributes.delete(:remove_access_token) == "1"
    if channel.update(attributes.merge(is_enabled: true, last_error: nil))
      redirect_to settings_notifications_path, notice: "#{Notifiers.classes.fetch(channel.kind)::NAME} saved."
    else
      redirect_to settings_notifications_path, alert: channel.errors.full_messages.to_sentence
    end
  end

  def destroy
    channel = Current.user.notification_channels.find_by!(kind: params[:kind])
    channel.destroy!
    redirect_to settings_notifications_path, notice: "#{Notifiers.classes.fetch(channel.kind)::NAME} removed.", status: :see_other
  end
end
