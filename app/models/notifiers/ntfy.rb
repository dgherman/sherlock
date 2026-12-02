# ntfy (https://docs.ntfy.sh/publish/), on the public ntfy.sh or the admin's own server. Needs nothing
# from the instance. The topic is the channel's credential: on ntfy.sh anyone who knows it can read the
# alerts, so it's kept like a key. An access token, for a protected topic, goes in the Authorization header.
class Notifiers::Ntfy
  DEFAULT_SERVER = "https://ntfy.sh"
  TOPIC = /\A[A-Za-z0-9_-]{1,64}\z/
  ACCESS_TOKEN = /\Atk_[A-Za-z0-9]{1,61}\z/
  NAME = "ntfy"
  ICON = "ntfy.svg"
  DESCRIPTION = "Alerts through ntfy.sh or your own ntfy server."
  # Admin → Settings, next to this server's usage at ntfy.sh.
  USAGE_LABEL = "ntfy.sh in the last day"
  USAGE_HINT = "Alerts to ntfy.sh count against this server's address, unless a topic has an access token. Users' own ntfy servers don't count."
  # What the settings form may change. The fields are in settings/notifications/_ntfy_fields.
  FIELDS = %i[server_url credential access_token remove_access_token].freeze
  # Pushover's -1 (quiet) and 0 (normal) on ntfy's 1 to 5 scale.
  PRIORITIES = { -1 => 2, 0 => 3 }.freeze

  def self.configured?
    true
  end

  # Today's messages from this server's address at ntfy.sh, which counts them per address unless a topic
  # has an access token. Each user's own server keeps its own count.
  def self.usage
    response = Engines::Http.get("#{DEFAULT_SERVER}/v1/account", site: nil, service: "ntfy")
    raise Engines::Error, "ntfy.sh answered #{response.code}." unless response.code.to_i == 200

    data = JSON.parse(response.body)
    stats = data.fetch("stats")
    Notifiers::Usage.new(used: stats.fetch("messages"), limit: data.fetch("limits").fetch("messages"), resets_at: Time.zone.at(stats.fetch("reset_at")))
  rescue JSON::ParserError, KeyError, TypeError
    raise Engines::Error, "ntfy.sh sent an answer Sherlock can't read."
  end

  def deliver(channel, title:, message:, priority: 0, url: nil)
    body = { topic: channel.credential, title: title.truncate(250), message: message.truncate(1024),
      priority: PRIORITIES.fetch(priority), click: url }.compact
    headers = channel.access_token ? { "Authorization" => "Bearer #{channel.access_token}" } : {}
    # The server is the admin's choice, so it may be on their own network, like their qui.
    response = Engines::Http.post("#{channel.server_url}/", body, headers, site: nil, local: channel.user.is_admin?, service: "ntfy")
    case response.code.to_i
    when 200..299 then nil
    when 429 then raise Engines::Error, "ntfy is holding back messages from this server for now."
    when 401, 403 then raise Notifiers::Refused, channel.access_token ? "ntfy refused the access token for this topic." : "This topic needs an access token."
    when 400..499 then raise Notifiers::Refused, "ntfy refused the message (#{response.code}). Check the server address."
    else raise Engines::Error, "ntfy answered #{response.code}."
    end
  end
end
