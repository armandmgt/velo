ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "webmock/minitest"
require_relative "test_helpers/session_test_helper"
require_relative "test_helpers/map_track_helper"
require_relative "test_helpers/golden_file_helper"
require_relative "test_helpers/maptiler_helper"

# No test talks to a third party: an unstubbed request fails with its URL.
# Localhost stays open for the Capybara server and the Selenium driver.
WebMock.disable_net_connect!(allow_localhost: true)

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    include MaptilerHelper

    setup { stub_reverse_geocode }

    def login(user, password = "password")
      post session_path, params: { user: { email_address: user.email_address, password: password } }
    end
  end
end
