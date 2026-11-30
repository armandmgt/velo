# frozen_string_literal: true

ReActionView.configure do |config|
  # Intercept .html.erb templates and process them with `Herb::Engine` for enhanced features
  config.intercept_erb = true

  # Enable debug mode in development (adds debug attributes to HTML), except under
  # the native dev profile (`bin/dev-native`, see config/environments/development.rb).
  config.debug_mode = Rails.env.development? && !Rails.configuration.x.native_dev
end
