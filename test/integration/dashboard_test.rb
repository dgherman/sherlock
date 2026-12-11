require "test_helper"

class DashboardTest < ActionDispatch::IntegrationTest
  setup { sign_in_as users(:bob) }

  test "the dashboard shows a refresh as running until every tracker it asked has answered" do
    # Asked 5 minutes ago, so the refresh leaves it for the hourly poll and doesn't wait for it.
    users(:bob).connections.create!(site: sites(:orpheus), credential: "k", external_user_id: "9", external_username: "bob", polled_at: 5.minutes.ago)
    post refresh_path
    get dashboard_path
    assert_select "form[action='#{refresh_path}'] button[aria-busy=true][disabled]"
    assert_select ".is-refreshing"

    connections(:bob_redacted).update!(polled_at: Time.current)
    get dashboard_path
    assert_select "form[action='#{refresh_path}'] button[aria-busy=true]", 0
    assert_select ".is-refreshing", 0
  end

  test "a tracker left out of totals doesn't count in them, and counts again once put back" do
    redacted = connections(:bob_redacted).snapshots.create!(uploaded: 3.gigabytes, downloaded: 1.gigabyte)
    orpheus = users(:bob).connections.create!(site: sites(:orpheus), credential: "k", external_user_id: "9", external_username: "bob")
    orpheus.snapshots.create!(uploaded: 500.gigabytes, downloaded: 0)
    total = ->(name) { css_select(".eyebrow").find { _1.text == name }.next_element.at("[title]")["title"] }

    get dashboard_path
    assert_equal "#{503.gigabytes.to_fs(:delimited)} bytes", total.("Total uploaded")

    delete settings_connection_inclusion_path(orpheus)
    get dashboard_path
    assert_equal "#{3.gigabytes.to_fs(:delimited)} bytes", total.("Total uploaded")
    assert_equal "#{redacted.buffer.to_fs(:delimited)} bytes", total.("Total buffer")
    assert_select "p", text: "Totals leave out Orpheus."
    assert_select "a.card[href='#{connection_path(orpheus)}']", 1, "its card stays"

    post settings_connection_inclusion_path(orpheus)
    get dashboard_path
    assert_equal "#{503.gigabytes.to_fs(:delimited)} bytes", total.("Total uploaded")
  end

  test "the range picker sets the period of the buffer change on the cards" do
    orpheus = users(:bob).connections.create!(site: sites(:orpheus), credential: "k", external_user_id: "9", external_username: "bob")
    { 40.days.ago => 0, 20.days.ago => 1, 25.hours.ago => 9, Time.current => 10 }.each do |at, gib|
      orpheus.snapshots.create!(uploaded: gib.gigabytes, downloaded: 0, created_at: at)
    end
    change = ->(label) { css_select("a.card[href='#{connection_path(orpheus)}'] dt").find { _1.text == label }.next_element.at("[title]")["title"] }

    { "day" => [ "24 hours", 1 ], "week" => [ "7 days", 9 ], "month" => [ "30 days", 10 ] }.each do |range, (label, gib)|
      get dashboard_path(range:)
      assert_equal "#{gib.gigabytes.to_fs(:delimited)} bytes", change.(label), range
      assert_select ".eyebrow", text: "Buffer, last #{label}"
    end
  end

  test "charts carry the outages of the user's own trackers unless they turned them off" do
    freeze_time
    website = sites(:redacted).status_targets.create!(kind: :website)
    website.incidents.create!(reason: :connectivity, started_at: 2.days.ago, ended_at: 2.days.ago + 1.hour)
    sites(:orpheus).status_targets.create!(kind: :website).incidents.create!(reason: :connectivity, started_at: 1.day.ago)
    outages = -> { css_select("[data-chart-outages-value]").map { JSON.parse(_1["data-chart-outages-value"]) }.uniq }

    get connection_path(connections(:bob_redacted), range: "week")
    assert_equal [ [ { "name" => "Redacted", "what" => "Website", "from" => 2.days.ago.iso8601, "to" => (2.days.ago + 1.hour).iso8601 } ] ],
      outages.(), "bob doesn't track Orpheus"
    get connection_path(connections(:bob_redacted), range: "day")
    assert_equal [ [] ], outages.(), "the outage was before the range"

    patch settings_preferences_path, params: { user: { is_chart_outages_shown: "0" } }
    get connection_path(connections(:bob_redacted), range: "week")
    assert_equal [ [] ], outages.()
  end

  test "admins see a newer version until they close it for that version, members never do" do
    running = Rails.configuration.x.version
    Rails.configuration.x.version = "v1.0.9"
    InstanceSetting.current.update!(is_update_check_enabled: true, latest_version: "v1.0.10")
    get dashboard_path
    assert_select "p", text: "Sherlock v1.0.10 is out", count: 0, message: "bob isn't an admin"

    sign_in_as users(:admin)
    get dashboard_path
    assert_select "p", text: "Sherlock v1.0.10 is out"

    post dismissals_path, params: { notice: "update" }
    get dashboard_path
    assert_select "p", text: "Sherlock v1.0.10 is out", count: 0

    InstanceSetting.current.update!(latest_version: "v1.1.0")
    get dashboard_path
    assert_select "p", text: "Sherlock v1.1.0 is out", message: "closing lasts until the next version"

    InstanceSetting.current.update!(is_update_check_enabled: false)
    get dashboard_path
    assert_select "p", text: "Sherlock v1.1.0 is out", count: 0, message: "nothing while checks are off"

    InstanceSetting.current.update!(is_update_check_enabled: true, latest_version: "v1.0.9")
    get dashboard_path
    assert_select "p", text: /is out/, count: 0, message: "nothing when it runs the newest version"
  ensure
    Rails.configuration.x.version = running
  end

  test "a refresh stops showing as running after two minutes" do
    post refresh_path
    travel 3.minutes
    get dashboard_path
    assert_select "form[action='#{refresh_path}'] button[aria-busy=true]", 0
  end

  test "a new tracker says the charts fill in, a paused one says why nothing updates, and nobody is left without a next step" do
    sign_in_as users(:alice)
    get dashboard_path
    assert_select "p", text: "Your first numbers are in", count: 0, message: "alice has tracked for 3 days"

    connections(:alice_redacted).snapshots.update_all(created_at: 2.hours.ago)
    sites(:redacted).pause!(:admin)
    get dashboard_path
    assert_select "p", text: "Your first numbers are in"
    assert_select "p", text: "Redacted is paused on this Sherlock"

    # The tracker's own page shows the same notices; an admin's dashboard shows their setup first.
    users(:alice).update!(is_admin: true)
    get connection_path(connections(:alice_redacted))
    assert_select "form[action='#{admin_site_pause_path(sites(:redacted))}'] button", text: "Resume"
    sites(:redacted).resume!
    sites(:redacted).pause!(:rate_limited, 1.hour)
    get connection_path(connections(:alice_redacted))
    assert_select "p", text: "Redacted is paused on this Sherlock"
    assert_select "form[action='#{admin_site_pause_path(sites(:redacted))}']", count: 0, message: "a timed pause ends on its own"
    users(:alice).update!(is_admin: false)

    # While the site's checks see it down, a pause for errors says the tracker is down, IRC alone doesn't.
    sites(:redacted).resume!
    sites(:redacted).pause!(:errors, 1.hour)
    irc = sites(:redacted).status_targets.create!(kind: :irc, url: "ircs://irc.example.net:6697", is_enabled: true)
    irc.incidents.create!(started_at: 1.hour.ago, reason: "connectivity")
    get dashboard_path
    assert_select "p", text: "Redacted is paused on this Sherlock"
    website = sites(:redacted).status_targets.create!(kind: :website, url: "https://redacted.sh", is_enabled: true)
    website.incidents.create!(started_at: 2.hours.ago, reason: "connectivity")
    get dashboard_path
    assert_select "p", text: /\ARedacted has been down since .*\d\d:\d\d\z/
    assert_select "p", text: "Redacted is paused on this Sherlock", count: 0

    post dismissals_path, params: { notice: "first_numbers" }
    get dashboard_path
    assert_select "p", text: "Your first numbers are in", count: 0, message: "dismissed for good"
    post dismissals_path, params: { notice: "anything_else" }
    assert_response :unprocessable_entity

    user = User.create!(username: "newcomer", password: "correct-horse-battery", time_zone: "UTC", invited_by_user: users(:alice),
      tracker_rules_accepted_at: Time.current, onboarding_completed_at: Time.current)
    sign_in_as user
    Site.update_all(availability: "off")
    get dashboard_path
    assert_select "p", text: "No trackers are open to you yet"
    assert_select "a.btn-primary[href='#{tracker_selection_path}']", count: 0
    get tracker_selection_path
    assert_select "p", text: /No trackers are open to you/
  end
end
