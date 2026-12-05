require "test_helper"

# Capybara 3.40 ends every Chrome reset with Storage.clearDataForOrigin for
# origin "*", which ChromeDriver 158+ rejects ("* is not a valid URL"). That
# errors every teardown and leaks sessions between tests. Clear cookies and
# the app server's storage directly instead.
module ChromeResetWithoutWildcardOrigin
  private

  def execute_cdp(cmd, params = {})
    super
  rescue Selenium::WebDriver::Error::InvalidArgumentError
    raise unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

    super("Network.clearBrowserCookies")
    origin = Capybara.current_session.server&.base_url
    super(cmd, **params, origin: origin) if origin
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeResetWithoutWildcardOrigin)

# Book search falls back to Google Books when the local catalogue has few
# matches. In the browser tests that meant real API calls: slow, rate limited
# (429s on CI) and a tripped circuit breaker. Search only the local books here;
# the provider has its own tests with stubbed HTTP. Only while a system test
# runs, so those provider tests still reach the real code in a shared run
# (e.g. test:all).
module NoGoogleBooksInSystemTests
  mattr_accessor :active, default: false

  def search
    NoGoogleBooksInSystemTests.active ? [] : super
  end
end
BookLookup::Providers::GoogleBooks.prepend(NoGoogleBooksInSystemTests)

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  include Warden::Test::Helpers

  # Rails only runs tests in parallel from 50 tests up, and there are fewer
  # system tests, so they ran one after another. Run them in parallel, each
  # worker with its own database, app server and Chrome. Capped, as each
  # Chrome is heavy; SYSTEM_TEST_WORKERS (or PARALLEL_WORKERS) overrides it.
  # The remote Selenium setup serves the app on one fixed port, so it stays serial.
  unless ENV["CAPYBARA_SERVER_PORT"]
    parallelize workers: Integer(ENV.fetch("SYSTEM_TEST_WORKERS", [ Concurrent.processor_count, 4 ].min)), threshold: 0
  end

  setup { NoGoogleBooksInSystemTests.active = true }

  teardown do
    Warden.test_reset!
    NoGoogleBooksInSystemTests.active = false
  end

  # Slower CI machines (e.g. the self-hosted Mac mini) can take longer than
  # Capybara's 2s default to finish a Turbo navigation. CI raises it via
  # CAPYBARA_MAX_WAIT; local runs keep the default.
  Capybara.default_max_wait_time = Float(ENV.fetch("CAPYBARA_MAX_WAIT", Capybara.default_max_wait_time))

  # After a real sign-in, Chrome 158+ warns that the fixtures' password was
  # found in a data breach. That browser dialog takes every click until it is
  # closed, so the next click_on silently does nothing (e.g. accept_confirm
  # raises ModalNotFound). Turn off the password manager and leak detection.
  def self.disable_password_manager(options)
    options.add_preference("credentials_enable_service", false)
    options.add_preference("profile.password_manager_enabled", false)
    options.add_preference("profile.password_manager_leak_detection", false)
    options.add_argument("--disable-features=PasswordLeakDetection")
  end

  if ENV["CAPYBARA_SERVER_PORT"]
    served_by host: "rails-app", port: ENV["CAPYBARA_SERVER_PORT"]

    driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1400 ], options: {
      browser: :remote,
      url: "http://#{ENV["SELENIUM_HOST"]}:4444"
    } do |options|
      disable_password_manager(options)
    end
  else
    # Set CHROME_VERSION to test against a specific Chrome for Testing build
    # (Selenium Manager downloads it); otherwise the installed Chrome is used.
    driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1400 ] do |options|
      options.browser_version = ENV["CHROME_VERSION"] if ENV["CHROME_VERSION"]
      disable_password_manager(options)
    end
  end

  private

  # Signs the user in directly (Warden's test mode), taking effect on the next
  # page visit, without going through the sign-in form. "signing in through
  # the form" in auth_test.rb covers the form itself.
  def login_as(user)
    Warden.test_mode!
    super(user, scope: :user)
  end
end
