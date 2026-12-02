# Share cards are SVGs the browser turns into PNGs. An SVG drawn as an image can't load anything, so
# the card carries its font and tracker icons as data URLs, and its colors as values instead of tokens.
module SharesHelper
  # Sherlock's are the light and dark tokens from application.css, with the trackers on a card like the
  # dashboard's. The others follow What.CD's stylesheets, as OPSnet/Gazelle keeps them in
  # sass/<style>/style.scss: their page, box and header bar colors, and their ratio colors for gains and
  # losses, with the trackers in a Gazelle box. Their fonts aren't free to embed, so every card uses Inter.
  # The box's colors override the page's for the rows. pattern is how strongly the small Sherlocks in the
  # background show.
  # Postmod's wood is Gazelle's postmod/images/wood.jpg, cropped to 1200 × 1080 and recompressed.
  CARD_STYLES = {
    "sherlock" => {
      name: "Sherlock", canvas: "#f7f6f2", pattern: 0.09, line: "#e6e3db", ink: "#1b1f1e", soft: "#464c49", muted: "#747975", accent: "#3777b2", accent_soft: "#e3edf7", up: "#3d7c1e", down: "#ad2f42",
      box: { fill: "#ffffff", border: "#e6e3db", radius: 16 }
    },
    "sherlock_dark" => {
      name: "Sherlock dark", canvas: "#121514", pattern: 0.07, line: "#2a302e", ink: "#eceeeb", soft: "#c2c7c3", muted: "#8d938f", accent: "#7fb0e0", accent_soft: "#1a2a3b", up: "#7cc75a", down: "#f08b7f",
      box: { fill: "#191d1c", border: "#2a302e", radius: 16 }
    },
    "kuro" => {
      name: "Kuro", canvas: "#222222", pattern: 0.05, line: "#303030", ink: "#ffffff", soft: "#cccccc", muted: "#999999", accent: "#74c42e", accent_soft: "#303030", up: "#74c42e", down: "#ff1300",
      box: { fill: "#282828", border: "#303030", head: "#121212", head_ink: "#ffffff", ink: "#cccccc" }
    },
    "postmod" => {
      name: "Postmod", canvas: "#5c3a1c", image: "share/postmod-wood.jpg", shade: 0.4, line: "#dfdfdf", ink: "#ffffff", soft: "#eeeeee", muted: "#dfdfdf", accent: "#0a84af", accent_soft: "#dfdfdf", up: "#4fd1ff", down: "#ff1300",
      box: { fill: "#f7f6f2", head: "#000000", head_ink: "#fbfcfd", ink: "#111111", muted: "#666666", up: "#0a84af", is_lifted: true }
    },
    "layer_cake" => {
      name: "Layer cake", canvas: "#e2e2e2", pattern: 0.08, line: "#d7d7d7", ink: "#000000", soft: "#333333", muted: "#666666", accent: "#418b00", accent_soft: "#cccccc", up: "#418b00", down: "#ff1300",
      box: { fill: "#eaeaea", border: "#666666", head: "#e1e1e1", head_ink: "#333333" }
    }
  }.freeze

  def card_image(path)
    "data:#{Rack::Mime.mime_type(File.extname(path))};base64,#{Base64.strict_encode64(Rails.application.assets.load_path.find(path).content)}"
  end

  def self.font_base64
    @font_base64 ||= Base64.strict_encode64(Rails.root.join("vendor/assets/fonts/inter-latin-wght-normal.woff2").binread)
  end

  def card_font_face
    "@font-face { font-family: Inter; font-weight: 100 900; src: url(data:font/woff2;base64,#{SharesHelper.font_base64}) format('woff2'); }"
  end

  # "17–24 Nov 2026", "28 Oct – 3 Nov 2026" or "28 Dec 2026 – 3 Jan 2027".
  def card_period(from, to)
    if from.year != to.year then "#{from.strftime("%-d %b %Y")} – #{to.strftime("%-d %b %Y")}"
    elsif from.month != to.month then "#{from.strftime("%-d %b")} – #{to.strftime("%-d %b %Y")}"
    elsif from.day != to.day then "#{from.strftime("%-d")}–#{to.strftime("%-d %b %Y")}"
    else to.strftime("%-d %b %Y")
    end
  end

  # Sherlock's silhouette as a symbol the card places with <use>, which sets its fill. It's traced from
  # public/icon.png, since sherlock-mark.png is too small to draw large.
  def card_sherlock_symbol
    svg = Rails.application.assets.load_path.find("share/sherlock-silhouette.svg").content
    tag.symbol(svg[/<path.*\/>/m].html_safe, id: "sherlock", viewBox: svg[/viewBox="([^"]+)"/, 1])
  end

  # The site's icon, or its monogram like site_mark draws it.
  def card_site_mark(site, x:, y:, size:, theme:)
    if Rails.application.assets.load_path.find("sites/#{site.slug}.png")
      tag.image(href: card_image("sites/#{site.slug}.png"), x:, y:, width: size, height: size, preserveAspectRatio: "xMidYMid meet")
    else
      tag.rect(x:, y:, width: size, height: size, rx: size / 5, fill: theme[:accent_soft]) +
        tag.text(site.monogram, x: x + size / 2, y: y + size * 0.62, "text-anchor": "middle", "font-size": size * 0.32, "font-weight": 500, fill: theme[:accent])
    end
  end

  # A step line of the buffer gained, scaled into the box, as the dashboard sparkline draws it.
  def card_sparkline(series, x:, y:, width:, height:, theme:)
    times, values = series.map(&:first), series.map(&:last)
    from, span = times.first.to_f, (times.last - times.first).to_f.nonzero? || 1
    low, high = values.minmax
    range = (high - low).nonzero? || 1
    points = series.map { |time, value| [ (x + width * (time.to_f - from) / span).round(1), (y + height - height * (value - low) / range).round(1) ] }
    line = "M#{points.first.join(",")}" + points.drop(1).map { |px, py| "H#{px}V#{py}" }.join
    tag.path(d: "#{line}V#{y + height}H#{x}Z", fill: theme[:accent], "fill-opacity": 0.12) +
      tag.path(d: line, fill: "none", stroke: theme[:accent], "stroke-width": 3, "stroke-linejoin": "round")
  end

  def card_change_color(value, theme)
    value.positive? ? theme[:up] : value.negative? ? theme[:down] : theme[:muted]
  end
end
