class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  around_action :set_time_zone
  helper_method :user_device_language, :telegram_oidc_nonce, :google_oidc_nonce, :google_sign_in_available?, :reset_native_navigation?

  before_action :set_locale
  before_action :show_flash_held_for_landing_page

  protected

  # Telegram Login (OIDC) replay protection: a nonce generated for this session
  # is included in the id_token and verified server-side on sign-in. It persists
  # until consumed so Turbo-restored login pages still validate.
  def telegram_oidc_nonce
    session[:telegram_oidc_nonce] ||= SecureRandom.hex(16)
  end

  # Same replay protection for Google Sign-In (web and native apps).
  def google_oidc_nonce
    session[:google_oidc_nonce] ||= SecureRandom.hex(16)
  end

  # App builds that can hand litloop://google-login to the native Google SDK
  # add this marker to their user agent (Hotwire applicationUserAgentPrefix).
  # Builds released before Google Sign-In don't, and would 404 on the link.
  NATIVE_GOOGLE_SIGN_IN_MARKER = "google-sign-in".freeze

  def google_sign_in_available?
    return false if ENV["GOOGLE_CLIENT_ID"].blank?
    return true unless hotwire_native_app?

    request.user_agent.to_s.include?(NATIVE_GOOGLE_SIGN_IN_MARKER)
  end

  def set_locale
    locale = params[:locale]
    matched_locale = I18n.available_locales.find { |l| l.to_s.downcase == locale.to_s.downcase }
    I18n.locale = (matched_locale || I18n.default_locale)
  end

  def default_url_options
    (I18n.locale == I18n.default_locale) ? {} : { locale: I18n.locale }
  end

  def set_time_zone(&block)
    # Some browsers report a fixed-offset identifier (e.g. "Etc/GMT 5") from
    # Intl.DateTimeFormat(), which is not a valid ActiveSupport::TimeZone name.
    # Fall back to the app default zone instead of raising.
    time_zone = Time.find_zone(cookies[:user_time_zone]) || Time.zone.name
    Time.use_zone(time_zone, &block)
  end

  ONBOARDED_COOKIE = :onboarded

  def remember_onboarded
    cookies.permanent[ONBOARDED_COOKIE] = "1" if hotwire_native_app?
  end

  def onboarding_pending?
    hotwire_native_app? && !user_signed_in? && cookies[ONBOARDED_COOKIE].blank?
  end

  # Every sign-in path (Devise forms, sign up, Google, Telegram, LINE) goes
  # through here. Remember-me restores don't, so they never reset the app.
  def sign_in(...)
    result = super
    session_changed!
    result
  end

  # Sign out and account deletion. After super: Devise resets the session.
  def sign_out(...)
    result = super
    session_changed!
    result
  end

  def session_changed!
    session[:reset_native_navigation] = true
    # Devise drops the CSRF token on sign-in and sign-out. Make the new one
    # now: the apps then reload every tab at once, and each request would
    # otherwise make its own, with only one surviving in the session cookie.
    # Forms on the other tabs (e.g. Sign out) would then fail the check.
    form_authenticity_token
  end

  # True once, on the first page rendered after a sign-in or sign-out. The apps
  # then drop the pages from before it (otherwise Back leads to the sign-in
  # page, or to the signed-out profile) via the bridge--session component.
  # The landing page has loaded by then, so the rebuild loads it again:
  # flows that redirect via after_sign_in/out_path_for avoid that below.
  def reset_native_navigation?
    session.delete(:reset_native_navigation).present? && hotwire_native_app?
  end

  def after_sign_in_path_for(resource)
    native_session_changed_path(stored_location_for(resource) || super)
  end

  def after_sign_out_path_for(scope)
    native_session_changed_path(super)
  end

  # Apps that know /session_changed catch it before it loads, rebuild their
  # tabs and then load `path`, so the landing page loads once. If it loads
  # anyway (a redirect inside a request), it sends the rebuild itself.
  def native_session_changed_path(path)
    return path unless native_session_reset_supported?

    session.delete(:reset_native_navigation)
    hold_flash_for_landing_page(path)
    session_changed_path(to: path)
  end

  HELD_FLASH_KEY = :flash_for_landing_page
  HELD_FLASH_TTL = 1.minute

  # The rebuild reloads every tab at once, so the next request is often
  # another tab's (Profile's sign-in page), not the landing page. Keep
  # "Signed out successfully." and the like for the landing page instead.
  def hold_flash_for_landing_page(path)
    messages = flash.to_hash.slice("notice", "alert").select { |_, msg| msg.is_a?(String) && msg.present? }
    return if messages.empty?

    messages.each_key { |key| flash.delete(key) }
    session[HELD_FLASH_KEY] = { "path" => URI(path).path, "messages" => messages, "at" => Time.current.to_i }
  end

  def show_flash_held_for_landing_page
    held = session[HELD_FLASH_KEY]
    return if held.blank?

    expired = held["at"].to_i < HELD_FLASH_TTL.ago.to_i
    landed = request.get? && !turbo_frame_request? && request.path == held["path"]
    return unless expired || landed

    session.delete(HELD_FLASH_KEY)
    held["messages"].each { |key, msg| flash.now[key] = msg } if landed && !expired
  end

  # Builds released before this don't list the component; they keep the
  # plain redirect (and the reset on the landing page, if they support it).
  def native_session_reset_supported?
    hotwire_native_app? && request.user_agent.to_s.match?(/bridge-components: \[[^\]]*\bsession\b/)
  end

  def after_sign_up_path_for(resource)
    stored_location_for(resource) || super
  end

  def authorize_club_owner!(club, redirect_url: nil)
    unless club.owner == current_user || club.book_club_members.exists?(user: current_user, role: :admin)
      redirect_to (redirect_url || book_club_path(club)), alert: "You are not authorized to perform this action."
    end
  end

  private

  def user_device_language
    @user_device_language ||= begin
      lang = request.env["HTTP_ACCEPT_LANGUAGE"]&.split(",")&.first
      (lang.presence || "EN").upcase
    end
  end
end
