# How close this server is to ntfy.sh's and Pushover's limits, asked live. Admin → Settings loads it
# lazily, so the page doesn't wait on either service.
class Admin::NotificationUsagesController < Admin::BaseController
  def show
    @usages = Notifiers.classes.values.select(&:configured?).index_with do |notifier|
      notifier.usage
    rescue Engines::Error => error
      error
    end
    render layout: false
  end
end
