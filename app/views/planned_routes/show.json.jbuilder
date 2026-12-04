# What the native editor opens with: the summary plus waypoints and the stored
# route, so no BRouter call is needed.
json.partial! "planned_routes/route", planned_route: @planned_route
json.waypoints @planned_route.waypoints
json.coordinates @planned_route.path_coordinates
json.elevation_samples @planned_route.elevation_samples || []
