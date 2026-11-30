# Stubs MapTiler's reverse-geocoding endpoint, which `NominatimClient` calls
# whenever an upload is ingested with `reverse_geocode: true` (every
# `ActivitiesController#create`). Real HTTP is blocked in tests, so any test
# that ingests through the controller needs this.
module ReverseGeocodeHelper
  MAPTILER_GEOCODING = %r{\Ahttps://api\.maptiler\.com/geocoding/[^/?]+\.json}

  # Answers every reverse-geocode request with a town-level fixture whose
  # municipality is `place`. Returns the WebMock stub, for `assert_requested`.
  def stub_reverse_geocode(place: "Paris")
    body = JSON.parse(file_fixture("maptiler/reverse_geocode_town.json").read)
    body["features"].first["context"].each do |entry|
      entry["text"] = place if entry["id"].start_with?("municipality.")
    end

    stub_maptiler_geocoding(body: body.to_json)
  end

  # Answers every reverse-geocode request with the given raw response.
  def stub_maptiler_geocoding(body:, status: 200)
    stub_request(:get, MAPTILER_GEOCODING)
      .to_return(status: status, body: body, headers: { "Content-Type" => "application/json" })
  end
end
