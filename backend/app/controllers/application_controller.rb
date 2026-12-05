class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  around_action :set_time_zone
  helper_method :user_device_language, :telegram_oidc_nonce, :google_oidc_nonce, :google_sign_in_available?, :reset_native_navigation?

  # Before anything can sign someone in (Devise's password sign-in does it in
  # warden.authenticate!, ahead of #sign_in), so #sign_in can tell a change.
  prepend_before_action :remember_signed_in_user_key

  before_action :set_locale
  before_action :remember_chosen_locale
  after_action :show_form_errors_in_native_app
  before_action :show_flash_held_for_landing_page
  after_action :forget_flash_shown_on_landing_page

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

  # ?locale= wins (it rides on every link), then the member's saved language,
  # then English. The saved language is what the apps' tabs open in: they load
  # plain paths like /library.
  def set_locale
    I18n.locale = available_locale(params[:locale]) || saved_locale || I18n.default_locale
  end

  # Links leave ?locale= off when the page is already in the language they'd
  # fall back to anyway.
  def default_url_options
    (I18n.locale == (saved_locale || I18n.default_locale)) ? {} : { locale: I18n.locale }
  end

  # The language menu and Settings add ?choose_locale=1 to say "this is my
  # language now": save it on the account, then load the page without the flag.
  # The apps rebuild their tabs, so every tab switches, not just this one.
  CHOOSE_LOCALE_PARAM = "choose_locale".freeze

  def remember_chosen_locale
    return unless request.get? && params[CHOOSE_LOCALE_PARAM].present?

    if user_signed_in? && chosen_here? && current_user.locale != I18n.locale.to_s
      current_user.update_column(:locale, I18n.locale.to_s)
      @saved_locale = I18n.locale
      session[:reset_native_navigation] = true if hotwire_native_app?
    end

    # url_for, not request.path: a path like //other.site would leave this site.
    redirect_to url_for(request.query_parameters.except(CHOOSE_LOCALE_PARAM).merge(only_path: true))
  end

  # A GET that saves, so only from this site's own pages (or a typed URL), and
  # never Turbo's hover prefetch. Browsers without Sec-Fetch-Site still save.
  def chosen_here?
    return false if request.headers["X-Sec-Purpose"].to_s.include?("prefetch") || request.headers["Sec-Purpose"].to_s.include?("prefetch")

    request.headers["Sec-Fetch-Site"].blank? || %w[same-origin none].include?(request.headers["Sec-Fetch-Site"])
  end

  def available_locale(code)
    return if code.blank?

    I18n.available_locales.find { |locale| locale.to_s.casecmp?(code.to_s) }
  end

  # Not for renders without a request's Warden (e.g. broadcasts).
  def saved_locale
    return @saved_locale if defined?(@saved_locale)

    @saved_locale = (available_locale(current_user&.locale) if request.env["warden"])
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

  # Every sign-in path (Devise forms, password reset, Google, Telegram, LINE)
  # goes through here. Remember-me restores don't, so they never reset the app,
  # and neither does signing in again as whoever is already signed in.
  def sign_in(...)
    result = super
    session_changed! unless signed_in_user_key == @signed_in_user_key_at_start
    result
  end

  # Sign out and account deletion. After super: Devise resets the session.
  def sign_out(...)
    signed_in_before = signed_in_user_key.present?
    result = super
    if signed_in_before
      session_changed!
      # The sign-in pages the apps now load make these; see session_changed!.
      google_oidc_nonce
      telegram_oidc_nonce
    end
    result
  end

  # The apps then reload every tab at once. With cookie sessions each of those
  # requests writes the whole session back, and the last one wins, so a value
  # one tab creates can be lost: e.g. the CSRF token, which Devise drops on
  # sign-in and sign-out (another tab's Sign out would then fail the check).
  # Make such values now, so every tab starts from, and keeps, the same ones.
  def session_changed!
    @session_changed = true
    session[:reset_native_navigation] = true if hotwire_native_app?
    form_authenticity_token
  end

  def remember_signed_in_user_key
    @signed_in_user_key_at_start = signed_in_user_key
  end

  # Warden's session entry for the signed-in user (no database lookup).
  def signed_in_user_key
    session["warden.user.user.key"]
  end

  # True once, on the first page rendered after a sign-in or sign-out. The apps
  # then drop the pages from before it (otherwise Back leads to the sign-in
  # page, or to the signed-out profile) via the bridge--session component.
  # The landing page has loaded by then, so the rebuild loads it again:
  # flows that redirect via after_sign_in/out_path_for avoid that below.
  # Its messages would be gone by the reload, so they wait for it instead.
  def reset_native_navigation?
    return false unless session.delete(:reset_native_navigation).present? && hotwire_native_app?

    hold_flash_for_landing_page(request.fullpath)
    true
  end

  def after_sign_in_path_for(resource)
    native_session_changed_path(stored_location_for(resource) || super)
  end

  # Signed out, the saved language is gone: carry it in the URL instead.
  def after_sign_out_path_for(scope)
    path = (I18n.locale == I18n.default_locale) ? super : root_path(locale: I18n.locale)
    native_session_changed_path(path)
  end

  # Apps that know /session_changed catch it before it loads, rebuild their
  # tabs and then load `path`, so the landing page loads once. If it loads
  # anyway (a redirect inside a request), it sends the rebuild itself.
  # Only when this request signed someone in or out: Devise also uses these
  # paths to turn away a signed-in visitor from the sign-in page.
  def native_session_changed_path(path)
    return path unless @session_changed && native_session_reset_supported?

    session.delete(:reset_native_navigation)
    hold_flash_for_landing_page(path)
    session_changed_path(to: path)
  end

  LANDING_FLASH_COOKIE = :landing_flash
  LANDING_FLASH_TTL = 1.minute

  # The rebuild reloads every tab at once, so the next request is often
  # another tab's (Profile's sign-in page), not the landing page. Keep
  # "Signed out successfully." and the like for the landing page instead.
  # In a cookie of its own: the parallel tab requests each write the session
  # back, so a slower one would restore a message kept there after it showed.
  def hold_flash_for_landing_page(path)
    messages = flash.to_hash.slice("notice", "alert").select { |_, msg| msg.is_a?(String) && msg.present? }
    return if messages.empty?

    messages.each_key { |key| flash.delete(key) }
    cookies.signed[LANDING_FLASH_COOKIE] = {
      value: { "path" => path_only(path), "messages" => messages },
      expires: LANDING_FLASH_TTL.from_now,
      httponly: true
    }
  end

  def show_flash_held_for_landing_page
    held = cookies.signed[LANDING_FLASH_COOKIE]
    return unless held.is_a?(Hash) && held["messages"].is_a?(Hash)
    return unless request.get? && !turbo_frame_request? && path_only(request.path) == held["path"]

    held["messages"].each { |key, msg| flash.now[key] = msg }
    @landing_flash_shown = true
  end

  # Not if the landing page redirected (e.g. to the tour): the next page shows it.
  def forget_flash_shown_on_landing_page
    cookies.delete(LANDING_FLASH_COOKIE) if @landing_flash_shown && !response.redirect?
  end

  def path_only(path)
    path = path.to_s.split(/[?#]/, 2).first.to_s
    path == "/" ? path : path.chomp("/")
  end

  # Builds released before this don't list the component; they keep the
  # plain redirect (and the reset on the landing page, if they support it).
  NATIVE_SESSION_COMPONENT = /bridge-components: \[(?:[^\]]*\s)?session(?:\s[^\]]*)?\]/

  def native_session_reset_supported?
    hotwire_native_app? && request.user_agent.to_s.match?(NATIVE_SESSION_COMPONENT)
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

  # Forms that aren't Turbo forms (sign up, for one) are full page loads in the
  # apps, and Hotwire Native swaps a 422 for its "Error loading page" screen.
  # Send the same page with 200 so the errors beside the fields show. Turbo
  # requests and browsers keep the 422. (Sign in fails in AuthFailureApp#recall.)
  def show_form_errors_in_native_app
    return unless response.status == 422 && hotwire_native_app?
    # Only full HTML pages: fetch() callers (ratings, likes) read the 422.
    return unless response.media_type == "text/html" && !request.xhr?
    return if request.headers["X-Turbo-Request-Id"].present?

    response.status = 200
  end

  def user_device_language
    @user_device_language ||= begin
      lang = request.env["HTTP_ACCEPT_LANGUAGE"]&.split(",")&.first
      (lang.presence || "EN").upcase
    end
  end
end
