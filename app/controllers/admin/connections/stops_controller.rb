class Admin::Connections::StopsController < Admin::BaseController
  def create
    connection = Connection.find(params[:connection_id])
    connection.stop!
    redirect_to admin_problems_path, notice: "Stopped updates for #{connection.user.username} on #{connection.site.name}."
  rescue Engines::Error => error
    redirect_to admin_problems_path, alert: error.message
  end
end
