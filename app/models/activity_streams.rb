# The per-second series of an Activity for the native charts and maps,
# downsampled with one uniform stride and aligned: every series is sampled at
# the same indices, so index i of each array is the same moment (see
# docs/native-json-api.md). SI units; nil where the sensor or GPS has no value.
class ActivityStreams
  MAX_POINTS = 1_000
  EARTH_RADIUS = 6_371_008.8

  def initialize(activity)
    @activity = activity
  end

  def to_h
    sampled = points.each_slice(stride).map(&:first)
    distances = cumulative_distances

    {
      elapsed_s: sampled.map { |point| elapsed(point) },
      distance: sampled.map { |point| distances[point.id]&.round(1) },
      coordinate: sampled.map { |point| coordinate(point) },
      altitude: sampled.map { |point| point.altitude&.to_f },
      speed: sampled.map { |point| point.speed&.to_f },
      cadence: sampled.map { |point| point.cadence&.to_f },
      power: sampled.map { |point| point.power&.to_f },
      heart_rate: sampled.map(&:heart_rate)
    }
  end

  private

  def points
    @points ||= @activity.activity_data_points.order(:recorded_at, :id).to_a
  end

  def stride
    [ (points.size / MAX_POINTS.to_f).ceil, 1 ].max
  end

  def elapsed(point)
    (point.recorded_at - @activity.start_time).round
  end

  def coordinate(point)
    [ point.location.x.round(6), point.location.y.round(6) ] if point.location
  end

  # Metres along the track so far per point id, summed over the full-resolution
  # points before sampling. A point before the first GPS fix has no distance;
  # one without GPS after it keeps the last known distance.
  def cumulative_distances
    total = 0.0
    previous = nil
    points.to_h do |point|
      if point.location
        total += haversine(previous, point.location) if previous
        previous = point.location
      end
      [ point.id, (total if previous) ]
    end
  end

  def haversine(from, to)
    lat1, lat2 = [ from.y, to.y ].map { |degrees| degrees * Math::PI / 180 }
    d_lat = lat2 - lat1
    d_lng = (to.x - from.x) * Math::PI / 180
    a = Math.sin(d_lat / 2)**2 + Math.cos(lat1) * Math.cos(lat2) * Math.sin(d_lng / 2)**2
    2 * EARTH_RADIUS * Math.asin(Math.sqrt(a))
  end
end
