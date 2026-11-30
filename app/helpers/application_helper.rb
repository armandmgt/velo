module ApplicationHelper
  # Data hash for a navbar item that should also surface as a native bridge
  # target. When the current page provides its own `:bridge_navbar_buttons`
  # slot, the global items step aside (web dropdown still shows them; only the
  # bridge attribute is dropped so native sees just the page's items). The same
  # goes for modal routes (see ConfigurationsController::MODAL_PATTERNS): a native
  # modal shows only the form's own actions (Save), never the global menu.
  def bridge_nav_item_data(extra = {})
    return extra if content_for?(:bridge_navbar_buttons) || native_modal_route?
    { "bridge--navbar-buttons-target": "item" }.merge(extra)
  end

  # True when the current request path is presented modally by the native
  # shells, per the same patterns served in their path configuration.
  def native_modal_route?
    ConfigurationsController::MODAL_PATTERNS.any? { |pattern| request.path.match?(Regexp.new(pattern)) }
  end

  # DaisyUI alert modifier for a flash type. `notice` is treated as success,
  # `alert` as error; other keys fall back to their own modifier or info.
  def flash_alert_class(type)
    case type.to_s
    when "notice", "success" then "alert-success"
    when "alert", "error"    then "alert-error"
    when "warning"           then "alert-warning"
    else                          "alert-info"
    end
  end

  def flash_alert_icon(type)
    case type.to_s
    when "notice", "success" then "circle-check"
    when "alert", "error"    then "circle-x"
    when "warning"           then "triangle-alert"
    else                          "info"
    end
  end

  def sport_grouped_options(selected = nil)
    grouped_sport_options(Activity.sports.each_key, selected)
  end

  def routable_sport_grouped_options(selected = nil)
    grouped_sport_options(PlannedRoute.sports.each_key, selected)
  end

  def grouped_sport_options(sport_keys, selected)
    group_labels = {
      cycling: I18n.t("activity.sport_group.cycling"),
      running: I18n.t("activity.sport_group.running"),
      other:   I18n.t("activity.sport_group.other")
    }
    grouped = group_labels.transform_values { [] }
    sport_keys.each do |key|
      category = Activity::SPORT_CATEGORY[key.to_sym]
      grouped[category] << [ I18n.t("activity.sport.#{key}"), key ]
    end
    grouped_options_for_select(
      grouped.reject { |_cat, options| options.empty? }
             .map { |cat, options| [ group_labels[cat], options ] },
      selected
    )
  end

  def duration_display(duration)
    duration.parts.map do |_key, value|
      value.to_s.rjust(2, "0")
    end.join(":")
  end

  def format_duration_hms(total_seconds)
    total = total_seconds.to_i
    h = total / 3600
    m = (total % 3600) / 60
    s = total % 60
    "#{h}:#{m.to_s.rjust(2, '0')}:#{s.to_s.rjust(2, '0')}"
  end

  # Compact hours label for the dashboard secondary strip:
  # "6h20" under a day, "24 h" / "168 h" for longer spans.
  def format_period_hours(total_seconds)
    total = total_seconds.to_i
    return "0h" if total <= 0

    h = total / 3600
    m = (total % 3600) / 60
    h < 24 ? "#{h}h#{m.to_s.rjust(2, '0')}" : "#{h} h"
  end

  # Tiny inline SVG of a record's GPS track for the activities / planned-routes
  # lists. Works for anything responding to `path` (Activity, PlannedRoute).
  # Falls back to a neutral map-icon tile when the record has no path.
  def route_thumbnail(record, css_class: "")
    base = "flex items-center justify-center overflow-hidden #{css_class}"
    points = record.path&.points

    if points.blank? || points.size < 2
      return tag.div(icon("map", class: "size-5 opacity-30"),
                     class: "#{base} bg-base-300 text-base-content")
    end

    coords = sample_evenly(points.map { |p| [ p.x, p.y ] }, 60)
    xs = coords.map(&:first)
    ys = coords.map(&:last)
    min_x, max_x = xs.minmax
    min_y, max_y = ys.minmax
    span = [ max_x - min_x, max_y - min_y, 1e-9 ].max
    pad = 10.0
    scale = (100 - 2 * pad) / span
    off_x = (100 - (max_x - min_x) * scale) / 2.0
    off_y = (100 - (max_y - min_y) * scale) / 2.0

    polyline_points = coords.map do |x, y|
      px = off_x + (x - min_x) * scale
      py = 100 - (off_y + (y - min_y) * scale) # invert Y so north is up
      "#{px.round(1)},#{py.round(1)}"
    end.join(" ")

    svg = content_tag(:svg,
                      content_tag(:polyline, "", {
                        "points" => polyline_points, "fill" => "none",
                        "stroke" => "currentColor", "stroke-width" => "4",
                        "stroke-linejoin" => "round", "stroke-linecap" => "round"
                      }),
                      { "viewBox" => "0 0 100 100", "class" => "size-full",
                        "preserveAspectRatio" => "xMidYMid meet" })

    tag.div(svg, class: "#{base} bg-primary/10 text-primary")
  end

  # Return at most `max` items, evenly spaced across the array.
  def sample_evenly(array, max)
    return array if array.size <= max

    step = array.size / max.to_f
    (0...max).map { |i| array[(i * step).floor] }
  end

  # Pace formatted as "m:ss /km" from seconds-per-kilometer.
  def pace_display(seconds_per_km)
    minutes = (seconds_per_km / 60).floor
    seconds = (seconds_per_km % 60).round
    if seconds == 60
      minutes += 1
      seconds = 0
    end
    "#{minutes}:#{seconds.to_s.rjust(2, '0')} /km"
  end

  # Ordered, nil-filtered summary metrics for an activity, sport-aware
  # (pace for running, speed for everything else). Each entry: { label:, value:, icon: }.
  def activity_summary_metrics(activity)
    t = ->(key) { I18n.t("activity.metric.#{key}") }
    metrics = []

    metrics << { label: t.("distance"), icon: "ruler",
                 value: "#{(activity.distance / 1000.0).round(2)} km" } if activity.distance

    metrics << { label: t.("moving_time"), icon: "clock",
                 value: duration_display(activity.active_time_duration) }

    metrics << { label: t.("elevation_gain"), icon: "mountain",
                 value: "#{activity.total_elevation_gain.to_i} m" } if activity.total_elevation_gain

    if activity.uses_pace?
      if (pace = activity.avg_pace_per_km)
        metrics << { label: t.("avg_pace"), icon: "gauge", value: pace_display(pace) }
      end
    elsif (avg = activity.avg_speed_kmh)
      metrics << { label: t.("avg_speed"), icon: "gauge", value: "#{avg.round(1)} km/h" }
    end

    if (max = activity.max_speed_kmh)
      metrics << { label: t.("max_speed"), icon: "gauge", value: "#{max.round(1)} km/h" }
    end

    if (hr = activity.avg_heart_rate)
      metrics << { label: t.("avg_heart_rate"), icon: "heart", value: "#{hr} bpm" }
    end
    if (hr = activity.max_heart_rate)
      metrics << { label: t.("max_heart_rate"), icon: "heart", value: "#{hr} bpm" }
    end

    if (power = activity.avg_power)
      metrics << { label: t.("avg_power"), icon: "zap", value: "#{power} W" }
    end
    if (power = activity.normalized_power)
      metrics << { label: t.("normalized_power"), icon: "zap", value: "#{power.round} W" }
    end
    if (power = activity.max_power)
      metrics << { label: t.("max_power"), icon: "zap", value: "#{power} W" }
    end

    if (cadence = activity.avg_cadence)
      metrics << { label: t.("avg_cadence"), icon: "activity",
                   value: "#{cadence} #{activity.uses_pace? ? 'spm' : 'rpm'}" }
    end

    metrics
  end

  # Summary metrics for a planned route. Same shape as activity_summary_metrics
  # so both can render through shared/_summary_metrics.
  def planned_route_summary_metrics(planned_route)
    t = ->(key) { I18n.t("activity.metric.#{key}") }
    metrics = []

    if planned_route.distance_meters
      metrics << { label: t.("distance"), icon: "ruler",
                   value: "#{(planned_route.distance_meters / 1000.0).round(2)} km" }
    end

    if planned_route.elevation_gain_meters
      metrics << { label: t.("elevation_gain"), icon: "mountain",
                   value: "#{planned_route.elevation_gain_meters} m" }
    end

    metrics << { label: I18n.t("planned_route.show.waypoints"), icon: "waypoints",
                 value: planned_route.waypoints.length.to_s }

    metrics
  end
end
