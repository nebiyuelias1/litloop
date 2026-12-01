class GoogleLoginController < ApplicationController
  # Google Sign-In (OpenID Connect): receives the id_token produced by the
  # Google Identity Services button (web, POST) or the native SDKs (GET, routed
  # into the app's WebView so the session cookie lands there). CSRF applies to
  # the POST — the caller is our own login page, same session.
  def oidc
    claims = validated_claims

    if claims
      user = User.from_google_auth(claims)
      user.remember_me = true
      sign_in(user)
    end

    if request.post?
      if claims
        render json: { status: "ok", redirect_url: after_sign_in_path_for(user) }
      else
        render json: { status: "error", error: "Google sign-in failed." }, status: :unauthorized
      end
    elsif claims
      redirect_to after_sign_in_path_for(user)
    else
      redirect_to new_user_session_path, alert: "Google sign-in failed."
    end
  end

  private

  # The web flow must echo the session nonce, which is then consumed so the
  # id_token cannot be replayed. The native SDKs deliver the token through the
  # OS-verified Google account channel, so their GET requests skip it.
  def validated_claims
    nonce = nil
    if request.post?
      nonce = session[:google_oidc_nonce]
      return nil if nonce.blank?
    end

    claims = GoogleOidcValidator.validate(
      id_token: params[:id_token],
      client_id: GoogleOidcValidator.client_ids,
      nonce: nonce
    )
    return nil unless claims

    if nonce
      session.delete(:google_oidc_nonce)
      # One table for every provider's consumed nonces: they are random and
      # unique regardless of provider.
      TelegramSignInNonce.consume!(nonce)
    end

    claims
  rescue TelegramSignInNonce::AlreadyUsed
    nil
  end
end
