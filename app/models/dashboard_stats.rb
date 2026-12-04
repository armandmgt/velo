# Computes the home dashboard datasets: four periods (week / month / year /
# all), each with its totals in SI units, a trend delta, an "active buckets"
# count and the distance of each bucket, re-bucketed to match the period
# (Europe/Paris, Monday-start weeks). Backs ActivityFeedsController#index for
# the web and the native app alike: labels, rounding and bar heights are the
# page's own formatting (ActivityFeedsHelper#period_view).
class DashboardStats
  ZONE = "Europe/Paris".freeze

  Row = Struct.new(:time, :distance, :seconds, :elevation)

  def initialize(user, now: Time.current)
    @now = now.in_time_zone(ZONE)
    @rows = user.activities
                .pluck(:start_time, :distance, :active_time, :total_elevation_gain)
                .map do |start_time, distance, active_time, elevation|
      Row.new(start_time.in_time_zone(ZONE), distance.to_f, self.class.parse_seconds(active_time), elevation.to_f)
    end
  end

  def periods
    [ week_period, month_period, year_period, all_period ]
  end

  def self.parse_seconds(iso8601_string)
    return 0 if iso8601_string.blank?

    ActiveSupport::Duration.parse(iso8601_string).to_i
  rescue ActiveSupport::Duration::ISO8601DurationError
    0
  end

  private

  def week_period
    starts = (0..11).map { |i| @now.beginning_of_week - (11 - i).weeks }
    buckets = starts.map { |s| bucket(s, s + 1.week) }
    period(
      key: "week", hero: buckets.last, buckets: buckets, starts: starts,
      active_count: active_buckets(buckets), delta_pct: delta_to_date(starts.last, 1.week)
    )
  end

  def month_period
    starts = (0..11).map { |i| @now.beginning_of_month - (11 - i).months }
    buckets = starts.map { |s| bucket(s, s + 1.month) }
    period(
      key: "month", hero: buckets.last, buckets: buckets, starts: starts,
      active_count: active_buckets(buckets), delta_pct: delta_to_date(starts.last, 1.month)
    )
  end

  def year_period
    starts = (0..4).map { |i| @now.beginning_of_year - (4 - i).years }
    buckets = starts.map { |s| bucket(s, s + 1.year) }
    period(
      key: "year", hero: buckets.last, buckets: buckets, starts: starts,
      active_count: active_buckets(buckets), delta_pct: delta_to_date(starts.last, 1.year)
    )
  end

  def all_period
    years = (first_year..@now.year).to_a
    starts = years.map { |year| @now.beginning_of_year - (@now.year - year).years }
    buckets = starts.map { |start| bucket(start, start + 1.year) }
    hero = {
      distance:  @rows.sum(&:distance),
      seconds:   @rows.sum(&:seconds),
      elevation: @rows.sum(&:elevation),
      count:     @rows.size
    }
    period(key: "all", hero: hero, buckets: buckets, starts: starts, active_count: @rows.size, delta_pct: nil)
  end

  def first_year
    @rows.map { |r| r.time.year }.min || @now.year
  end

  # Sum the metrics of every activity that started within [from, to).
  def bucket(from, to)
    rows = @rows.select { |r| r.time >= from && r.time < to }
    {
      distance:  rows.sum(&:distance),
      seconds:   rows.sum(&:seconds),
      elevation: rows.sum(&:elevation),
      count:     rows.size
    }
  end

  def active_buckets(buckets)
    buckets.count { |b| b[:distance].positive? }
  end

  # Like-for-like trend: this period so far vs. the previous period through the
  # same elapsed point (the current window shifted back by exactly one period).
  # Comparing against the *full* previous period would read negative all the way
  # through an in-progress week/month/year. Nil when either side is empty.
  def delta_to_date(period_start, length)
    current = bucket(period_start, @now)[:distance]
    previous = bucket(period_start - length, @now - length)[:distance]
    return nil if current <= 0 || previous <= 0

    (((current - previous) / previous) * 100).round
  end

  # One period in SI units: the totals of the hero bucket, how many buckets had
  # activity, and each bucket's distance under its start date.
  def period(key:, hero:, buckets:, starts:, active_count:, delta_pct:)
    {
      key: key,
      distance: hero[:distance].to_f,
      moving_time: hero[:seconds],
      elevation_gain: hero[:elevation].to_f,
      count: hero[:count],
      buckets: starts.zip(buckets).map { |start, b| { start: start.to_date.iso8601, distance: b[:distance].to_f } },
      delta_pct: delta_pct,
      active_count: active_count
    }
  end
end
