# Whether charts shade the times a tracker's website or tracker was down.
class AddIsChartOutagesShownToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :is_chart_outages_shown, :boolean, null: false, default: true
  end
end
