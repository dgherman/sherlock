module Authentication
  extend ActiveSupport::Concern

  # The session cookie. Where Sherlock runs on a subdomain of whatstatus.info, it's set for the whole
  # domain, so the public Status page on the apex knows who's signed in. Anywhere else it stays with
  # the app's host. It replaced the host-only `session_id`, which still signs a member in once and is
  # then swapped for this one; drop that fallback 90 days (Session::IDLE_TIMEOUT) after the release.
  SESSION_COOKIE = :sherlock_session_id
  SESSION_COOKIE_DOMAIN = Rails.configuration.x.app_host[/(?<=\.)whatstatus\.(info|localhost)\z/]

  included do
    before_action :require_authentication
    helper_method :authenticated?
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
      skip_before_action :require_password_change, :require_onboarding, **options
    end
  end

  private
    def authenticated?
      resume_session
    end

    def require_authentication
      resume_session || request_authentication
    end

    def resume_session
      Current.session ||= find_session_by_cookie&.tap { set_session_cookie(_1) if _1.touch_if_stale || cookies[:session_id] }
    end

    def find_session_by_cookie
      id = cookies.signed[SESSION_COOKIE] || cookies.signed[:session_id]
      Session.active.joins(:user).merge(User.enabled).find_by(id:) if id
    end

    def request_authentication
      session[:return_to_after_authenticating] = request.url if request.request_method.in?(%w[GET HEAD])
      redirect_to new_session_path
    end

    def after_authentication_url
      session.delete(:return_to_after_authenticating) || dashboard_url
    end

    def start_new_session_for(user)
      user.sessions.create!.tap do |session|
        Current.session = session
        set_session_cookie(session)
      end
    end

    # The cookie ends when the session would, and moves along with it.
    def set_session_cookie(session)
      cookies.signed[SESSION_COOKIE] = { value: session.id, expires: Session::IDLE_TIMEOUT.from_now, httponly: true, same_site: :lax, domain: SESSION_COOKIE_DOMAIN }
      cookies.delete(:session_id)
    end

    def delete_session_cookie
      cookies.delete(SESSION_COOKIE, domain: SESSION_COOKIE_DOMAIN)
      cookies.delete(:session_id)
    end

    # Clears the whole cookie session too, so a half-finished tracker or profile check doesn't pass to whoever signs in next.
    def terminate_session
      Current.session.destroy
      delete_session_cookie
      reset_session
    end
end
