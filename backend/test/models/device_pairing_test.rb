require "test_helper"

class DevicePairingTest < ActiveSupport::TestCase
  setup { @user = users(:one) }

  test "start! issues a secret device code and a readable user code" do
    pairing, device_code = DevicePairing.start!(device_name: "  Kobo   Libra 2 ")

    assert pairing.pending?
    assert_equal "Kobo Libra 2", pairing.device_name
    assert_equal SecretDigest.digest(device_code), pairing.device_code_digest
    assert_operator device_code.length, :>=, 40
    assert_match(/\A[A-HJKMNP-Z2-9]{8}\z/, pairing.user_code)
    assert_match(/\A[A-HJKMNP-Z2-9]{4}-[A-HJKMNP-Z2-9]{4}\z/, pairing.formatted_user_code)
    assert_in_delta 10.minutes.from_now, pairing.expires_at, 2.seconds
    assert_equal pairing, DevicePairing.find_by_device_code(device_code)
  end

  test "user codes avoid ambiguous characters" do
    codes = Array.new(200) { DevicePairing.generate_user_code }.join
    assert_no_match(/[01OIL]/, codes)
  end

  test "a blank device name falls back to KOReader" do
    assert_equal "KOReader", DevicePairing.start!(device_name: nil).first.device_name
  end

  test "user codes match ignoring case, dashes and spaces" do
    pairing, = DevicePairing.start!(device_name: "Kobo")
    pairing.update!(user_code: "ABCDEFGH")

    [ "ABCD-EFGH", "abcd-efgh", "abcdefgh", " ab cd ef gh " ].each do |typed|
      assert_equal pairing, DevicePairing.find_pending_by_user_code(typed), typed
    end
    assert_nil DevicePairing.find_pending_by_user_code("ABCD-EFG")
    assert_nil DevicePairing.find_pending_by_user_code("")
  end

  test "only pending, unexpired pairings are found by user code" do
    pairing, = DevicePairing.start!(device_name: "Kobo")

    assert_nil DevicePairing.find_pending_by_user_code(pairing.user_code, now: 11.minutes.from_now)
    pairing.approve!(@user)
    assert_nil DevicePairing.find_pending_by_user_code(pairing.user_code)
  end

  test "a user code can be reused once the earlier pairing is no longer pending" do
    first, = DevicePairing.start!(device_name: "Kobo")
    first.deny!(@user)
    second, = DevicePairing.start!(device_name: "Kobo")

    assert second.update(user_code: first.user_code)
    third, = DevicePairing.start!(device_name: "Kobo")
    assert_raises(ActiveRecord::RecordNotUnique) { third.update!(user_code: first.user_code) }
  end

  test "start! retries when the drawn user code is taken" do
    taken, = DevicePairing.start!(device_name: "Kobo")
    codes = [ taken.user_code, "ZZZZ9999" ]

    DevicePairing.stub(:generate_user_code, -> { codes.shift }) do
      assert_equal "ZZZZ9999", DevicePairing.start!(device_name: "Kobo").first.user_code
    end
  end

  test "starting a pairing prunes ones that expired over an hour ago" do
    old, = DevicePairing.start!(device_name: "Old", now: 2.hours.ago)
    recent, = DevicePairing.start!(device_name: "Recent", now: 20.minutes.ago)
    DevicePairing.start!(device_name: "New")

    assert_not DevicePairing.exists?(old.id)
    assert DevicePairing.exists?(recent.id)
  end

  test "a pairing is decided once, and not after it expires" do
    pairing, = DevicePairing.start!(device_name: "Kobo")

    assert pairing.approve!(@user)
    assert pairing.approved?
    assert_equal @user, pairing.user
    assert_not pairing.deny!(users(:two))
    assert pairing.reload.approved?

    late, = DevicePairing.start!(device_name: "Kobo")
    assert_not late.approve!(@user, now: 11.minutes.from_now)
    assert late.reload.pending?
  end

  test "poll! walks through pending, slow_down, approval and one-time issuance" do
    pairing, = DevicePairing.start!(device_name: "Kobo Libra 2")
    t0 = Time.current

    assert_equal [ :authorization_pending ], pairing.poll!(now: t0)
    assert_equal [ :slow_down ], pairing.poll!(now: t0 + 2.seconds)
    assert_equal [ :authorization_pending ], pairing.poll!(now: t0 + 7.seconds)
    # Within the one-second tolerance for network jitter.
    assert_equal [ :authorization_pending ], pairing.poll!(now: t0 + 11.5.seconds)

    pairing.approve!(@user)
    result, raw = assert_difference -> { @user.api_tokens.count }, 1 do
      pairing.poll!(now: t0 + 20.seconds)
    end
    assert_equal :issued, result
    assert_equal "Kobo Libra 2", ApiToken.authenticate(raw).name
    assert pairing.consumed?

    assert_no_difference -> { ApiToken.count } do
      assert_equal [ :invalid_grant ], pairing.poll!(now: t0 + 30.seconds)
    end
  end

  test "two pollers racing for an approved pairing get one token between them" do
    pairing, = DevicePairing.start!(device_name: "Kobo")
    pairing.approve!(@user)
    stale_copy = DevicePairing.find(pairing.id)

    assert_equal :issued, pairing.poll!.first
    assert_equal [ :invalid_grant ], stale_copy.poll!(now: 1.minute.from_now)
    assert_equal 1, @user.api_tokens.count
  end

  test "poll! reports denied and expired pairings" do
    denied, = DevicePairing.start!(device_name: "Kobo")
    denied.deny!(@user)
    assert_equal [ :access_denied ], denied.poll!

    expired, = DevicePairing.start!(device_name: "Kobo")
    assert_equal [ :expired_token ], expired.poll!(now: 10.minutes.from_now + 1.second)

    approved_too_late, = DevicePairing.start!(device_name: "Kobo")
    approved_too_late.approve!(@user)
    assert_equal [ :expired_token ], approved_too_late.poll!(now: 11.minutes.from_now)
  end
end
