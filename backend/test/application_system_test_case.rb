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

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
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

  # Signs in through the real UI. Turbo drives the form submissions with
  # async fetches, so we wait for each navigation to settle before
  # returning - otherwise a pending redirect can race and override the
  # test's next visit (landing on the wrong page).
  def login_as(user)
    # Sign out lives in Settings (signed-out visitors are sent to sign in).
    visit edit_user_registration_path
    if page.has_button?("Sign out")
      click_on "Sign out"
      assert_no_button "Sign out"
    end
    visit new_user_session_path
    fill_in "Email", with: user.email
    fill_in "Password", with: "password123"
    click_on "Sign in"
    assert_no_button "Sign in"
  end
end
