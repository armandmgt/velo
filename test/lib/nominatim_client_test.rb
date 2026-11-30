require "test_helper"

class NominatimClientTest < ActiveSupport::TestCase
  test "resolves to the most specific place in the context, by PLACE_PRIORITY" do
    stub_reverse_geocode(place: "Paris")

    assert_equal "Paris", NominatimClient.new.reverse_geocode(48.8566, 2.3522)
    assert_requested :get, "https://api.maptiler.com/geocoding/2.3522,48.8566.json",
                     query: hash_including({})
  end

  test "a locality wins over the municipality, county and region" do
    body = maptiler_reverse_geocode_body
    body["features"].first["context"].unshift({ "id" => "locality.1", "text" => "Le Sappey" })
    stub_reverse_geocode(body: body)

    assert_equal "Le Sappey", NominatimClient.new.reverse_geocode(45.26, 5.78)
  end

  test "a rural point with no town falls back to the next kind present rather than the country" do
    stub_reverse_geocode(body: feature_body(
      "place_type" => [ "poi" ], "text" => "Col de Porte",
      "context" => [ { "id" => "region.84", "text" => "Auvergne-Rhône-Alpes" }, { "id" => "country.fr", "text" => "France" } ]
    ))

    assert_equal "Auvergne-Rhône-Alpes", NominatimClient.new.reverse_geocode(45.29, 5.77)
  end

  test "with no known place in the context, falls back to the feature's own name" do
    stub_reverse_geocode(body: feature_body("place_type" => [ "poi" ], "text" => "Col de Porte", "context" => []))

    assert_equal "Col de Porte", NominatimClient.new.reverse_geocode(45.29, 5.77)
  end

  test "never falls back to a road's name" do
    stub_reverse_geocode(body: feature_body("place_type" => [ "road" ], "text" => "D512", "context" => []))

    assert_nil NominatimClient.new.reverse_geocode(45.29, 5.77)
  end

  test "returns nil when there is no feature at all" do
    stub_reverse_geocode(body: { "type" => "FeatureCollection", "features" => [] })

    assert_nil NominatimClient.new.reverse_geocode(0, 0)
  end

  test "returns nil on a non-success response" do
    stub_reverse_geocode(body: { "message" => "Invalid key" }, status: 403)

    assert_nil NominatimClient.new.reverse_geocode(48.8566, 2.3522)
  end

  private

  def feature_body(feature)
    { "type" => "FeatureCollection", "features" => [ { "type" => "Feature" }.merge(feature) ] }
  end
end
