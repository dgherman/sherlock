# What the TRMNL plugin draws, already formatted in the user's units. The plugin updates by itself and
# self-hosted Sherlocks may be older, so only add fields here, never rename or remove one.
counted = @connections.select(&:is_included_in_totals?)
latest = counted.filter_map(&:latest_snapshot)
changes = counted.filter_map { _1.change(since: 1.day.ago) }

days = Patterns.new(counted).by_day
today = Time.zone.today
upload = ([ days.keys.min, today - 29 ].compact.max..today).map { [ _1.iso8601, days[_1] ] }
if upload.sum(&:last).positive?
  unit = human_bytes(upload.map(&:last).max).split.last
  units, base = Current.user.byte_unit_si? ? [ ApplicationHelper::SI_UNITS, 1000 ] : [ ApplicationHelper::IEC_UNITS, 1024 ]
  size = base**units.index(unit)
end

# With the date once it's not from today, so a display that stopped getting new stats doesn't look current.
polled_at = @connections.filter_map(&:polled_at).max&.in_time_zone

{
  updated_at: polled_at&.strftime(polled_at.today? ? "%H:%M" : "%-d %b, %H:%M"),
  total_buffer: (human_bytes(latest.sum(&:buffer)) if latest.any?),
  total_uploaded: (human_bytes(latest.sum(&:uploaded)) if latest.any?),
  buffer_change: (human_bytes(changes.sum(&:buffer), signed: true) if changes.any?),
  uploaded_change: (human_bytes(changes.sum(&:uploaded), signed: true) if changes.any?),
  upload_per_day: ({ unit:, days: upload.map { |day, bytes| [ day, bytes.fdiv(size).round(2) ] } } if unit),
  trackers: @connections.map do |connection|
    snapshot = connection.latest_snapshot
    change = connection.change(since: 1.day.ago)
    icon = "sites/#{connection.site.slug}.png"
    {
      name: connection.site.display_name,
      icon: (image_url(icon) if Rails.application.assets.load_path.find(icon)),
      monogram: connection.site.monogram,
      buffer: (human_bytes(snapshot.buffer) if snapshot),
      ratio: (format("%.2f", snapshot.ratio) if snapshot&.ratio),
      buffer_change: (human_bytes(change.buffer, signed: true) if change),
      problem: (ApplicationHelper::STATUS_TAGS.fetch(connection.status).last unless connection.ok?)
    }
  end
}.to_json
