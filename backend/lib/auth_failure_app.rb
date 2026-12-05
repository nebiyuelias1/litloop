# Skips Devise's "You need to sign in" flash in the native apps: they load
# every tab at launch, so the Profile tab's redirect would flash on the tour.
# For the same reason that redirect doesn't become the page to return to.
class AuthFailureApp < Devise::FailureApp
  NATIVE_APP = /(Turbo|Hotwire) Native/

  # Tabs whose start page needs an account. Their launch-time redirect isn't
  # a page the person asked for, so sign-in shouldn't return there.
  NATIVE_TAB_ROOTS = %w[/profile].freeze

  # A wrong password re-renders the sign-in page with 422. The sign-in form
  # isn't a Turbo form, so in the apps that's a full page load, and Hotwire
  # Native shows its own "Error loading page" for any error status instead of
  # our page. Answer those with 200 so the form and its message show.
  def recall
    super
    response[0] = 200 if response[0] == 422 && native_app? && request.format.html? &&
      request.headers["X-Turbo-Request-Id"].blank?
  end

  protected

  # Only for builds that rebuild their tabs after signing in (bridge
  # component "session"). Older ones still return to /profile, as before.
  NATIVE_SESSION_COMPONENT = /bridge-components: \[(?:[^\]]*\s)?session(?:\s[^\]]*)?\]/

  def store_location!
    return if native_session_reset_app? && NATIVE_TAB_ROOTS.include?(attempted_tab_path)

    super
  end

  # attempted_path: Warden has rewritten request.path by now.
  def attempted_tab_path
    path = attempted_path.to_s.split(/[?#]/, 2).first.to_s
    path == "/" ? path : path.chomp("/")
  end

  def native_session_reset_app?
    native_app? && NATIVE_SESSION_COMPONENT.match?(request.user_agent.to_s)
  end

  def is_flashing_format?
    super && !(sign_in_required? && native_app?)
  end

  def native_app?
    NATIVE_APP.match?(request.user_agent.to_s)
  end

  # No warden message (e.g. `authenticate :user` routes) means :unauthenticated.
  def sign_in_required?
    (warden_message || :unauthenticated) == :unauthenticated
  end
end
