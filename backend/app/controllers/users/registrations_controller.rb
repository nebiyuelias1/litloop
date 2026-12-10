class Users::RegistrationsController < Devise::RegistrationsController
  include AuthRateLimited

  # Each sign-up sends a confirmation email.
  rate_limit_auth to: 5, within: 15.minutes
  # Each one sends an email; per member, so one account can't flood its inbox.
  rate_limit_auth to: 3, within: 15.minutes, only: :send_password_setup, name: "password-setup",
    by: -> { current_user.id }, with: -> { redirect_to edit_user_registration_path, alert: t("auth.rate_limited") }

  # Replaces Devise's own callback of the same name, so it repeats Devise's actions.
  prepend_before_action :authenticate_scope!, only: [ :edit, :update, :destroy, :update_profile, :remove_photo, :send_password_setup ]

  # PATCH /users/profile: name, bio, photo and how the photo is framed. Unlike
  # the password form these need no current password, which members who sign
  # in with Telegram, LINE or Google never had.
  def update_profile
    if resource.update(profile_params)
      resource.measure_photo
      redirect_to edit_user_registration_path, notice: t("users.settings.profile_saved")
    else
      # Drop a rejected upload or frame so the page keeps showing the saved picture.
      resource.attachment_changes.delete("photo")
      resource.restore_attributes([ :photo_crop ])
      clean_up_passwords resource
      set_minimum_password_length
      render :edit, status: :unprocessable_entity
    end
  end

  # DELETE /users/profile/photo: back to the drawn reader.
  def remove_photo
    resource.remove_picture!
    redirect_to edit_user_registration_path, notice: t("users.settings.photo_removed")
  end

  # POST /users/password/setup: for members who never chose a password (they
  # sign in with Google). Emails Devise's reset link to their address; the
  # link proves they own the inbox, so holding a signed-in phone isn't enough
  # to add a password.
  def send_password_setup
    return redirect_to(edit_user_registration_path) unless resource.real_email?

    resource.send_reset_password_instructions
    redirect_to edit_user_registration_path, notice: t("users.settings.password_setup_sent", email: resource.email)
  end

  protected

  # Unconfirmed accounts land on sign in, beside the "check your email" notice.
  def after_inactive_sign_up_path_for(resource)
    new_user_session_path
  end

  # Password changes return to the settings page.
  def after_update_path_for(resource)
    edit_user_registration_path
  end

  private

  def sign_up_params
    params.require(:user).permit(:name, :email, :password, :password_confirmation)
  end

  # The settings page shows email read-only, so only the password changes here.
  def account_update_params
    params.require(:user).permit(:password, :password_confirmation, :current_password)
  end

  def profile_params
    params.require(:user).permit(:name, :bio, :photo, photo_crop: PhotoCrop::KEYS)
  end
end
