# Settings → Linked devices: revoking a device's token stops its syncing at
# once (ApiToken.authenticate only finds active tokens).
class ApiTokensController < ApplicationController
  before_action :authenticate_user!

  def destroy
    token = current_user.api_tokens.active.find_by(id: params[:id])
    token&.revoke!
    redirect_to edit_user_registration_path(anchor: "settings-devices"),
      notice: (t(".revoked", name: token.name) if token)
  end
end
