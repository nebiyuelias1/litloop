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

  test "a new photo keeps the frame it came with" do
    user = users(:one)
    crop = { "x" => "0.25", "y" => "0", "width" => "0.5", "height" => "0.75" }
    user.update!(photo: thirds_upload, photo_crop: crop)

    assert_equal({ "x" => 0.25, "y" => 0.0, "width" => 0.5, "height" => 0.75 }, user.reload.photo_crop)
  end

  test "a new photo without a frame shows its centre, not the last photo's frame" do
    user = users(:one)
    user.update!(photo: thirds_upload, photo_crop: { x: 0, y: 0, width: 0.5, height: 0.75 })

    user.update!(photo: thirds_upload)

    assert_nil user.reload.photo_crop
  end

  test "reframing the saved photo, or saving other fields, keeps the photo" do
    user = users(:one)
    user.update!(photo: thirds_upload)
    blob = user.photo.blob

    user.update!(photo_crop: { x: 0.5, y: 0, width: 0.5, height: 0.75 })
    user.update!(name: "Renamed")

    assert_equal 0.5, user.reload.photo_crop["x"]
    assert_equal blob, user.photo.blob
  end

  test "the avatar is cut from the frame once the photo's size is known" do
    user = users(:one)
    user.update!(photo: thirds_upload, photo_crop: { x: 1.0 / 3, y: 0, width: 1.0 / 3, height: 0.5 })
    assert_equal user.photo.variant(:avatar).variation.key, user.avatar_photo.variation.key, "centre while unmeasured"

    user.photo.blob.update!(metadata: user.photo.blob.metadata.merge("width" => 300, "height" => 200))

    transformations = user.reload.avatar_photo.variation.transformations
    assert_equal [ 100, 0, 100, 100 ], transformations[:crop]
    assert_equal [ User::AVATAR_SIZE, User::AVATAR_SIZE ], transformations[:resize_to_fill]
  end

  test "the avatar shows exactly the framed square of the photo" do
    skip "libvips isn't installed" unless vips_available?

    user = users(:one)
    # thirds.png is red, green and blue thirds side by side; frame the green one.
    user.update!(photo: thirds_upload, photo_crop: { x: 1.0 / 3, y: 0.25, width: 1.0 / 3, height: 0.5 })
    user.measure_photo

    user.avatar_photo.processed.image.blob.open do |file|
      image = Vips::Image.new_from_file(file.path)
      assert_equal [ User::AVATAR_SIZE, User::AVATAR_SIZE ], [ image.width, image.height ]
      # Its corners too: none of the red or blue thirds got in.
      [ [ 0, 0 ], [ 255, 255 ], [ 128, 128 ] ].each do |x, y|
        red, green, blue = image.getpoint(x, y)
        assert green > 150 && red < 80 && blue < 80, "expected green at #{x},#{y}, got #{[ red, green, blue ].inspect}"
      end
    end
  end

  test "removing the picture forgets the frame" do
    user = users(:one)
    user.update!(photo: thirds_upload, photo_crop: { x: 0, y: 0, width: 0.5, height: 0.75 })

    user.remove_picture!

    assert_nil user.reload.photo_crop
  end

  test "large_avatar_url asks Google for a large picture and leaves other providers' as they are" do
    user = users(:one)

    user.avatar_url = "https://lh3.googleusercontent.com/a/ACg8ocK=s96-c"
    assert_equal "https://lh3.googleusercontent.com/a/ACg8ocK=s1600", user.large_avatar_url

    user.avatar_url = "https://lh3.googleusercontent.com/a/photo"
    assert_equal "https://lh3.googleusercontent.com/a/photo", user.large_avatar_url

    user.avatar_url = "https://t.me/i/userpic/320/abc.jpg"
    assert_equal "https://t.me/i/userpic/320/abc.jpg", user.large_avatar_url

    user.avatar_url = "not a url"
    assert_equal "not a url", user.large_avatar_url

    user.avatar_url = nil
    assert_nil user.large_avatar_url
  end

  private

  def thirds_upload
    Rack::Test::UploadedFile.new(file_fixture("thirds.png"), "image/png")
  end

  def vips_available?
    require "vips"
    true
  rescue LoadError
    false
  end
end
