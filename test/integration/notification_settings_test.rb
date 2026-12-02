require "test_helper"

class NotificationSettingsTest < ActionDispatch::IntegrationTest
  setup { Rails.configuration.x.pushover_app_token = "a" * 30 }
  teardown { Rails.configuration.x.pushover_app_token = nil }

  test "members set up their own channels, and only reach ntfy servers at public addresses" do
    sign_in_as users(:alice)
    get settings_notifications_path
    assert_response :success
    patch settings_notifications_channel_path(:ntfy), params: { notification_channel: { server_url: "http://10.0.0.5", credential: "sherlock-alice" } }
    assert_equal [ users(:alice).id ], NotificationChannel.pluck(:user_id)

    stub_tracker_post([ 200, "{}" ]) do |requests|
      post settings_notifications_channel_test_path(:ntfy)
      assert_not requests.sole[:local]
    end
  end

  test "the key is saved encrypted and never shown again, and a refused one stops the channel" do
    key = "uQiRzpo4DXghDmr9QzzfQu27cmVRsG"
    sign_in_as users(:admin)
    patch settings_notifications_channel_path(:pushover), params: { notification_channel: { credential: key, device: "" } }
    follow_redirect!
    assert_not_includes response.body, key
    assert_not_includes NotificationChannel.connection.select_value("SELECT credential FROM notification_channels"), key

    patch settings_notifications_channel_path(:pushover), params: { notification_channel: { credential: "", device: "iphone" } }
    assert_equal [ key, "iphone" ], users(:admin).notification_channels.sole.slice(:credential, :device).values, "an empty key field keeps the saved key"

    stub_tracker_post([ 400, %({"user":"invalid","errors":["user identifier is invalid"],"status":0}) ]) do |requests|
      post settings_notifications_channel_test_path(:pushover)
      assert_equal "pushover", requests.sole[:service]
      assert_equal key, requests.sole[:body][:user]
    end
    follow_redirect!
    assert_includes response.body, "Pushover refused the user key."
    assert_not users(:admin).notification_channels.sole.is_enabled?
  end

  test "ntfy keeps the topic and token like keys, posts to the admin's own server, and a refused token stops it" do
    topic = "sherlock-q8v2m1x7k4p9z3w6"
    token = "tk_" + "a1b2c3" * 4 + "d4e5f"
    sign_in_as users(:admin)
    get settings_notifications_path
    assert_select "input[name='notification_channel[server_url]'][value='https://ntfy.sh']"

    patch settings_notifications_channel_path(:ntfy), params: { notification_channel: { server_url: " http://10.0.0.5:8080/ ", credential: topic, access_token: token } }
    follow_redirect!
    assert_includes response.body, "10.0.0.5 with a token"
    [ topic, token ].each { assert_not_includes response.body, _1 }
    stored = NotificationChannel.connection.select_one("SELECT credential, access_token FROM notification_channels WHERE kind = 'ntfy'")
    [ topic, token ].each { assert_not_includes stored.values.join, _1 }

    patch settings_notifications_channel_path(:ntfy), params: { notification_channel: { server_url: "http://10.0.0.5:8080", credential: "", access_token: "" } }
    channel = users(:admin).notification_channels.ntfy.sole
    assert_equal [ topic, token ], [ channel.credential, channel.access_token ], "empty fields keep the saved topic and token"

    stub_tracker_post([ 200, "{}" ]) do |requests|
      assert channel.deliver(title: "Redacted website is back up", message: "Up after 20m.", priority: -1, url: "https://example.com/status")
      request = requests.sole
      assert_equal [ "http://10.0.0.5:8080/", true, "ntfy" ], [ request[:uri].to_s, request[:local], request[:service] ]
      assert_equal({ topic:, title: "Redacted website is back up", message: "Up after 20m.", priority: 2, click: "https://example.com/status" }, request[:body])
      assert_equal "Bearer #{token}", request[:headers]["Authorization"]
    end

    stub_tracker_post([ 401, %({"code":40101,"http":401,"error":"unauthorized"}) ]) do
      post settings_notifications_channel_test_path(:ntfy)
    end
    follow_redirect!
    assert_includes response.body, "ntfy refused the access token for this topic."
    assert_not channel.reload.is_enabled?

    patch settings_notifications_channel_path(:ntfy), params: { notification_channel: { server_url: "https://ntfy.sh", credential: "", access_token: "", remove_access_token: "1" } }
    assert_equal [ "https://ntfy.sh", topic, nil, true ], channel.reload.slice(:server_url, :credential, :access_token, :is_enabled).values
  end

  test "admins see how much of ntfy.sh's and Pushover's limits this server used" do
    sign_in_as users(:admin)
    ntfy = %({"limits":{"basis":"ip","messages":250},"stats":{"messages":240,"messages_remaining":10,"reset_at":#{3.hours.from_now.to_i}}})
    pushover = %({"limit":10000,"remaining":7496,"reset":#{5.days.from_now.to_i},"status":1})
    stub_tracker({ "/v1/account" => [ 200, ntfy ], "/1/apps/limits.json" => [ 200, pushover ] }) do |requests|
      get admin_notification_usage_path
      assert_equal [ "https://api.pushover.net/1/apps/limits.json?token=#{"a" * 30}", "https://ntfy.sh/v1/account" ], requests.map { _1[:uri].to_s }
    end
    assert_select "[role=progressbar][aria-valuenow='240'][aria-valuemax='250'] .bg-down"
    assert_select "[role=progressbar][aria-valuenow='2504'][aria-valuemax='10000'] .bg-up"
    assert_includes response.body, "2,504 of 10,000"
    assert_not_includes response.body, "a" * 30

    stub_tracker({ "/v1/account" => [ 500, "" ], "/1/apps/limits.json" => [ 200, "<html>" ] }) { get admin_notification_usage_path }
    assert_select "p.text-down", text: "ntfy.sh answered 500."
    assert_select "p.text-down", text: "Pushover sent an answer Sherlock can't read."
  end

  test "following checks only takes ones that are on" do
    on = sites(:redacted).status_targets.create!(kind: :website, url: "https://redacted.sh", is_enabled: true)
    off = sites(:redacted).status_targets.create!(kind: :tracker, url: "https://flacsfor.me/announce")
    sign_in_as users(:admin)
    patch settings_notifications_path, params: { user: { alert_up_after: 1800, alert_down_after: 0, alert_max_per_hour: 3, status_target_ids: [ "", on.id, off.id ] } }
    assert_equal [ on.id ], users(:admin).status_alerts.pluck(:status_target_id)
    assert_equal 1800, users(:admin).reload.alert_up_after

    patch settings_notifications_path, params: { user: { status_target_ids: [ "" ] } }
    assert_empty users(:admin).status_alerts
  end
end
