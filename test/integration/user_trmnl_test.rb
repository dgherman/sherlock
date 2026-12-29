require "test_helper"

class UserTrmnlTest < ActionDispatch::IntegrationTest
  test "a token reads only its own user's trackers, in their units, and leaves out what isn't known" do
    connections(:bob_redacted).snapshots.create!(uploaded: 777, downloaded: 1)
    token = users(:alice).regenerate_trmnl_token!

    get users_trmnl_path, headers: { "Authorization" => "Bearer #{token}" }

    assert_response :success
    assert_equal "15 GiB", json["total_uploaded"]
    assert_equal "31.5 GiB", json["total_buffer"], "15 GiB up runs out at 37.5 GiB down, at 0.4"
    tracker = json["trackers"].sole
    assert_equal [ "Redacted", "2.50", nil ], tracker.values_at("name", "ratio", "problem")
    assert_match %r{\Ahttp://www.example.com/assets/sites/redacted-\h+\.png\z}, tracker["icon"]
    assert_equal "GiB", json["upload_per_day"]["unit"]
    assert_equal 5.0, json["upload_per_day"]["days"].sum(&:last)
    assert_not_includes response.body, "alice_red"
    assert_not_includes response.body, "alice-secret-key"

    users(:alice).update!(byte_unit: "si", is_tracker_name_short: true)
    get users_trmnl_path, headers: { "Authorization" => "Bearer #{token}" }
    assert_equal "16.1 GB", json["total_uploaded"]
    assert_equal sites(:redacted).short_name, json["trackers"].sole["name"]
  end

  test "totals leave out trackers the user excluded, and a tracker that needs something says so" do
    connections(:alice_redacted).update!(is_included_in_totals: false, status: "needs_key")
    get users_trmnl_path, headers: { "Authorization" => "Bearer #{users(:alice).regenerate_trmnl_token!}" }

    assert_nil json["total_buffer"], "not known is null, not 0"
    assert_nil json["upload_per_day"]
    assert_equal "Needs key", json["trackers"].sole["problem"]
  end

  test "the time of the last update has its date once it's not from today" do
    token = users(:alice).regenerate_trmnl_token!
    polled_at = Time.current.change(hour: 9, min: 5)
    connections(:alice_redacted).update!(polled_at:)

    travel_to polled_at + 1.hour do
      get users_trmnl_path, headers: { "Authorization" => "Bearer #{token}" }
      assert_equal "09:05", json["updated_at"]
    end
    travel_to polled_at + 1.day do
      get users_trmnl_path, headers: { "Authorization" => "Bearer #{token}" }
      assert_equal polled_at.strftime("%-d %b, 09:05"), json["updated_at"]
    end
  end

  test "a member without trackers gets an empty screen" do
    get users_trmnl_path, headers: { "Authorization" => "Bearer #{users(:newbie).regenerate_trmnl_token!}" }
    assert_response :success
    assert_equal [], json["trackers"]
  end

  test "the TRMNL and Prometheus tokens don't open each other's endpoint, and revoking one keeps the other" do
    alice = users(:alice)
    metrics, trmnl = alice.regenerate_metrics_token!, alice.regenerate_trmnl_token!

    [ nil, "Bearer nope", "Bearer #{metrics}" ].each do |header|
      get users_trmnl_path, headers: { "Authorization" => header }.compact
      assert_response :unauthorized, header.inspect
    end
    get users_metrics_path, headers: { "Authorization" => "Bearer #{trmnl}" }
    assert_response :unauthorized

    sign_in_as alice
    delete settings_developer_trmnl_token_path
    get users_trmnl_path, headers: { "Authorization" => "Bearer #{trmnl}" }
    assert_response :unauthorized
    get users_metrics_path, headers: { "Authorization" => "Bearer #{metrics}" }
    assert_response :success
  end

  test "the token is shown once, when it's made" do
    sign_in_as users(:alice)
    post settings_developer_trmnl_token_path
    token = response.body[/sherlock_trmnl_\w{32}/]
    assert token

    get settings_developer_path
    assert_not_includes response.body, token
    get users_trmnl_path, headers: { "Authorization" => "Bearer #{token}" }
    assert_response :success
  end

  test "the demo token shows made-up stats up to today, and nobody's own" do
    get users_trmnl_path, headers: { "Authorization" => "Bearer demo" }

    assert_response :success
    assert_equal Time.zone.today.iso8601, json["upload_per_day"]["days"].last.first
    assert_empty json["trackers"].pluck("name") & Site.pluck(:name, :short_name).flatten, "no real trackers"
    assert_match %r{\Ahttp://www.example.com/assets/trmnl_demo/music-\h+\.svg\z}, json["trackers"].first["icon"]
  end

  private
    def json = response.parsed_body
end
