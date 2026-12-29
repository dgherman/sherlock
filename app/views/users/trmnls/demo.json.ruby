# Made-up stats for the plugin's public preview on TRMNL, which is drawn from its author's own settings.
# No real tracker names or icons in it.
stats = JSON.parse(Rails.root.join("integrations/trmnl/tests/stats.json").read)

stats["updated_at"] = Time.current.strftime("%H:%M")
days = stats["upload_per_day"]["days"]
days.each_with_index { |day, i| day[0] = (Time.zone.today - (days.size - 1 - i)).iso8601 }
stats["trackers"].each { _1.merge!("icon" => image_url("trmnl_demo/#{File.basename(_1["icon"])}"), "problem" => nil) }

stats.to_json
