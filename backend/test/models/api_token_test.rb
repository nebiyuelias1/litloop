require "test_helper"

class ApiTokenTest < ActiveSupport::TestCase
  setup { @user = users(:one) }

  test "generate! returns a prefixed raw token and stores only its HMAC" do
    record, raw = ApiToken.generate!(user: @user, name: "Kobo Libra 2")

    assert_match(/\Alit_[1-9A-HJ-NP-Za-km-z]{32}\z/, raw)
    assert_equal OpenSSL::HMAC.hexdigest("SHA256", Rails.application.secret_key_base, raw), record.token_digest
    assert_equal "reading_sync", record.scope
    assert_equal "Kobo Libra 2", record.name
    assert_not ApiToken.where("token_digest LIKE ?", "%#{raw}%").exists?
    record.reload.attributes.each_value { |value| assert_not_equal raw, value }
  end

  test "names are squished, shortened, and never blank" do
    record, = ApiToken.generate!(user: @user, name: "  Kobo   #{"x" * 100} ")
    assert_equal ApiToken::NAME_MAX_LENGTH, record.name.length
    assert_equal "KOReader", ApiToken.generate!(user: @user, name: " ").first.name
  end

  test "authenticate finds active tokens by their raw value" do
    record, raw = ApiToken.generate!(user: @user, name: "Kobo")

    assert_equal record, ApiToken.authenticate(raw)
    assert_nil ApiToken.authenticate(raw.sub("lit_", "lit_x"))
    assert_nil ApiToken.authenticate(raw.delete_prefix("lit_"))
    assert_nil ApiToken.authenticate(nil)
    assert_nil ApiToken.authenticate("")
    assert_nil ApiToken.authenticate([ raw ])
  end

  test "revoked tokens no longer authenticate" do
    record, raw = ApiToken.generate!(user: @user, name: "Kobo")
    record.revoke!

    assert record.revoked?
    assert_nil ApiToken.authenticate(raw)
  end

  test "touch_last_used! writes at most once an hour" do
    record, = ApiToken.generate!(user: @user, name: "Kobo")
    start = Time.current.change(usec: 0)

    record.touch_last_used!(start)
    assert_equal start, record.reload.last_used_at
    record.touch_last_used!(start + 59.minutes)
    assert_equal start, record.reload.last_used_at
    record.touch_last_used!(start + 61.minutes)
    assert_equal start + 61.minutes, record.reload.last_used_at
  end

  test "deleting the account deletes its tokens" do
    user = User.create!(name: "Gone", email: "gone@example.com", password: "password123", confirmed_at: Time.current)
    ApiToken.generate!(user: user, name: "Kobo")

    assert_difference -> { ApiToken.count }, -1 do
      user.destroy!
    end
  end
end
