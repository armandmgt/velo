# The dashboard's formatting of DashboardStats periods (SI units, no labels):
# the page's French labels, rounded figures and bar heights. The native app
# reads the same periods as JSON and formats them itself.
module ActivityFeedsHelper
  PERIOD_LABELS = {
    "week" => {
      tab: "Semaine", hero_label: "Distance · cette semaine", active_label: "semaines actives",
      chart_label: "12 dernières semaines", range_start: "il y a 12 sem.", range_end: "cette sem."
    },
    "month" => {
      tab: "Mois", hero_label: "Distance · ce mois-ci", active_label: "mois actifs",
      chart_label: "12 derniers mois", range_start: "il y a 12 mois", range_end: "ce mois"
    },
    "year" => {
      tab: "Année", hero_label: "Distance · cette année", active_label: "années actives",
      chart_label: "5 dernières années"
    },
    "all" => {
      tab: "Tout", hero_label: "Distance · depuis le début", active_label: "sorties au total",
      chart_label: "par année"
    }
  }.freeze

  # Smallest bar drawn for a bucket with activity, in percent of the tallest.
  MIN_BAR_HEIGHT = 6

  def dashboard_periods(periods)
    periods.map { |period| period_view(period) }
  end

  # A DashboardStats period as the dashboard panels render it.
  def period_view(period)
    buckets = period[:buckets]
    labels = PERIOD_LABELS.fetch(period[:key])
    # Year and all-time ranges are the first and last bucket's year.
    labels = labels.merge(range_start: buckets.first[:start][0, 4], range_end: buckets.last[:start][0, 4]) unless labels.key?(:range_start)

    labels.merge(
      key: period[:key],
      distance_km: (period[:distance] / 1000.0).round,
      count: period[:count],
      time_seconds: period[:moving_time],
      elevation: period[:elevation_gain].round,
      delta_pct: period[:delta_pct],
      active_count: period[:active_count],
      total_buckets: buckets.size,
      bars: period_bars(buckets)
    )
  end

  private

  # Bucket distances as bar heights (percent of the tallest bar). The last
  # bucket is the current one and gets the accent color; empty buckets render
  # as a short neutral stub.
  def period_bars(buckets)
    max = buckets.map { |b| b[:distance] }.max.to_f
    max = 1.0 if max <= 0
    last = buckets.size - 1

    buckets.each_with_index.map do |b, i|
      if b[:distance] <= 0
        { height: 0, state: "empty" }
      else
        { height: [ (b[:distance] / max * 100).round, MIN_BAR_HEIGHT ].max,
          state: i == last ? "current" : "active" }
      end
    end
  end
end
