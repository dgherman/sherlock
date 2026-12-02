require "test_helper"

class ShareTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as users(:alice)
  end

  test "members who aren't admins can share" do
    assert_not users(:alice).is_admin?
    get dashboard_path
    assert_select "a[href=?]", share_path
    get share_path
    assert_response :success
  end

  test "the card shows the buffer gained and the title, and carries everything it draws" do
    get share_path(range: "week", title: "RED freeleech")

    assert_select "svg[role=img]" do
      assert_select "text", text: "RED freeleech"
      assert_select "text", text: "+11.5 GiB", count: 2, message: "the total and Redacted's row: 12.5 GiB at 0.4 minus 1 GiB down"
      assert_select "image" do |images|
        assert images.all? { _1["href"].start_with?("data:image/png;base64,") }, "an SVG drawn as an image can't load anything"
      end
      assert_select "style", text: /url\(data:font\/woff2;base64,/
    end
  end

  test "a Gazelle style draws the trackers in a box and carries its background" do
    get share_path(range: "week", style: "postmod")

    assert_select "svg[role=img]" do
      assert_select "text", text: "Trackers"
      assert_select "image[href^='data:image/jpeg;base64,']", 1, "the wood, inside the card"
    end
    assert_select "input[type=radio][name=style][value=postmod][checked]"
  end

  test "a period that ends before it starts draws no card" do
    get share_path(from: 1.day.ago.strftime("%Y-%m-%dT%H:%M"), to: 2.days.ago.strftime("%Y-%m-%dT%H:%M"))
    assert_select "svg[role=img]", 0
    assert_select "p", text: "The period has to start before it ends."
  end
end
