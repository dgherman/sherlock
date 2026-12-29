class Settings::TrmnlTokensController < ApplicationController
  # Rendered, not redirected, for the same reason as Settings::MetricsTokensController.
  def create
    @trmnl_token = Current.user.regenerate_trmnl_token!
    render "settings/developer/show"
  end

  def destroy
    Current.user.revoke_trmnl_token!
    redirect_to settings_developer_path, notice: "Token revoked. Your TRMNL stops updating.", status: :see_other
  end
end
