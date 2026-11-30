require "test_helper"
require "rake"

# The App Review account is seeded in production by `review_account:seed`; this
# runs it twice and checks that every v1 screen (dashboard, list, detail,
# planner) has content, and that the second run changed nothing.
class ReviewAccountTest < ActionDispatch::IntegrationTest
  EMAIL = "review@example.com".freeze

  setup do
    Rails.application.load_tasks unless Rake::Task.task_defined?("review_account:seed")
    @original_env = ENV.to_h.slice("EMAIL", "SMOKE_ACCOUNT_EMAIL", "REVIEW_ACCOUNT_PASSWORD")
    ENV["REVIEW_ACCOUNT_PASSWORD"] = "review-password"
    ENV.delete("SMOKE_ACCOUNT_EMAIL")
  end

  teardown do
    %w[ EMAIL SMOKE_ACCOUNT_EMAIL REVIEW_ACCOUNT_PASSWORD ].each { |key| ENV.delete(key) }
    ENV.update(@original_env)
  end

  def run_task(email = EMAIL)
    ENV["EMAIL"] = email
    task = Rake::Task["review_account:seed"]
    task.reenable
    capture_io { task.invoke }
  end

  def counts(user)
    [ user.activities.count, ActivityDataPoint.where(activity: user.activities).count, user.gears.count,
      GearComponent.where(gear: user.gears).count, user.planned_routes.count, User.count ]
  end

  test "seeding twice leaves one copy" do
    run_task
    user = User.find_by!(email_address: EMAIL)
    first = counts(user)

    out, = run_task

    assert_equal first, counts(user.reload)
    assert_match(/already existed/, out)
  end

  test "every v1 screen has content" do
    run_task
    user = User.find_by!(email_address: EMAIL)
    run_task

    # Dashboard
    periods = DashboardStats.new(user).periods
    assert_equal %w[ week month year all ], periods.map { |period| period[:key] }
    assert periods.all? { |period| period[:active_count].to_i.positive? }, "every period has activity"
    assert user.activities.awaiting_name.one?
    assert user.overdue_gear_components.any?, "a component is overdue"
    assert PersonalRecords.new(user, category: :cycling).years.any?

    # List
    assert_operator user.activities.count, :>=, 30
    assert_operator user.activities.where("start_time < ?", 3.months.ago).count, :>, 0
    assert_equal %w[ bike run ], user.activities.distinct.pluck(:sport).sort

    # Detail
    ride = user.activities.where(sport: "bike").order(start_time: :desc).where(name_pending: false).first
    assert ride.path.present?
    assert_operator ride.activity_data_points.where.not(location: nil).count, :>, 100
    assert ride.chart_data[:datasets].all? { |dataset| dataset[:data].compact.any? }

    # Planner
    route = user.planned_routes.sole
    assert_operator route.path_coordinates.size, :>, 10
    assert_operator route.distance_meters, :>, 1_000

    # And the screens render for the account's own login.
    post session_path, params: { user: { email_address: EMAIL, password: "review-password" } }
    get root_path
    assert_response :success
    get activities_path
    assert_response :success
    assert_includes response.body, "Boucle vallonnée"
    get activity_path(ride)
    assert_response :success
    get planned_routes_path
    assert_response :success
    assert_includes response.body, ReviewAccount::ROUTE_NAME
  end

  test "refuses the smoke account and leaves it untouched" do
    smoke = User.create!(email_address: "smoke@example.com", password: "password")
    ENV["SMOKE_ACCOUNT_EMAIL"] = "Smoke@example.com"

    assert_raises(SystemExit) { capture_io { run_task("smoke@example.com") } }

    assert_equal 0, smoke.activities.count
    assert_equal 0, smoke.gears.count
  end

  test "refuses an account holding data it did not seed" do
    assert_no_difference -> { Activity.count } do
      assert_raises(SystemExit) { capture_io { run_task(users(:one).email_address) } }
    end
  end

  test "refuses without an EMAIL" do
    assert_raises(SystemExit) { capture_io { run_task("") } }
  end
end
