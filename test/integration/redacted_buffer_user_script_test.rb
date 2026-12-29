require "test_helper"
require "open3"

# The buffer the user script shows on Redacted (app/views/user_scripts/parsers/_redacted_buffer.js.erb).
class RedactedBufferUserScriptTest < ActionDispatch::IntegrationTest
  GIB = 1024**3

  test "the script runs on Redacted without taking reports from it" do
    host! Rails.configuration.x.app_host
    get user_script_path
    assert_includes response.body, "// @match        https://redacted.sh/*\n"
    assert_not_includes response.body, %("redacted": {), "no parser, so there's nothing to report with"
  end

  test "the settings show both features, and the buffer starts off" do
    sign_in_as users(:alice)
    get settings_user_script_path
    assert_select "#send h2", "Send stats to Sherlock"
    assert_select "#show h2", "Show stats on the tracker"
    assert_select "#show [data-user-script-buffer][aria-checked=false][disabled]"
  end

  test "the script's link opens the member's own tracker page, or how to add it" do
    sign_in_as users(:alice)
    get "/trackers/redacted"
    assert_redirected_to connection_path(connections(:alice_redacted))

    users(:alice).connections.where(site: sites(:redacted)).destroy_all
    get "/trackers/redacted"
    assert_redirected_to settings_tracker_path("redacted")
  end

  test "the script counts the same buffer as Sherlock" do
    # Uploaded and downloaded in GiB, and the required ratio: each side of the brackets, seeding all,
    # some or nothing, and already below the requirement.
    cases = [ [ 147.73, 58.99, 0.3 ], [ 577.59, 27.09, 0.05 ], [ 143_363, 237_262, 0.6 ], [ 10, 20, 0.05 ], [ 12, 25, 0.15 ],
      [ 16, 6, 0.15 ], [ 1, 2, 0 ], [ 100, 200, 0.6 ], [ 30, 70, 0.45 ], [ 5, 4.99, 0 ], [ 0, 0, 0 ], [ 55, 99.9, 0.5 ] ]
      .map { |up, down, required| [ (up * GIB).to_i, (down * GIB).to_i, required ] }

    expected = cases.map do |uploaded, downloaded, required_ratio|
      RequiredRatio.for(sites(:redacted), uploaded:, downloaded:, required_ratio:, seeding: nil, snatched: nil).buffer
    end
    cases.zip(expected, script_buffers(cases)).each do |stats, sherlock, script|
      assert_in_delta sherlock, script, 1024, stats.inspect
    end
  end

  test "sizes read like Redacted's, with a third decimal from 1 TB" do
    sizes = [ 0, 512, 187.23 * GIB, 1023.5 * GIB, 1.637 * 1024 * GIB, -15.779 * 1024 * GIB ]
    assert_equal [ "0 B", "512 B", "187.23 GB", "1023.50 GB", "1.637 TB", "−15.779 TB" ], run_script("#{sizes.to_json}.map(size)")
  end

  test "freeleech and neutral leech don't use up the buffer, and other labels do" do
    labels = [ [ "tl_free", "Freeleech!" ], [ "tl_free tl_personal", "Personal Freeleech!" ], [ "tl_free tl_neutral", "Neutral Leech!" ],
      [ "tl_renamed", "Freeleech!" ], [ "tl_approved tl_lossy_web", "Lossy WEB Approved" ] ]

    assert_equal [ true, true, true, true, false ], run_script(<<~JS)
      #{labels.to_json}.map(([css, text]) => notCounted({
        querySelectorAll: () => [{ textContent: text, classList: { contains: (name) => css.split(" ").includes(name) } }],
      }))
    JS
  end

  private
    def script_buffers(cases) = run_script("#{cases.to_json}.map((stats) => requiredRatioBuffer(...stats))")

    def run_script(expression)
      partial = ApplicationController.render(partial: "user_scripts/parsers/redacted_buffer", formats: [ :js ])
      output, status = Open3.capture2e("node", "-e", "#{partial}\nconst answer = #{expression}\nconsole.log(JSON.stringify(answer))")
      assert status.success?, output
      JSON.parse(output)
    end
end
