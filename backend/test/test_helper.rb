ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "minitest/mock"

# ...
module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # Requests set I18n.locale (ApplicationController#set_locale) and it stays
    # set on the thread, so a test that ends on another locale would leak it
    # into whatever test runs next (e.g. "can't be blank" in Chinese).
    teardown { I18n.locale = I18n.default_locale }

    # Add more helper methods to be used by all tests here...
  end
end
