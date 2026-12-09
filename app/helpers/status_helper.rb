# Words and colours for status checks. Checks store facts only (result, reason, HTTP code), and these
# turn them into the short lines the admin pages show.
module StatusHelper
  DOTS = { "up" => "bg-up", "down" => "bg-down", "pending" => "bg-warn", "unknown" => "bg-line-strong" }.freeze

  def status_dot(target)
    css = target.is_enabled? ? DOTS.fetch(target.state) : "bg-line-strong"
    tag.span(class: "inline-block size-2 shrink-0 rounded-full #{css}", aria: { hidden: true })
  end

  def status_state(target)
    return target.url ? "Off" : "No URL yet" unless target.is_enabled?

    since = distance_of_time_in_words(target.state_since, Time.current)
    case target.state
    when "up" then "Up for #{since}"
    when "down" then "Down for #{since}"
    when "pending" then "Failing, checking again"
    else target.checked_at ? "Can't tell" : "Waiting for the first check"
    end
  end

  # What one check saw, from a saved StatusCheck or a Test's Probes::Outcome.
  def status_answer(check)
    code = check.http_status
    case [ check.result, check.reason ]
    in [ "up", _ ] then code ? "Answered #{code}" : "Answered"
    in [ "unknown", _ ] then [ "Cloudflare challenge", code ].compact.join(" · ")
    in [ "down", "tls" ] then code ? "Cloudflare couldn't reach it over TLS · #{code}" : "TLS failed"
    in [ "down", "connectivity" ] then code ? "Cloudflare couldn't reach it · #{code}" : "No answer"
    in [ "down", "service" ] then "Answered #{code}"
    end
  end

  # "2h 12m", "14m", "3d 4h".
  def status_duration(seconds)
    minutes = (seconds / 60.0).ceil
    days, minutes = minutes.divmod(24 * 60)
    hours, minutes = minutes.divmod(60)
    return "#{days}d #{hours}h" if days.positive?
    return "#{hours}h #{minutes}m" if hours.positive?

    "#{minutes}m"
  end

  def status_uptime(percent)
    return "No data" if percent.nil?

    "#{number_with_precision(percent.floor(2), precision: 2, strip_insignificant_zeros: true)}%"
  end

  # When a bucket or range starts or ends: "Oct 30" for day buckets, "Oct 30 03:15" for shorter ones.
  def status_time(time, daily)
    l(time, format: daily ? "%b %-d" : "%b %-d %H:%M")
  end

  # One bucket's bar in a strip, with what happened then on hover. Mostly down is darker than a blip.
  # The hover text starts at the bar and grows towards the middle of the strip (leftwards with
  # `toward_start`), so it stays inside cards that clip their overflow.
  def status_bar(bucket, daily, height: "h-6", toward_start: false)
    color = case bucket.state
    when :up then "bg-up/65"
    when :none then "bg-line"
    else bucket.uptime < 50 ? "bg-down/85" : "bg-down/45"
    end
    words = [ daily ? status_time(bucket.starts_at, true) : "#{status_time(bucket.starts_at, false)}–#{l(bucket.ends_at, format: "%H:%M")}" ]
    if bucket.state == :none
      words << "No data"
    else
      words << "#{status_uptime(bucket.uptime)} uptime"
      words << "down #{status_duration(bucket.down_seconds)}" if bucket.down_seconds.positive?
      words.concat(bucket.reasons)
    end
    label = words.join(" · ")
    tag.span(class: "group/bar relative #{height} flex-1 max-sm:w-2 max-sm:flex-none rounded-[2px] #{color}", aria: { label: }, role: "img") do
      tag.span(label, class: "pointer-events-none absolute bottom-full #{toward_start ? "right-0" : "left-0"} z-10 mb-2 hidden whitespace-nowrap rounded-md bg-ink px-2 py-1 text-xs text-canvas group-hover/bar:block")
    end
  end

  # The Test result: what came back, how long it took and how long the certificate lasts.
  def status_outcome(outcome)
    parts = [ outcome.result.capitalize, status_answer(outcome) ]
    parts << "#{outcome.total_ms} ms" if outcome.total_ms
    parts << "certificate valid until #{l(outcome.cert_expires_at.to_date, format: :short)}" if outcome.cert_expires_at
    parts.join(" · ")
  end
end
