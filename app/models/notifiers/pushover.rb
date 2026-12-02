# Pushover (https://pushover.net/api). The instance's app token comes from PUSHOVER_APP_TOKEN, the user
# key from the channel. Both go in the body, never the URL.
class Notifiers::Pushover
  URL = "https://api.pushover.net/1/messages.json"
  USER_KEY = /\A[A-Za-z0-9]{30}\z/
  NAME = "Pushover"
  ICON = "pushover.svg"
  DESCRIPTION = "Alerts on your phone and desktop."
  # Admin → Settings, next to the app token's usage.
  USAGE_LABEL = "Pushover this month"
  USAGE_HINT = "Every user's Pushover alerts count against the app in PUSHOVER_APP_TOKEN."
  # Where the instance's app token comes from (config.x.pushover_app_token).
  ENV_VAR = "PUSHOVER_APP_TOKEN"
  # What the settings form may change. The fields are in settings/notifications/_pushover_fields.
  FIELDS = %i[credential device].freeze
  REFUSALS = {
    "token" => "Pushover refused the app token in PUSHOVER_APP_TOKEN.",
    "device" => "Pushover doesn't know that device.",
    "user" => "Pushover refused the user key."
  }.freeze

  def self.configured?
    Rails.configuration.x.pushover_app_token.present?
  end

  # The app token's messages this month (https://pushover.net/api#limits). The token goes in the URL here, as
  # Pushover asks; Engines::Http never logs or reports URLs.
  def self.usage
    response = Engines::Http.get("https://api.pushover.net/1/apps/limits.json?token=#{CGI.escape(Rails.configuration.x.pushover_app_token)}",
      site: nil, service: "pushover")
    raise Engines::Error, "Pushover answered #{response.code}." unless response.code.to_i == 200

    data = JSON.parse(response.body)
    Notifiers::Usage.new(used: data.fetch("limit") - data.fetch("remaining"), limit: data.fetch("limit"), resets_at: Time.zone.at(data.fetch("reset")))
  rescue JSON::ParserError, KeyError, TypeError
    raise Engines::Error, "Pushover sent an answer Sherlock can't read."
  end

  def deliver(channel, title:, message:, priority: 0, url: nil)
    raise Engines::Error, "PUSHOVER_APP_TOKEN isn't set." unless self.class.configured?

    body = { token: Rails.configuration.x.pushover_app_token, user: channel.credential, device: channel.device,
      title: title.truncate(250), message: message.truncate(1024), priority:, url:, url_title: ("Status" if url) }.compact
    response = Engines::Http.post(URL, body, site: nil, service: "pushover")
    case response.code.to_i
    when 200..299 then nil
    when 429 then raise Engines::Error, "Pushover's monthly message limit for this app is used up."
    when 400..499 then raise Notifiers::Refused, refusal(response.body)
    else raise Engines::Error, "Pushover answered #{response.code}."
    end
  end

  private
    # Pushover names the field it didn't accept, like {"user":"invalid"}. Its own wording isn't saved, in
    # case it ever repeats a key.
    def refusal(body)
      field = REFUSALS.keys.find { body.to_s.include?(%("#{_1}":)) }
      REFUSALS.fetch(field, "Pushover refused the message.")
    end
end
