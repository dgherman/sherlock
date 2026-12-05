# Requests from a member's user script (app/views/user_scripts). The bearer token says whose, never a
# session. Every answer names the trackers the script reports for them (Site.reported_by), so it stops
# asking trackers they don't use the script on.
class UserScripts::BaseController < ActionController::API
  include ActionController::HttpAuthentication::Token::ControllerMethods
  rate_limit to: 10, within: 1.minute

  before_action :authenticate

  private
    def authenticate
      @user = authenticate_with_http_token { |token, _| User.find_by_user_script_token(token) }
      render(json: { error: "This browser isn't linked to Sherlock. Open Sherlock in this browser to link it again." }, status: :unauthorized) unless @user
    end

    def answer(status: :ok, **body)
      render json: { **body, sites: Site.reported_by(@user).map(&:slug) }, status:
    end

    def script_site
      Site.where(is_user_script_supported: true).find_by(slug: params[:site])
    end
end
