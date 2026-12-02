class GoogleLoginController < ApplicationController
  include AuthRateLimited

  # Slows token guessing and abuse of the provider key refetch.
  rate_limit_auth to: 10, within: 3.minutes, only: :oidc, with: -> { google_sign_in_failed(t("auth.rate_limited")) }

  # Google Sign-In (OpenID Connect): receives the id_token produced by the
  # Google Identity Services button (web, POST) or the native SDKs (GET, routed
  # into the app's WebView so the session cookie lands there). CSRF applies to
  # the POST — the caller is our own login page, same session.
  #
  # Both flows must echo this session's nonce (the native apps receive it in
  # the litloop://google-login link and pass it to the Google SDK), so a token
  # minted for another session — e.g. a link to this endpoint carrying an
  # attacker's token — cannot sign anyone in.
  def oidc
    # Hotwire Native may load the sign-in URL twice (a Turbo visit, then a
    # plain WebView load of the same URL). The first signs in and consumes the
    # nonce; the repeat must not report a failure. Signed-in requests do nothing
    # else here, so this can't be used to switch someone's account.
    # Plain path: the first load already rebuilt the app's tabs.
    return redirect_to(signed_in_root_path(current_user)) if user_signed_in? && request.get?

    claims = validated_claims
    return google_sign_in_failed(t("auth.google.failed")) unless claims

    user = find_or_create_user(claims)
    user.remember_me = true
    sign_in(user)
    # The request itself isn't logged (token in the URL; config/initializers/logtail.rb).
    Rails.logger.info("Google sign-in succeeded for user #{user.id} (#{request.post? ? "web" : "app"})")

    if request.post?
      render json: { status: "ok", redirect_url: after_sign_in_path_for(user) }
    else
      redirect_to after_sign_in_path_for(user)
    end
  rescue User::GoogleAccountConflict
    google_sign_in_failed(t("auth.google.account_exists"))
  rescue ActiveRecord::RecordInvalid => e
    Rails.logger.warn("Google sign-in could not save the user: #{e.message}")
    google_sign_in_failed(t("auth.google.failed"))
  end

  private

  # A concurrent first sign-in for the same person may create the account
  # between our lookup and insert; the retry then finds it.
  def find_or_create_user(claims)
    User.from_google_auth(claims)
  rescue ActiveRecord::RecordNotUnique
    User.from_google_auth(claims)
  end

  def google_sign_in_failed(message)
    Rails.logger.info("Google sign-in failed (#{request.post? ? "web" : "app"}): #{message}")
    if request.post?
      render json: { status: "error", error: message }, status: :unauthorized
    else
      redirect_to new_user_session_path, alert: message
    end
  end

  # The nonce is consumed on success, so the id_token cannot be replayed.
  def validated_claims
    nonce = session[:google_oidc_nonce]
    return nil if nonce.blank?

    claims = GoogleOidcValidator.validate(
      id_token: params[:id_token],
      client_id: GoogleOidcValidator.client_ids,
      nonce: nonce
    )
    return nil unless claims

    session.delete(:google_oidc_nonce)
    # One table for every provider's consumed nonces: they are random and
    # unique regardless of provider.
    TelegramSignInNonce.consume!(nonce)
    claims
  rescue TelegramSignInNonce::AlreadyUsed
    nil
  end
end
