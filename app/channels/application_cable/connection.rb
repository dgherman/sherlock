module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user

    def connect
      set_current_user || reject_unauthorized_connection
    end

    private
      def set_current_user
        if session = Session.active.joins(:user).merge(User.enabled).find_by(id: cookies.signed[Authentication::SESSION_COOKIE])
          self.current_user = session.user
        end
      end
  end
end
