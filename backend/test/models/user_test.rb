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

  test "from_line_auth updates existing user instead of creating a new one" do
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
      assert_equal "New Name", user.name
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

  test "from_google_auth links a confirmed account with the same email and keeps its profile" do
    existing = User.create!(name: "Email Reader", email: "reader@example.com", password: "password123", confirmed_at: Time.current)

    user = User.from_google_auth(google_claims)

    assert_equal existing.id, user.id
    assert_equal "google-sub-42", user.google_uid
    assert_equal "Email Reader", user.name
    assert user.valid_password?("password123"), "a confirmed account keeps its password"
  end

  test "from_google_auth takes over an unconfirmed account and resets its password" do
    squatter = User.create!(name: "Squatter", email: "reader@example.com", password: "password123")
    assert_not squatter.confirmed?

    user = User.from_google_auth(google_claims)

    assert_equal squatter.id, user.id
    assert user.confirmed?
    assert_not user.reload.valid_password?("password123"), "the pre-registered password must stop working"
  end
end
