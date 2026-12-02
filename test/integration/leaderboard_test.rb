require "test_helper"

class LeaderboardPageTest < ActionDispatch::IntegrationTest
  test "shows opted-in users on the same tracker by Sherlock username" do
    users(:alice).update!(is_on_leaderboard: true)
    sign_in_as users(:bob)

    get leaderboard_path(site: "redacted", range: "month")
    assert_response :success
    assert_select "td", text: "alice"
    assert_select "td", text: /bob/, count: 0
    assert_no_match(/alice_red/, response.body)
    assert_select "button", text: "Join"
  end

  test "a tracker you aren't on has no leaderboard for you" do
    users(:alice).update!(is_on_leaderboard: true)
    sign_in_as users(:newbie)
    users(:newbie).complete_onboarding!

    get leaderboard_path(site: "redacted")
    assert_response :success
    assert_select "td", text: "alice", count: 0
    assert_select "a", text: "Add tracker"
  end

  test "a tracker that's turned off has no leaderboard" do
    users(:alice).update!(is_on_leaderboard: true)
    sites(:redacted).update_columns(availability: "off")
    sign_in_as users(:bob)

    get leaderboard_path(site: "redacted")
    assert_response :success
    assert_select "td", text: "alice", count: 0
  end

  test "a new user is private until they choose otherwise" do
    assert_not User.create!(username: "fresh", password: "correct-horse-battery").is_on_leaderboard?
    sign_in_as users(:newbie)
    patch onboarding_preferences_path, params: { user: { time_zone: "UTC" } }
    assert_not users(:newbie).reload.is_on_leaderboard?
  end

  test "joining and leaving from settings" do
    sign_in_as users(:bob)

    patch settings_privacy_path, params: { user: { is_on_leaderboard: true } }
    assert users(:bob).reload.is_on_leaderboard?
    get settings_account_path
    assert_select "input[name='user[is_on_leaderboard]'][value='true'][checked]"

    patch settings_privacy_path, params: { user: { is_on_leaderboard: false } }
    assert_not users(:bob).reload.is_on_leaderboard?
  end

  test "onboarding asks, and leaving it off keeps the user off" do
    sign_in_as users(:newbie)
    get onboarding_preferences_path
    assert_select "input[name='user[is_on_leaderboard]'][value='false'][checked]"

    patch onboarding_preferences_path, params: { user: { time_zone: "UTC", is_on_leaderboard: "true" } }
    assert users(:newbie).reload.is_on_leaderboard?
  end
end
