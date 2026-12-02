# Where alerts go, one class per kind of NotificationChannel. Each answers
# #deliver(channel, title:, message:, priority:, url:) or raises one of the errors below, and says with
# .configured? whether this instance can use it. Messages are shown on the settings page and saved, so
# they must never contain a key.
module Notifiers
  # The service refused the message as it is: a wrong key or device. Sending it again won't help, so the
  # channel stops until the user saves it again.
  class Refused < StandardError; end

  # How much of a quota every user's alerts share, since they all leave from this server: the Pushover app
  # token's month, or the day ntfy.sh allows this server's address.
  Usage = Data.define(:used, :limit, :resets_at)

  def self.classes
    { "pushover" => Pushover, "ntfy" => Ntfy }
  end

  def self.for(channel)
    classes.fetch(channel.kind).new
  end

  def self.configured_kinds
    classes.select { _2.configured? }.keys
  end
end
