# ntfy alerts, on the public ntfy.sh or a server the admin runs. The topic goes in credential.
class AddNtfyToNotificationChannels < ActiveRecord::Migration[8.1]
  def change
    add_enum_value :notification_channel_kind, "ntfy"

    # The ntfy server, like https://ntfy.sh. Null for Pushover, which has only one.
    add_column :notification_channels, :server_url, :text
    # Encrypted: an ntfy access token for a protected topic. Null when the topic is open.
    add_column :notification_channels, :access_token, :text
    add_check_constraint :notification_channels, "server_url ~ '^https?://' AND char_length(server_url) <= 300",
      name: "notification_channels_server_url_format"
  end
end
