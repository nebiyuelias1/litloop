require "test_helper"

class UserTest < ActiveSupport::TestCase
  test "from_line_auth creates a new user from LINE profile" do
    profile = { "userId" => "U_new_line_user", "displayName" => "LINE User" }

    assert_difference("User.count", 1) do
      user = User.from_line_auth(profile)
      assert_equal "U_new_line_user", user.line_id
      assert_equal "LINE User", user.name
      assert_equal "u_new_line_user@line.com", user.email
    end
  end

  test "from_line_auth signs in an existing user without overwriting the name they chose" do
    existing = User.create!(
      line_id: "U_existing_line",
      name: "Old Name",
      email: "U_existing_line@line.com",
      password: Devise.friendly_token[0, 20],
      confirmed_at: Time.current
    )

    profile = { "userId" => "U_existing_line", "displayName" => "New Name" }

    assert_no_difference("User.count") do
      user = User.from_line_auth(profile)
      assert_equal existing.id, user.id
      assert_equal "Old Name", user.name
    end
  end

  def google_claims(overrides = {})
    {
      "sub" => "google-sub-42",
      "email" => "Reader@Example.com",
      "email_verified" => true,
      "name" => "Google Reader",
      "picture" => "https://lh3.googleusercontent.com/a/photo"
    }.merge(overrides)
  end

  test "Google sign-up has no chosen password; choosing one later records it" do
    user = User.from_google_auth(google_claims)
    assert_not user.password_set?

    user.reset_password("chosen-password-1", "chosen-password-1")
    assert user.reload.password_set?
  end

  test "a password chosen at sign-up counts as set, and Google linking keeps it" do
    user = User.create!(name: "Reader", email: "reader@gmail.com", password: "password123", confirmed_at: Time.current)
    assert user.password_set?

    User.from_google_auth(google_claims("email" => "reader@gmail.com"))
    assert user.reload.password_set?
  end

  test "an unconfirmed account taken over by Google sign-in loses its chosen password" do
    user = User.new(name: "Squatter", email: "reader@gmail.com", password: "password123")
    user.skip_confirmation_notification!
    user.save!
    assert user.password_set?

    User.from_google_auth(google_claims("email" => "reader@gmail.com"))
    assert_not user.reload.password_set?
  end

  test "a photo removed in Settings stays removed at the next Google sign-in" do
    user = User.from_google_auth(google_claims)
    assert_equal "https://lh3.googleusercontent.com/a/photo", user.avatar_url

    user.remove_picture!
    User.from_google_auth(google_claims)
    assert_nil user.reload.avatar_url
  end

  test "from_google_auth creates a confirmed user" do
    user = User.from_google_auth(google_claims)

    assert user.persisted?
    assert user.confirmed?
    assert_equal "google-sub-42", user.google_uid
    assert_equal "reader@example.com", user.email
    assert_equal "Google Reader", user.name
    assert_equal "https://lh3.googleusercontent.com/a/photo", user.avatar_url
  end

  test "from_google_auth finds the user by google_uid" do
    existing = User.from_google_auth(google_claims)

    assert_no_difference("User.count") do
      assert_equal existing.id, User.from_google_auth(google_claims("email" => "changed@example.com")).id
    end
  end

  test "from_google_auth links a confirmed Gmail account with the same email and keeps its profile" do
    existing = User.create!(name: "Email Reader", email: "reader@gmail.com", password: "password123", confirmed_at: Time.current)

    user = User.from_google_auth(google_claims("email" => "Reader@gmail.com"))

    assert_equal existing.id, user.id
    assert_equal "google-sub-42", user.google_uid
    assert_equal "Email Reader", user.name
    assert user.valid_password?("password123"), "a confirmed account keeps its password"
  end

  test "from_google_auth links a Google Workspace address (hd claim)" do
    existing = User.create!(name: "Work Reader", email: "reader@example.com", password: "password123", confirmed_at: Time.current)

    assert_equal existing.id, User.from_google_auth(google_claims("hd" => "example.com")).id
  end

  test "from_google_auth refuses to link a non-Gmail address Google is not authoritative for" do
    User.create!(name: "Email Reader", email: "reader@example.com", password: "password123", confirmed_at: Time.current)

    assert_raises(User::GoogleAccountConflict) { User.from_google_auth(google_claims) }
    assert_nil User.find_by(email: "reader@example.com").google_uid
  end

  test "from_google_auth never re-points an account linked to another Google account" do
    User.from_google_auth(google_claims("email" => "reader@gmail.com"))

    assert_raises(User::GoogleAccountConflict) do
      User.from_google_auth(google_claims("sub" => "another-sub", "email" => "reader@gmail.com"))
    end
    assert_equal "google-sub-42", User.find_by(email: "reader@gmail.com").google_uid
  end

  test "from_google_auth takes over an unconfirmed Gmail account and resets its password" do
    squatter = User.new(name: "Squatter", email: "reader@gmail.com", password: "password123")
    squatter.skip_confirmation_notification!
    squatter.save!
    assert_not squatter.confirmed?

    user = User.from_google_auth(google_claims("email" => "reader@gmail.com"))

    assert_equal squatter.id, user.id
    assert user.confirmed?
    assert_not user.reload.valid_password?("password123"), "the pre-registered password must stop working"
  end

  test "default_avatar_svg draws the user's reader" do
    svg = users(:one).default_avatar_svg

    assert svg.html_safe?
    assert svg.start_with?("<svg")
    assert_equal ReaderAvatar.for(users(:one)).to_svg, svg
  end
  test "an uploaded photo is stored compressed, never as the original" do
    user = users(:one)
    upload = uploaded_image(2000, 1500)

    user.update!(photo: upload)

    blob = user.reload.photo.blob
    assert_equal "image/webp", blob.content_type
    assert_operator blob.byte_size, :<, upload.size
    assert_equal 1, ActiveStorage::Blob.count, "only the compressed copy is stored"
    stored = Vips::Image.new_from_buffer(blob.download, "")
    assert_equal 512, [ stored.width, stored.height ].max
  end

  test "attach compresses too" do
    user = users(:one)
    user.photo.attach(uploaded_image(1200, 1200))

    assert_equal "image/webp", user.reload.photo.content_type
  end

  test "a photo that can't be decoded is turned away and nothing is stored" do
    user = users(:one)
    file = Tempfile.new([ "broken", ".png" ])
    file.binmode
    file.write("\x89PNG\r\n\x1A\nbroken".b * 20)
    file.flush

    assert_not user.update(photo: Rack::Test::UploadedFile.new(file.path, "image/png"))
    assert_includes user.errors[:photo], "must be a JPEG, PNG, WEBP or GIF image"
    assert_not user.reload.photo.attached?
    assert_equal 0, ActiveStorage::Blob.count
  end
end
