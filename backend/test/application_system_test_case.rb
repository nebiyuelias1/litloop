require "test_helper"

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  # Slower CI machines (e.g. the self-hosted Mac mini) can take longer than
  # Capybara's 2s default to finish a Turbo navigation. CI raises it via
  # CAPYBARA_MAX_WAIT; local runs keep the default.
  Capybara.default_max_wait_time = Float(ENV.fetch("CAPYBARA_MAX_WAIT", Capybara.default_max_wait_time))

  if ENV["CAPYBARA_SERVER_PORT"]
    served_by host: "rails-app", port: ENV["CAPYBARA_SERVER_PORT"]

    driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1400 ], options: {
      browser: :remote,
      url: "http://#{ENV["SELENIUM_HOST"]}:4444"
    }
  else
    # Pin Chrome so the self-hosted Mac mini's auto-updating Chrome can't
    # break the suite. Newer Chrome rejects the `origin: "*"` that Capybara
    # 3.40 sends to Storage.clearDataForOrigin on reset, which errors every
    # teardown and leaks sessions between tests. Selenium Manager downloads
    # and caches this Chrome for Testing version when the installed Chrome
    # differs. Override with CHROME_VERSION to try a different one.
    driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1400 ] do |options|
      options.browser_version = ENV.fetch("CHROME_VERSION", "158")
    end
  end

  private

  # Signs in through the real UI. Turbo drives the form submissions with
  # async fetches, so we wait for each navigation to settle before
  # returning - otherwise a pending redirect can race and override the
  # test's next visit (landing on the wrong page).
  def login_as(user)
    visit profile_path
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
