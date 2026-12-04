require "test_helper"

class ActivityFeedsHelperTest < ActionView::TestCase
  def raw_period(key:, starts:, distances:, **totals)
    {
      key: key, distance: 0.0, moving_time: 0, elevation_gain: 0.0, count: 0,
      buckets: starts.zip(distances).map { |start, distance| { start: start, distance: distance } },
      delta_pct: nil, active_count: distances.count(&:positive?)
    }.merge(totals)
  end

  test "formats the totals of a week period" do
    period = raw_period(
      key: "week", starts: %w[ 2026-01-05 2026-01-12 2026-01-19 ], distances: [ 0.0, 20_000.0, 45_000.4 ],
      distance: 45_000.4, moving_time: 7_200, elevation_gain: 399.6, count: 2, delta_pct: 350
    )

    view = period_view(period)

    assert_equal "Semaine", view[:tab]
    assert_equal "Distance · cette semaine", view[:hero_label]
    assert_equal 45, view[:distance_km]
    assert_equal 7_200, view[:time_seconds]
    assert_equal 400, view[:elevation]
    assert_equal 2, view[:count]
    assert_equal 350, view[:delta_pct]
    assert_equal 2, view[:active_count]
    assert_equal 3, view[:total_buckets]
    assert_equal [ "il y a 12 sem.", "cette sem." ], view.values_at(:range_start, :range_end)
  end

  test "bars are a percent of the tallest, with a stub floor, an empty state and a current bucket" do
    period = raw_period(key: "week", starts: %w[ a b c d ], distances: [ 0.0, 1_000.0, 50_000.0, 100_000.0 ])

    bars = period_view(period)[:bars]

    assert_equal [
      { height: 0, state: "empty" },
      { height: 6, state: "active" },
      { height: 50, state: "active" },
      { height: 100, state: "current" }
    ], bars
  end

  test "no activity at all draws empty stubs" do
    period = raw_period(key: "month", starts: %w[ 2026-01-01 2026-02-01 ], distances: [ 0.0, 0.0 ])

    assert_equal [ { height: 0, state: "empty" } ] * 2, period_view(period)[:bars]
  end

  test "year and all-time ranges are the first and last bucket's year" do
    year = raw_period(key: "year", starts: %w[ 2022-01-01 2023-01-01 2024-01-01 2025-01-01 2026-01-01 ], distances: [ 1.0 ] * 5)
    all = raw_period(key: "all", starts: %w[ 2024-01-01 2025-01-01 2026-01-01 ], distances: [ 1.0 ] * 3)

    assert_equal [ "2022", "2026" ], period_view(year).values_at(:range_start, :range_end)
    assert_equal [ "2024", "2026" ], period_view(all).values_at(:range_start, :range_end)
    assert_equal "par année", period_view(all)[:chart_label]
  end

  test "dashboard_periods formats every period in order" do
    periods = %w[ week month year all ].map do |key|
      raw_period(key: key, starts: %w[ 2026-01-01 ], distances: [ 1.0 ])
    end

    assert_equal %w[ Semaine Mois Année Tout ], dashboard_periods(periods).map { |view| view[:tab] }
  end
end
