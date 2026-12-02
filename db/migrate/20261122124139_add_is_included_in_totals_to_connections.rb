# Lets a member leave a tracker out of the dashboard's combined numbers, such as one without a ratio.
class AddIsIncludedInTotalsToConnections < ActiveRecord::Migration[8.1]
  def change
    add_column :connections, :is_included_in_totals, :boolean, null: false, default: true
  end
end
