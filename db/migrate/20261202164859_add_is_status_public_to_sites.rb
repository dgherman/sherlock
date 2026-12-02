# Whether the site's status checks show on the public page at whatstatus.info. Off until an admin turns it on.
class AddIsStatusPublicToSites < ActiveRecord::Migration[8.1]
  def change
    add_column :sites, :is_status_public, :boolean, null: false, default: false
  end
end
