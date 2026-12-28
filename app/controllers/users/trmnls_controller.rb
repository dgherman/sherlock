# Read by the user's TRMNL plugin (integrations/trmnl) with the token from Settings → Developer, never a session.
class Users::TrmnlsController < ActionController::Base
  rate_limit to: 30, within: 1.minute

  def show
    token = authenticate_with_http_token { |token, _| token }
    return render(:demo, formats: :json) if token == "demo"

    user = User.find_by_trmnl_token(token)
    return request_http_token_authentication("Sherlock") unless user

    # Never saved. The byte unit and tracker names in the view follow Current.user.
    Current.session = Session.new(user:)
    @connections = user.connections.includes(:site).ordered.to_a
    Time.use_zone(user.time_zone) { render formats: :json }
  end
end
