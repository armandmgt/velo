require "test_helper"

class BestEffortsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @effort = activities(:two).best_efforts.create!(distance: "5k", elapsed_seconds: 1_500,
                                                    start_index: 0, end_index: 1, rank: 1)
  end

  test "the owner removes and restores an effort" do
    login(users(:two))

    patch best_effort_url(@effort), params: { best_effort: { removed: true } }
    assert_redirected_to activity_url(activities(:two))
    assert @effort.reload.removed?

    patch best_effort_url(@effort), params: { best_effort: { removed: false } }
    assert_not @effort.reload.removed?
  end

  test "nobody else can touch it" do
    login(users(:one))

    patch best_effort_url(@effort), params: { best_effort: { removed: true } }

    assert_response :not_found
    assert_not @effort.reload.removed?
  end
end
