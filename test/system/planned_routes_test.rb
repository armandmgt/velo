require "application_system_test_case"

class PlannedRoutesTest < ApplicationSystemTestCase
  test "the route planner's map initialises" do
    login(users(:one))
    visit new_planned_route_url

    assert_selector "canvas.maplibregl-canvas", wait: 15
  end

  test "changing a planned route's visibility updates the share section without a reload" do
    login(users(:one))
    planned_route = planned_routes(:one)
    visit planned_route_url(planned_route)
    page.execute_script("window.__notReloaded = true")
    assert_no_text "Partager — copier le lien"

    find("label", text: "Lien partageable").click

    assert_text "Partager — copier le lien"
    assert page.evaluate_script("window.__notReloaded"), "the page should not have reloaded"
    assert_equal "shareable", planned_route.reload.visibility
  end
end
