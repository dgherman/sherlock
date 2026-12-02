# One push sent to a user, counted for their hourly cap (User#alert_max_per_hour). Only ever added; a
# daily job deletes rows older than a day.
class NotificationDelivery < ApplicationRecord
  belongs_to :user

  def readonly?
    persisted? || super
  end
end
