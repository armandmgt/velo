require "test_helper"

# GET /activities/:id.json and /activities/:id/streams.json (docs/native-json-api.md).
class ActivityJsonTest < ActionDispatch::IntegrationTest
  golden_clock

  FULL_ID = 9_001
  NO_GPS_ID = 9_002
  NO_SENSORS_ID = 9_003
  LONG_ID = 9_004
  SEGMENT_ID = 9_101

  setup do
    @user = users(:one)
    @user.update_columns(max_heart_rate: 190, ftp: 250)
  end

  # Builds an owned activity with explicit ids and synthetic points so goldens
  # are deterministic.
  def build_activity(id, points:, gps: true, sensors: true, **attrs)
    start = Time.utc(2026, 1, 10, 8, 0, 0)
    coordinates = points.times.map { |i| [ 2.35 + i * 0.00005, 48.85 + i * 0.00003 ] }
    Activity.insert_all!([ {
      id:, user_id: @user.id, name: "Sortie #{id}", sport: "bike", start_time: start,
      end_time: start + points, location: "Paris", active_time: "PT#{points}S",
      distance: 5_000, total_elevation_gain: 120, max_speed: 12.5, created_at: start, updated_at: start,
      path: gps ? "LINESTRING(#{coordinates.map { |lng, lat| "#{lng} #{lat}" }.join(', ')})" : nil
    }.merge(attrs) ])

    rows = points.times.map do |i|
      { activity_id: id, recorded_at: start + i, created_at: start, updated_at: start, altitude: 100 + (i % 50),
        location: gps ? "POINT(#{coordinates[i].join(' ')})" : nil,
        speed: sensors ? 5 + (i % 7) * 0.5 : nil, cadence: sensors ? 80 + i % 10 : nil,
        power: sensors ? 150 + (i % 20) * 5 : nil, heart_rate: sensors ? 120 + (i % 60) : nil }
    end
    ActivityDataPoint.insert_all!(rows)
    Activity.find(id)
  end

  # Authentication and scoping

  test "show requires authentication and answers 401 as JSON" do
    get activity_path(activities(:one), format: :json)

    assert_response :unauthorized
    assert_equal "unauthenticated", response.parsed_body.dig("error", "code")
  end

  test "streams requires authentication and answers 401 as JSON" do
    get activity_streams_path(activities(:one), format: :json)

    assert_response :unauthorized
  end

  test "another user's activity is a 404 on show and on streams" do
    login(@user)

    get activity_path(activities(:two), format: :json)
    assert_response :not_found

    get activity_streams_path(activities(:two), format: :json)
    assert_response :not_found
    assert_equal "not_found", response.parsed_body.dig("error", "code")
  end

  # ETags

  test "show sends an ETag and answers 304 to a repeat request" do
    login(@user)
    get activity_path(activities(:one), format: :json)
    assert_response :success
    etag = response.headers["ETag"]
    assert etag.present?

    get activity_path(activities(:one), format: :json), headers: { "If-None-Match" => etag }
    assert_response :not_modified
  end

  test "streams sends an ETag and answers 304 to a repeat request" do
    login(@user)
    get activity_streams_path(activities(:one), format: :json)
    assert_response :success
    etag = response.headers["ETag"]
    assert etag.present?

    get activity_streams_path(activities(:one), format: :json), headers: { "If-None-Match" => etag }
    assert_response :not_modified
  end

  test "show's ETag changes when a best effort is removed" do
    activity = build_activity(FULL_ID, points: 30)
    effort = activity.best_efforts.create!(distance: "10k", elapsed_seconds: 1_500, start_index: 0, end_index: 10)
    login(@user)
    get activity_path(activity, format: :json)
    etag = response.headers["ETag"]

    travel 1.minute
    effort.remove!
    get activity_path(activity, format: :json), headers: { "If-None-Match" => etag }

    assert_response :success
    assert_equal true, response.parsed_body["best_efforts"].first["removed"]
  end

  # Golden files

  test "show of a full activity" do
    activity = build_activity(FULL_ID, points: 120, gear_id: gears(:road_bike).id, description: "Super sortie",
                                       visibility: "shareable", effort_score: 87.5, effort_score_source: "heart_rate",
                                       normalized_power: 180.0)
    activity.best_efforts.create!(id: 9_201, distance: "10k", elapsed_seconds: 1_500, rank: 1, start_index: 5, end_index: 60)
    activity.best_efforts.create!(id: 9_202, distance: "power_5m", elapsed_seconds: 300, average_power: 210, rank: 2)
    activity.best_efforts.create!(id: 9_203, distance: "20k", elapsed_seconds: 3_000, start_index: 2, end_index: 90,
                                  removed_at: GoldenFileHelper::GOLDEN_NOW)
    Segment.insert_all!([ {
      id: SEGMENT_ID, user_id: @user.id, name: "Montée test", sport_category: "cycling", distance: 800,
      path: "LINESTRING(2.35 48.85, 2.36 48.86)", start_point: "POINT(2.35 48.85)", end_point: "POINT(2.36 48.86)",
      created_at: GoldenFileHelper::GOLDEN_NOW, updated_at: GoldenFileHelper::GOLDEN_NOW
    } ])
    activity.segment_efforts.create!(id: 9_301, segment_id: SEGMENT_ID, elapsed_seconds: 90, rank: 1, start_index: 10, end_index: 50)

    login(@user)
    get activity_path(activity, format: :json)

    assert_response :success
    # The share signature depends on the environment's secret key base, so the golden masks it.
    body = response.parsed_body
    assert_golden "activity_show", body.merge("share_url" => body["share_url"].sub(/--\h+\z/, "--<signature>"))
  end

  test "show of an activity without GPS" do
    activity = build_activity(NO_GPS_ID, points: 60, gps: false)
    login(@user)
    get activity_path(activity, format: :json)

    assert_response :success
    assert_nil response.parsed_body["track"]
    assert_golden "activity_show_no_gps"
  end

  test "show of an activity without sensors" do
    activity = build_activity(NO_SENSORS_ID, points: 60, sensors: false)
    login(@user)
    get activity_path(activity, format: :json)

    assert_response :success
    body = response.parsed_body
    assert_nil body["effort_score"]
    assert_nil body["heart_rate_zones"]
    assert_nil body["power_zones"]
    assert_golden "activity_show_no_sensors"
  end

  test "streams of a long ride are capped near 1,000 points, all the same length" do
    activity = build_activity(LONG_ID, points: 3_700)
    login(@user)
    get activity_streams_path(activity, format: :json)

    assert_response :success
    streams = response.parsed_body
    lengths = streams.values.map(&:size).uniq
    assert_equal 1, lengths.size, "series differ in length: #{streams.transform_values(&:size)}"
    assert_operator lengths.first, :<=, 1_000
    assert_operator lengths.first, :>, 900
    assert_equal 0, streams["elapsed_s"].first
    assert_golden "activity_streams_long"
  end

  test "streams of an activity without GPS has null coordinates" do
    activity = build_activity(NO_GPS_ID, points: 20, gps: false)
    login(@user)
    get activity_streams_path(activity, format: :json)

    streams = response.parsed_body
    assert_equal 20, streams["elapsed_s"].size
    assert streams["coordinate"].all?(&:nil?)
  end

  test "streams of an activity without sensors has null sensor values" do
    activity = build_activity(NO_SENSORS_ID, points: 20, sensors: false)
    login(@user)
    get activity_streams_path(activity, format: :json)

    streams = response.parsed_body
    %w[speed cadence power heart_rate].each { |key| assert streams[key].all?(&:nil?), key }
    assert_equal 20, streams["altitude"].size
  end
end
