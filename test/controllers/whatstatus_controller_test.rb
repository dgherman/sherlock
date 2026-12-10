require "test_helper"

class WhatstatusControllerTest < ActionDispatch::IntegrationTest
  test "the apex host gets the Status page and the old WhatStatus page under /about, the app host gets Sherlock" do
    host! "whatstatus.info"
    get root_path
    assert_response :success
    assert_select "title", text: "Tracker status · WhatStatus"

    get "/about"
    assert_response :success
    assert_select "title", text: "About · WhatStatus"
    assert_select "link[rel=icon][href='/favicon.png']"
    assert_includes response.body, "WhatStatus.info"
    assert_includes response.body, "/session/new"
    assert_not_includes response.body, "/releases/tag/"

    host! "app.whatstatus.info"
    get root_path
    assert_not_includes response.body, "WhatStatus"
    follow_redirect! while response.redirect?
    assert_includes response.body, "#{Rails.configuration.x.source_url}/releases/tag/#{Rails.configuration.x.version}"

    get "/about"
    assert_response :not_found
  end

  test "anyone sees the checks that are on for sites an admin put on the page, without their URLs" do
    redacted = sites(:redacted)
    on = redacted.status_targets.create!(kind: :website, url: "https://redacted.sh/secret-path", is_enabled: true, checked_at: 5.minutes.ago)
    on.update_columns(state: "up")
    on.incidents.create!(started_at: 2.hours.ago, ended_at: 1.hour.ago, reason: :service)
    redacted.status_targets.create!(kind: :irc, url: "ircs://irc.redacted.sh:6697")
    sites(:orpheus).status_targets.create!(kind: :website, url: "https://orpheus.network/hidden-path", is_enabled: true)

    host! "whatstatus.info"
    get root_path
    assert_select "p", text: "No tracker is on this page yet."
    assert_not_includes response.body, "0 trackers"

    sign_in_as users(:admin)
    patch admin_site_path(redacted), params: { site: { is_status_public: true } }
    assert redacted.reload.is_status_public?
    get root_path
    assert_select "a[href='http://#{Rails.configuration.x.app_host}/dashboard']", text: /Open Sherlock/
    delete session_path

    get root_path
    assert_response :success
    assert_select "summary p", text: "Redacted"
    assert_select "summary", text: /Up/
    assert_select "[role=img][aria-label*='down 1h']"
    assert_select "span", text: "IRC", count: 0
    assert_not_includes response.body, "Orpheus"
    assert_not_includes response.body, "secret-path"
    assert_select "a[href^='/admin']", count: 0
    assert_select "a[href='http://#{Rails.configuration.x.app_host}/settings/notifications']", text: /Set up alerts/
    assert_select "a[href='http://#{Rails.configuration.x.app_host}/session/new']", text: /Sign in to Sherlock/
  end

  test "only admins put sites on the public page" do
    sign_in_as users(:alice)
    patch admin_site_path(sites(:redacted)), params: { site: { is_status_public: true } }
    assert_not sites(:redacted).reload.is_status_public?
  end
end
