require "test_helper"

class AdminUsersTest < ActionDispatch::IntegrationTest
  test "the invite tree charts the last 30 days of new users, with quiet days as 0, and the running total up to now" do
    travel_to Time.utc(2026, 10, 28, 12) do
      User.where.not(id: users(:admin, :alice).map(&:id)).update_all(created_at: Time.current)
      users(:admin).update_columns(created_at: 3.days.ago, time_zone: "UTC")
      users(:alice).update_columns(created_at: 3.days.ago)
      others = User.count - 2

      sign_in_as users(:admin)
      get admin_users_path
      charts = css_select("[data-chart-points-value]").to_h { [ _1["data-chart-title-value"], JSON.parse(_1["data-chart-points-value"]).map { |point| point["value"] } ] }
      assert_equal [ 0 ] * 26 + [ 2, 0, 0, others ], charts["New users per day"]
      assert_equal [ 0 ] * 26 + [ 2, 2, 2, 2 + others, 2 + others ], charts["Users in total"]

      users(:admin).update_columns(created_at: 40.days.ago)
      get admin_users_path(range: "all")
      charts = css_select("[data-chart-points-value]").to_h { [ _1["data-chart-title-value"], JSON.parse(_1["data-chart-points-value"]).map { |point| point["value"] } ] }
      assert_equal [ 1 ] + [ 0 ] * 36 + [ 1, 0, 0, others ], charts["New users per day"]
    end
  end

  test "problems list who fails and who waits, the badge counts only who fails, and stopping one waits on its member" do
    connections(:alice_redacted).update!(status: :needs_check, error_message: "The Sherlock link isn't on your Redacted profile.")
    connections(:bob_redacted).update!(status: :failing, failure_count: 41, error_message: "Redacted returned HTTP 502.")

    sign_in_as users(:admin)
    get admin_problems_path
    assert_select ".nav-link[href='#{admin_users_path}'] span.num", text: "1"
    assert_select "section", count: 2
    failing, waiting = css_select("section")
    assert_match(/bob.*Redacted returned HTTP 502.*41 failed updates in a row/m, failing.text)
    assert_match(/alice.*Opt-in link isn't on their profile\./m, waiting.text)
    assert_select "form[action='#{admin_connection_stop_path(connections(:bob_redacted))}']"
    assert_select "form[action='#{admin_connection_stop_path(connections(:alice_redacted))}']", count: 0

    post admin_connection_stop_path(connections(:bob_redacted))
    assert_redirected_to admin_problems_path
    bob = connections(:bob_redacted).reload
    assert bob.needs_key?, "a member's own key waits for a new one"
    assert_equal "Stopped after 41 failed updates. Last error: Redacted returned HTTP 502. Fix it, then enter your API key again to start updating.", bob.error_message
    assert_not_includes Connection.pollable, bob
    follow_redirect!
    assert_select ".nav-link[href='#{admin_users_path}'] span.num", count: 0
    get admin_user_path(users(:bob))
    assert_select "li span.hint", text: "Stopped after 41 failed updates. Last error: Redacted returned HTTP 502."

    alice = connections(:alice_redacted)
    alice.update_columns(credential: nil, profile_code: "abcdefghij", status: "failing", failure_count: 3)
    post admin_connection_stop_path(alice)
    assert alice.reload.needs_check?, "a profile read with the instance key waits for Check again"
  end
end
