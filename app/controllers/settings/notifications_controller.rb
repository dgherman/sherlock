# Where alerts go, when to send them and which checks to follow. Each channel has its own form
# (Settings::NotificationChannelsController), since its key is never shown again.
class Settings::NotificationsController < ApplicationController
  def show
    @channels = Current.user.notification_channels.index_by(&:kind)
    @targets = StatusTarget.where(is_enabled: true).includes(:site).in_kind_order.group_by(&:site).sort_by { _1.first.name }
    @followed = Current.user.status_alerts.pluck(:status_target_id).to_set
  end

  def update
    attributes = params.expect(user: [ :alert_down_after, :alert_up_after, :alert_max_per_hour, status_target_ids: [] ])
    ids = StatusTarget.where(is_enabled: true, id: attributes.delete(:status_target_ids)).ids
    User.transaction do
      Current.user.update!(attributes)
      Current.user.status_alerts.where.not(status_target_id: ids).delete_all
      # New followers start as told "up" now, so an outage already going on is pushed once it's due.
      (ids - Current.user.status_alerts.pluck(:status_target_id)).each { Current.user.status_alerts.create!(status_target_id: _1) }
    end
    redirect_to settings_notifications_path, notice: "Alerts saved."
  end
end
