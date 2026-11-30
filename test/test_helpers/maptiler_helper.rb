# Stubs MapTiler's reverse-geocoding endpoint (what NominatimClient calls), so
# no test reaches the live API or spends the MapTiler key.
module MaptilerHelper
  REVERSE_GEOCODE_URL = %r{\Ahttps://api\.maptiler\.com/geocoding/[^/]+\.json}

  # Every test gets this by default (see test_helper.rb). Call it again with
  # another place, body or status to override it; the latest stub wins.
  def stub_reverse_geocode(place: "Paris", body: nil, status: 200)
    body ||= maptiler_reverse_geocode_body(place: place)
    stub_request(:get, REVERSE_GEOCODE_URL)
      .to_return(status: status, body: body.is_a?(String) ? body : body.to_json,
                 headers: { "Content-Type" => "application/json" })
  end

  # The fixture response with its municipality renamed to +place+.
  def maptiler_reverse_geocode_body(place: "Paris")
    JSON.parse(file_fixture("maptiler/reverse_geocode.json").read).tap do |body|
      body["features"].first["context"].find { |entry| entry["id"].start_with?("municipality.") }["text"] = place
    end
  end
end
