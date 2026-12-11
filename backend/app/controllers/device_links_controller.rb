# /link: the member approves an e-reader's link code (DevicePairing) on
# their phone. Enter the code → see which device it is → Approve or Deny.
# The code is kept in the session between steps, never in a URL.
class DeviceLinksController < ApplicationController
  include AuthRateLimited

  SESSION_KEY = :device_link_code

  before_action :authenticate_user!
  # Guessing codes: limited per member and per IP. After authenticate_user!.
  rate_limit_auth to: 10, within: 10.minutes, name: "link-user", by: -> { current_user.id },
    with: -> { link_rate_limited }
  rate_limit_auth to: 30, within: 10.minutes, name: "link-ip", with: -> { link_rate_limited }
  before_action :set_pairing, only: [ :confirm, :approve, :deny ]

  def new
    @code = params[:code].to_s.first(20)
  end

  def create
    @code = params[:code].to_s.first(20)
    pairing = DevicePairing.find_pending_by_user_code(@code)
    unless pairing
      @error = t(".invalid_code")
      return render :new, status: :unprocessable_content
    end

    session[SESSION_KEY] = pairing.user_code
    redirect_to confirm_link_device_path
  end

  def confirm
  end

  def approve
    decide(:approve!) { redirect_to linked_device_path, flash: { linked_device_name: @pairing.device_name } }
  end

  def deny
    decide(:deny!) { redirect_to link_device_path, notice: t(".denied", name: @pairing.device_name) }
  end

  def done
    @device_name = flash[:linked_device_name]
    redirect_to link_device_path unless @device_name
  end

  private

  def set_pairing
    @pairing = DevicePairing.find_pending_by_user_code(session[SESSION_KEY])
    return if @pairing

    session.delete(SESSION_KEY)
    redirect_to link_device_path, alert: t("device_links.expired")
  end

  def decide(action)
    session.delete(SESSION_KEY)
    if @pairing.public_send(action, current_user)
      yield
    else
      redirect_to link_device_path, alert: t("device_links.expired")
    end
  end

  def link_rate_limited
    redirect_to link_device_path, alert: t("auth.rate_limited")
  end
end
