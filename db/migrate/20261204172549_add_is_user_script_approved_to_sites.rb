# Trackers whose staff approved Sherlock's user script, so the setup doesn't ask members to check its rules.
class AddIsUserScriptApprovedToSites < ActiveRecord::Migration[8.1]
  def change
    add_column :sites, :is_user_script_approved, :boolean, null: false, default: false
  end
end
