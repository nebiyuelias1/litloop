require "test_helper"

class AccountSettingsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @me = users(:one)
  end

  test "settings show the profile, the sign-in email read-only, and delete" do
    sign_in @me
    get edit_user_registration_path

    assert_response :success
    assert_select "form[action=?] input[name=?][value=?]", user_profile_path, "user[name]", @me.name
    assert_select "form[action=?] input[type=file][name=?]", user_profile_path, "user[photo]"
    assert_select "dd", text: @me.email
    assert_select "input[name=?]", "user[email]", count: 0
    assert_select "details form input[name=?]", "user[current_password]"
    assert_select "dialog#delete-account-dialog form[action=?]", user_registration_path
  end

  test "Telegram members see how they sign in instead of a stand-in email or password form" do
    telegram = User.create!(name: "Tg Reader", email: "777@telegram.com", telegram_id: "777",
      password: Devise.friendly_token[0, 20], confirmed_at: Time.current)
    sign_in telegram
    get edit_user_registration_path

    assert_response :success
    assert_not_includes response.body, "777@telegram.com"
    assert_select "dd", text: "Telegram"
    assert_select "input[name=?]", "user[current_password]", count: 0
  end

  test "name and photo save without the current password" do
    sign_in @me
    patch user_profile_path, params: { user: {
      name: "  Renamed Reader ", photo: fixture_file_upload("avatar.png", "image/png")
    } }

    assert_redirected_to edit_user_registration_path
    @me.reload
    assert_equal "Renamed Reader", @me.name
    assert @me.photo.attached?
  end

  test "an uploaded photo shows in place of the provider's picture" do
    @me.update!(avatar_url: "https://example.com/provider.jpg")
    @me.photo.attach(fixture_file_upload("avatar.png", "image/png"))
    sign_in @me
    get profile_path

    assert_select "header img[src*='/rails/active_storage/representations/']"
    assert_not_includes response.body, "https://example.com/provider.jpg"
  end

  test "a blank name or a non-image photo is turned away with the error beside the field" do
    sign_in @me
    patch user_profile_path, params: { user: { name: " " } }
    assert_response :unprocessable_entity
    assert_select "#user_name_error"
    assert_equal "Test User One", @me.reload.name

    patch user_profile_path, params: { user: { photo: fixture_file_upload("notes.txt", "text/plain") } }
    assert_response :unprocessable_entity
    assert_select "[data-avatar-picker-target=error]", text: /JPEG, PNG, WEBP or GIF/
    assert_not @me.reload.photo.attached?
  end

  test "settings offer the crop editor, with the saved photo whole to reframe" do
    @me.update!(photo: fixture_file_upload("thirds.png", "image/png"), photo_crop: { x: 0.25, y: 0, width: 0.5, height: 0.75 })
    sign_in @me
    get edit_user_registration_path

    assert_select "form[action=?][data-avatar-picker-photo-crop-outlet=?]", user_profile_path, "#photo-crop" do |form|
      assert_match %r{/rails/active_storage/representations/}, form.attr("data-avatar-picker-saved-src-value").to_s
      assert_equal 0.25, JSON.parse(form.attr("data-avatar-picker-saved-crop-value").to_s)["x"]
    end
    # Sent only once something is framed, so saving the name alone keeps the frame.
    %w[x y width height].each do |key|
      assert_select "input[type=hidden][name=?][disabled]", "user[photo_crop][#{key}]"
    end
    assert_select "button[data-action='avatar-picker#adjust'][hidden]"
    # Outside the profile form: the sheet's close control is a form of its own.
    assert_select "form[action=?] dialog", user_profile_path, count: 0
    assert_select "dialog#photo-crop-dialog [data-controller=photo-crop]" do
      assert_select "input[type=range][data-photo-crop-target=zoom]"
      assert_select "button[data-action='photo-crop#apply']"
    end
  end

  test "a framed photo saves with its frame, and later saves of the name keep it" do
    sign_in @me
    patch user_profile_path, params: { user: {
      photo: fixture_file_upload("thirds.png", "image/png"),
      photo_crop: { x: "0.333333", y: "0.25", width: "0.333333", height: "0.5" }
    } }
    assert_redirected_to edit_user_registration_path
    @me.reload
    assert_equal({ "x" => 0.333333, "y" => 0.25, "width" => 0.333333, "height" => 0.5 }, @me.photo_crop)
    # Measured before the redirect, so the framed avatar shows on the next page.
    assert @me.photo.blob.analyzed?

    patch user_profile_path, params: { user: { name: "Renamed Reader" } }
    assert_equal 0.25, @me.reload.photo_crop["y"]
  end

  test "the saved photo can be reframed without uploading it again" do
    @me.update!(photo: fixture_file_upload("thirds.png", "image/png"))
    blob = @me.photo.blob
    sign_in @me

    patch user_profile_path, params: { user: { photo_crop: { x: "0.5", y: "0", width: "0.5", height: "0.75" } } }

    @me.reload
    assert_equal 0.5, @me.photo_crop["x"]
    assert_equal blob, @me.photo.blob
  end

  test "a rejected save keeps showing the saved frame" do
    @me.update!(photo: fixture_file_upload("thirds.png", "image/png"), photo_crop: { x: 0, y: 0, width: 0.5, height: 0.75 })
    sign_in @me

    patch user_profile_path, params: { user: { name: " ", photo_crop: { x: "0.5", y: "0.25", width: "0.5", height: "0.75" } } }

    assert_response :unprocessable_entity
    assert_select "form[data-avatar-picker-saved-crop-value]" do |form|
      assert_equal 0.0, JSON.parse(form.attr("data-avatar-picker-saved-crop-value").to_s)["x"]
    end
    assert_equal 0.0, @me.reload.photo_crop["x"]
  end

  test "remove drops both the upload and the provider's picture" do
    @me.update!(avatar_url: "https://example.com/provider.jpg")
    @me.photo.attach(fixture_file_upload("avatar.png", "image/png"))
    sign_in @me

    perform_enqueued_jobs { delete user_profile_photo_path }

    assert_redirected_to edit_user_registration_path
    @me.reload
    assert_not @me.photo.attached?
    assert_nil @me.avatar_url
  end

  test "the password changes with the current password, and email can't be changed here" do
    sign_in @me
    put user_registration_path, params: { user: {
      email: "hijack@example.com", current_password: "password123",
      password: "new-password-456", password_confirmation: "new-password-456"
    } }

    assert_redirected_to edit_user_registration_path
    @me.reload
    assert @me.valid_password?("new-password-456")
    assert_equal "user1@example.com", @me.email
    assert_nil @me.unconfirmed_email
  end

  test "a wrong current password reopens the password form with the error" do
    sign_in @me
    put user_registration_path, params: { user: {
      current_password: "wrong", password: "new-password-456", password_confirmation: "new-password-456"
    } }

    assert_response :unprocessable_entity
    assert_select "details[open] #user_current_password_error"
  end

  test "deleting the account hands clubs and hosted reads to other members" do
    club = book_clubs(:one)
    successor = users(:three)
    BookClubMember.create!(user: successor, book_club: club, role: :member)
    read = book_reads(:one)
    sign_in @me

    assert_difference("User.count", -1) { delete user_registration_path }

    assert_redirected_to root_path
    assert_equal successor, club.reload.owner
    assert BookClubMember.find_by(user: successor, book_club: club).admin?
    assert_equal successor, read.reload.host
  end

  test "deleting the account deletes clubs nobody else is in" do
    club = book_clubs(:one)
    BookClubMember.where(book_club: club).where.not(user: @me).delete_all
    sign_in @me

    delete user_registration_path

    assert_not BookClub.exists?(club.id)
    assert_not User.exists?(@me.id)
  end

  test "deleting the account also deletes an empty club whose read has a finished poll" do
    club = book_clubs(:one)
    BookClubMember.where(book_club: club).where.not(user: @me).delete_all
    polls(:one).update_columns(finalized_at: Time.current, selected_poll_option_id: poll_options(:one).id)
    sign_in @me

    delete user_registration_path

    assert_not BookClub.exists?(club.id)
    assert_not Poll.exists?(polls(:one).id)
    assert_not User.exists?(@me.id)
  end

  test "signing out keeps a saved language in the URL" do
    @me.update_column(:locale, "am")
    sign_in @me
    delete destroy_user_session_path

    assert_redirected_to root_path(locale: "am")
  end

  test "a rejected profile save keeps the password length hint" do
    sign_in @me
    patch user_profile_path, params: { user: { bio: "x" * (User::BIO_MAX_LENGTH + 1) } }

    assert_response :unprocessable_content
    assert_match I18n.t("auth.fields.password_hint", count: Devise.password_length.min), response.body
  end

  test "the emailed password link opens for a member who is still signed in" do
    @me.update_columns(password_set_at: nil)
    token = @me.send_reset_password_instructions
    sign_in @me

    get edit_user_password_path(reset_password_token: token)
    assert_response :success
    put user_password_path, params: { user: { reset_password_token: token,
      password: "chosen-password-1", password_confirmation: "chosen-password-1" } }

    assert @me.reload.password_set?
  end

  test "the bio saves tidied up and shows under the name on the profile" do
    sign_in @me
    patch user_profile_path, params: { user: { bio: "  Slow reader.\r\n\r\n\r\n\r\nPoetry on Sundays.  " } }

    assert_redirected_to edit_user_registration_path
    assert_equal "Slow reader.\n\nPoetry on Sundays.", @me.reload.bio

    sign_in users(:two)
    get user_path(@me)
    assert_select "header p", text: /Slow reader\.\s+Poetry on Sundays\./
  end

  test "a bio over the limit is turned away, and a blank one clears it" do
    @me.update!(bio: "Kept")
    sign_in @me

    patch user_profile_path, params: { user: { bio: "a" * (User::BIO_MAX_LENGTH + 1) } }
    assert_response :unprocessable_entity
    assert_select "#user_bio_error"
    assert_equal "Kept", @me.reload.bio

    patch user_profile_path, params: { user: { bio: "   " } }
    assert_nil @me.reload.bio
  end

  test "preferences switch the language, and the about rows link out and sign out" do
    sign_in @me
    get edit_user_registration_path(locale: "am")

    assert_response :success
    assert_select "h1", text: "ቅንብሮች"
    assert_select "select#settings-language option[selected][value=am]"
    assert_select "#settings-about ~ ul a[href^=?]", privacy_path
    assert_select "#settings-about ~ ul a[href^=?]", terms_path
    assert_select "#settings-about ~ ul form[action^=?] button", destroy_user_session_path
  end

  test "sign in and sign up link to the terms and privacy policy" do
    [ new_user_session_path, new_user_registration_path ].each do |path|
      get path
      assert_select "a[href^=?]", terms_path
      assert_select "a[href^=?]", privacy_path
    end
  end

  test "members with no chosen password get an emailed link instead of a current-password form" do
    @me.update_columns(password_set_at: nil, google_uid: "google-sub-1")
    sign_in @me
    get edit_user_registration_path

    assert_select "input[name=?]", "user[current_password]", count: 0
    assert_select "p", text: I18n.t("users.settings.password_not_set_google")
    assert_select "form[action=?] button", user_password_setup_path, text: I18n.t("users.settings.password_setup")

    assert_emails 1 do
      post user_password_setup_path
    end
    assert_redirected_to edit_user_registration_path
    assert_equal I18n.t("users.settings.password_setup_sent", email: @me.email), flash[:notice]
    assert_equal [ @me.email ], ActionMailer::Base.deliveries.last.to
  end

  test "following the emailed link sets the password and brings back Change password" do
    @me.update_columns(password_set_at: nil)
    token = @me.send_reset_password_instructions
    put user_password_path, params: { user: { reset_password_token: token,
      password: "chosen-password-1", password_confirmation: "chosen-password-1" } }

    assert @me.reload.password_set?
    assert @me.valid_password?("chosen-password-1")
    get edit_user_registration_path
    assert_select "details form input[name=?]", "user[current_password]"
  end

  test "the set-up link is rate limited per member" do
    AuthRateLimited.store = ActiveSupport::Cache::MemoryStore.new
    @me.update_columns(password_set_at: nil)
    sign_in @me

    assert_emails 3 do
      4.times { post user_password_setup_path }
    end
    assert_equal I18n.t("auth.rate_limited"), flash[:alert]
  ensure
    AuthRateLimited.store = nil
  end

  test "Telegram members can't request a set-up link" do
    member = User.create!(name: "Telegram Reader", email: "123@telegram.com", telegram_id: "123",
      password: Devise.friendly_token[0, 20], confirmed_at: Time.current)
    sign_in member

    assert_no_emails { post user_password_setup_path }
    assert_redirected_to edit_user_registration_path
  end

  test "guests can't request a set-up link" do
    post user_password_setup_path
    assert_redirected_to new_user_session_path
  end
end
