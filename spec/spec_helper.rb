# frozen_string_literal: true

# Configure Rails Environment
ENV['RAILS_ENV'] = 'test'

require 'simplecov'
SimpleCov.start 'rails' do
  add_filter 'lib'
  add_filter 'spec'
end

require File.expand_path('dummy/config/environment.rb', __dir__)

require 'rspec/rails'
require 'webmock/rspec'
require 'ffaker'
require 'factory_bot_rails'

# Spree's factories, shared contexts (API v3 Store / Admin) and helpers
require 'spree/testing_support/factories'
require 'spree/testing_support/store'
require 'spree/testing_support/jobs'
require 'spree/testing_support/emails'
require 'spree/api/testing_support/factories'
require 'spree/api/testing_support/v3/base'
require 'spree_availability_notifications/factories'

WebMock.disable_net_connect!(allow_localhost: true)

# Requires supporting ruby files with custom matchers and macros, etc,
# in spec/support/ and its subdirectories.
Dir[File.join(File.dirname(__FILE__), 'support/**/*.rb')].each { |f| require f }

RSpec.configure do |config|
  config.use_transactional_fixtures = true
  config.infer_spec_type_from_file_location!
  config.filter_rails_from_backtrace!
  config.order = :random
  Kernel.srand config.seed

  config.include FactoryBot::Syntax::Methods
  config.include ActiveSupport::Testing::TimeHelpers
end

def json_response
  case body = JSON.parse(response.body)
  when Hash
    body.with_indifferent_access
  when Array
    body
  end
end
