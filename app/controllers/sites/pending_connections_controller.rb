# Stops waiting for a tracker's first update from the user script (PendingConnection).
class Sites::PendingConnectionsController < ApplicationController
  allow_unonboarded_access

  def destroy
    site = Site.find_by!(slug: params[:site_slug])
    Current.user.pending_connections.where(site:).delete_all
    redirect_to dashboard_path, notice: "Stopped waiting for #{site.display_name}.", status: :see_other
  end
end
