# frozen_string_literal: true

require 'sentry-ruby'

Sentry.init do |config|
  config.dsn = 'https://f9342c9507ddd740d447627b8295c4be@o4508130833793024.ingest.us.sentry.io/4510706159386624'

  # Enable debug mode
  config.debug = true

  # Get breadcrumbs from logs
  config.breadcrumbs_logger = %i[sentry_logger http_logger]

  # Add data like request headers and IP for users
  config.send_default_pii = true

  # Enable tracing
  config.traces_sample_rate = 1.0

  # Enable logs
  config.enable_logs = true
end

require_relative 'app'

use Sentry::Rack::CaptureExceptions
run ChatbotApp
