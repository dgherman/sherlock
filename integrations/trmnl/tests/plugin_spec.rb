# Run with `trmnlp test`. stats.json is what Users::TrmnlsController answers.
RSpec.describe "Sherlock" do
  let(:stats) { JSON.parse(File.read(File.join(__dir__, "stats.json"))) }
  let(:mocks) { { "https://sherlock.example/users/trmnl" => { json: stats } } }
  let(:custom_fields) { { sherlock_url: "https://sherlock.example", api_token: "secret" } }

  it_behaves_like "a publishable recipe"

  %w[full half_horizontal half_vertical quadrant].each do |view|
    %w[og_png og_plus v2].each do |device|
      it "fits #{view} on #{device}" do
        screen = trmnl.render(view:, device:, mocks:, custom_fields:)
        expect(screen).to have_text(stats["total_buffer"].tr(" ", "\u00a0"))
        # Highcharts leaves a few empty pixels under its SVG.
        expect(screen).to have_no_overflow(except: ".highcharts-container")
        expect(screen).to have_no_problems
      end
    end
  end

  { og_plus: { landscape: false, portrait: true }, v2: { landscape: true, portrait: true } }.each do |device, orientations|
    orientations.each do |orientation, is_shown|
      it "#{is_shown ? "keeps" : "drops"} the chart with nine trackers on #{device} in #{orientation}" do
        stats["trackers"] = (stats["trackers"] * 2).first(9)
        screen = trmnl.render(device: device.to_s, orientation:, mocks:, custom_fields:)
        expect(screen.evaluate("document.querySelector(\".chart--tall\").checkVisibility()")).to be(is_shown)
        expect(screen).to have_no_text(/and \d+ more/i) if is_shown
        expect(screen).to have_no_overflow(except: ".highcharts-container")
        expect(screen).to have_no_problems
      end
    end
  end

  it "gives more than nine trackers the chart's room" do
    stats["trackers"] = (stats["trackers"] * 4).first(18)
    screen = trmnl.render(mocks:, custom_fields:)
    expect(screen).to have_no_text("Uploaded per day")
    expect(screen).to have_text(/and \d+ more/i)
    expect(screen).to have_no_overflow
  end

  it "says so when the token is refused" do
    screen = trmnl.render(mocks: { "https://sherlock.example/users/trmnl" => { status: 401, body: "HTTP Token: Access denied." } }, custom_fields:)
    expect(screen).to have_text("Sherlock didn't answer")
  end

  it "has a screen for a member without trackers" do
    stats.merge!("trackers" => [], "total_buffer" => nil, "upload_per_day" => nil)
    expect(trmnl.render(mocks:, custom_fields:)).to have_text("No trackers yet")
  end

  it "leaves out what an older Sherlock doesn't send" do
    stats.delete("upload_per_day")
    screen = trmnl.render(mocks:, custom_fields:)
    expect(screen).to have_text("Music")
    expect(screen).to have_no_problems
  end
end
