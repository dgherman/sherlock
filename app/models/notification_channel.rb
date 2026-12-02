# Where one user gets alerts, one per kind (Pushover or ntfy). The key, or ntfy's topic and access token,
# is encrypted and never shown again: replacing it means typing a new one.
class NotificationChannel < ApplicationRecord
  enum :kind, { pushover: "pushover", ntfy: "ntfy" }

  belongs_to :user

  encrypts :credential, :access_token

  normalizes :credential, :device, :access_token, with: -> { _1.strip.presence }
  normalizes :server_url, with: -> { _1.strip.chomp("/").presence }

  validates :credential, presence: true
  validates :credential, format: { with: Notifiers::Pushover::USER_KEY, message: "is 30 letters and numbers" }, if: :pushover?
  validates :device, format: { with: /\A[A-Za-z0-9_-]{1,25}\z/, message: "can use up to 25 letters, numbers, dashes and underscores" }, allow_nil: true
  with_options if: :ntfy? do
    validates :credential, format: { with: Notifiers::Ntfy::TOPIC, message: "can use up to 64 letters, numbers, dashes and underscores" }
    validates :server_url, format: { with: %r{\Ahttps?://[^\s/]+[^\s]*\z}, message: "must start with http:// or https://" }, length: { maximum: 300 }
    validates :access_token, format: { with: Notifiers::Ntfy::ACCESS_TOKEN, message: "starts with tk_" }, allow_nil: true
  end

  # Channels Sherlock sends to: on, and of a kind this instance is set up for.
  scope :deliverable, -> { where(is_enabled: true, kind: Notifiers.configured_kinds) }

  # Sends one message and says whether it went through. A refused key or device turns the channel off,
  # since sending again won't help. Anything else stays in last_error, and the next push tries again.
  def deliver(title:, message:, priority: 0, url: nil)
    Notifiers.for(self).deliver(self, title:, message:, priority:, url:)
    update!(last_delivered_at: Time.current, last_error: nil)
    delivered("sent")
  rescue Notifiers::Refused => error
    update!(is_enabled: false, last_error: error.message)
    delivered("refused")
  rescue Engines::Error => error
    update!(last_error: error.message.truncate(300))
    delivered("failed")
  end

  private
    def delivered(result)
      Rails.event.notify("notification.delivered", channel: kind, result:)
      result == "sent"
    end
end
