module PreferenceParams
  private
    def preference_params(*extra)
      params.expect(user: [ :time_zone, :byte_unit, :default_range, :theme, :is_chart_filled, :is_chart_points_shown, :is_chart_outages_shown, :is_tracker_name_short, *extra ])
    end
end
