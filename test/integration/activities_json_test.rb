require "test_helper"

# GET /activities.json: the native Activités list (docs/native-json-api.md).
class ActivitiesJsonTest < ActionDispatch::IntegrationTest
  golden_clock

  setup do
    @user = users(:lister)
    login(@user)
  end

  test "unauthenticated is a 401 unauthenticated envelope" do
    delete session_path
    get activities_path(format: :json)

    assert_response :unauthorized
    assert_equal "unauthenticated", response.parsed_body.dig("error", "code")
  end

  test "first page" do
    with_page_size(2) { get activities_path(format: :json) }

    assert_response :success
    assert_golden "activities_index_first_page"
  end

  test "following page" do
    with_page_size(2) do
      get activities_path(format: :json)
      get activities_path(format: :json, page: response.parsed_body["next_page"])
    end

    assert_response :success
    assert_nil response.parsed_body["next_page"]
    assert_golden "activities_index_following_page"
  end

  test "empty list" do
    @user.activities.destroy_all
    get activities_path(format: :json)

    assert_response :success
    assert_golden "activities_index_empty"
  end

  test "paging returns each activity exactly once, at the default size of 30" do
    @user.activities.destroy_all
    start = Time.utc(2026, 1, 1, 8)
    40.times do |i|
      # Pairs share a start_time to exercise the id tiebreaker.
      at = start + (i / 2).hours
      @user.activities.create!(name: "A#{i}", sport: "bike", start_time: at, end_time: at + 1.hour,
                               location: "X", active_time: "PT60S")
    end

    seen = []
    page = nil
    loop do
      get activities_path(format: :json, page: page)
      body = response.parsed_body
      seen.concat(body["activities"].map { it["id"] })
      assert_operator body["activities"].size, :<=, 30
      page = body["next_page"]
      break unless page
    end

    assert_equal @user.activities.pluck(:id).sort, seen.sort
    assert_equal seen.uniq, seen
  end

  test "another user's activities never appear" do
    get activities_path(format: :json)

    ids = response.parsed_body["activities"].map { it["id"] }
    assert_not_includes ids, activities(:one).id
    assert_not_includes ids, activities(:two).id
  end

  test "the web list is unchanged" do
    get activities_path

    assert_response :success
    assert_select "##{ActionView::RecordIdentifier.dom_id(activities(:lister_ride))}"
  end

  private
    def with_page_size(size)
      original = ActivitiesController.json_page_size
      ActivitiesController.json_page_size = size
      yield
    ensure
      ActivitiesController.json_page_size = original
    end
end
