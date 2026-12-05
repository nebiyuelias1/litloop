class Users::PasswordsController < Devise::PasswordsController
  include AuthRateLimited

  # Each request sends an email.
  rate_limit_auth to: 5, within: 15.minutes

  # Settings emails this link to signed-in members (no password yet), so
  # opening it mustn't turn them away as "already signed in".
  skip_before_action :require_no_authentication, only: [ :edit, :update ]
end
