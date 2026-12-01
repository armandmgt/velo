require "test_helper"

# The writes the native detail and dashboard make (ADR 0008, ADR 0009, #67):
# partial update, delete, and Retirer / Rétablir (the `removed` flag) on a best effort.
class ActivityWritesJsonTest < ActionDispatch::IntegrationTest
  golden_clock

  setup do
    @user = users(:one)
    @activity = activities(:one)
    @headers = bearer_for(@user)
  end

  # PATCH /activities/:id.json

  test "patch changes only the sent fields" do
    patch activity_path(@activity, format: :json), params: { activity: { description: "Nouvelle" } }, headers: @headers

    assert_response :success
    assert_golden "activity_update_description"
    @activity.reload
    assert_equal "Nouvelle", @activity.description
    assert_equal "Sortie VTT", @activity.name
  end

  test "patch of visibility returns the share url" do
    patch activity_path(@activity, format: :json), params: { activity: { visibility: "shareable" } }, headers: @headers

    assert_response :success
    assert_equal "shareable", @activity.reload.visibility
    assert_equal shared_activity_url(@activity.signed_id(purpose: :share)), response.parsed_body["share_url"]
    # The signature depends on the environment's secret key base, so the golden masks it.
    masked = response.parsed_body.merge("share_url" => response.parsed_body["share_url"].sub(/--\h+\z/, "--<signature>"))
    assert_golden "activity_update_visibility", masked
  end

  test "patch of visibility back to private has no share url" do
    @activity.update!(visibility: "shareable")
    patch activity_path(@activity, format: :json), params: { activity: { visibility: "private" } }, headers: @headers

    assert_response :success
    assert_golden "activity_update_visibility_private"
    assert_equal "private", @activity.reload.visibility
  end

  test "a sport change that drops the gear returns the cleared gear" do
    @activity.update!(gear: gears(:road_bike))
    patch activity_path(@activity, format: :json), params: { activity: { sport: "run" } }, headers: @headers

    assert_response :success
    assert_nil response.parsed_body["gear_id"]
    assert_nil @activity.reload.gear_id
  end

  test "patch can't replace what was set at upload" do
    @activity.update!(recording_uuid: "6f1c2a1e-0000-4000-8000-000000000001")
    patch activity_path(@activity, format: :json),
          params: { activity: { name: "Ma sortie", recording_uuid: "6f1c2a1e-0000-4000-8000-000000000002" } }, headers: @headers

    assert_response :success
    assert_equal "6f1c2a1e-0000-4000-8000-000000000001", @activity.reload.recording_uuid
  end

  test "naming a pending activity clears name_pending" do
    @activity.update!(name_pending: true)
    patch activity_path(@activity, format: :json), params: { activity: { name: "Ma sortie" } }, headers: @headers

    assert_response :success
    assert_golden "activity_update_name"
    assert_not @activity.reload.name_pending
  end

  test "patch without the name leaves name_pending alone" do
    @activity.update!(name_pending: true)
    patch activity_path(@activity, format: :json), params: { activity: { description: "x" } }, headers: @headers

    assert @activity.reload.name_pending
  end

  test "a blank name is a 422 validation_failed envelope" do
    patch activity_path(@activity, format: :json), params: { activity: { name: "" } }, headers: @headers

    assert_response :unprocessable_content
    assert_equal "validation_failed", response.parsed_body.dig("error", "code")
    assert_equal [ "blank" ], response.parsed_body.dig("error", "fields", "name")
    assert_equal "Sortie VTT", @activity.reload.name
  end

  test "patch without credentials is a 401" do
    patch activity_path(@activity, format: :json), params: { activity: { name: "x" } }

    assert_response :unauthorized
  end

  test "patch of another user's activity is a 404" do
    patch activity_path(activities(:two), format: :json), params: { activity: { name: "x" } }, headers: @headers

    assert_response :not_found
    assert_equal "Course à pied", activities(:two).reload.name
  end

  # DELETE /activities/:id.json

  test "delete is a 204" do
    assert_difference -> { Activity.count }, -1 do
      delete activity_path(@activity, format: :json), headers: @headers
    end

    assert_response :no_content
    assert_empty response.body
  end

  test "delete without credentials is a 401" do
    assert_no_difference -> { Activity.count } do
      delete activity_path(@activity, format: :json)
    end

    assert_response :unauthorized
  end

  test "delete of another user's activity is a 404" do
    assert_no_difference -> { Activity.count } do
      delete activity_path(activities(:two), format: :json), headers: @headers
    end

    assert_response :not_found
  end

  # PATCH /best_efforts/:id.json { best_effort: { removed: } }

  test "removing a best effort returns it" do
    effort = best_efforts(:hundred_k)
    patch best_effort_path(effort, format: :json), params: { best_effort: { removed: true } }, headers: @headers

    assert_response :success
    assert effort.reload.removed?
    assert_golden "best_effort_update_removed"
  end

  test "restoring a best effort returns it" do
    effort = best_efforts(:hundred_k)
    effort.remove!
    patch best_effort_path(effort, format: :json), params: { best_effort: { removed: false } }, headers: @headers

    assert_response :success
    assert_not effort.reload.removed?
    assert_golden "best_effort_update_restored"
  end

  test "best effort patch without credentials is a 401" do
    effort = best_efforts(:hundred_k)
    patch best_effort_path(effort, format: :json), params: { best_effort: { removed: true } }

    assert_response :unauthorized
    assert_not effort.reload.removed?
  end

  test "best effort patch of another user's effort is a 404" do
    effort = activities(:two).best_efforts.create!(distance: "10k", elapsed_seconds: 2400, rank: 1)
    patch best_effort_path(effort, format: :json), params: { best_effort: { removed: true } }, headers: @headers

    assert_response :not_found
    assert_not effort.reload.removed?
  end
end
