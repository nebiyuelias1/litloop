# Skips Devise's "You need to sign in" flash in the native apps: they load
# every tab at launch, so the Profile tab's redirect would flash on the tour.
# For the same reason that redirect doesn't become the page to return to.
class AuthFailureApp < Devise::FailureApp
  NATIVE_APP = /(Turbo|Hotwire) Native/

  # Tabs whose start page needs an account. Their launch-time redirect isn't
  # a page the person asked for, so sign-in shouldn't return there.
  NATIVE_TAB_ROOTS = %w[/profile].freeze

  protected

  def store_location!
    # attempted_path: Warden has rewritten request.path by now.
    return if native_app? && NATIVE_TAB_ROOTS.include?(URI(attempted_path.to_s).path)

    super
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
