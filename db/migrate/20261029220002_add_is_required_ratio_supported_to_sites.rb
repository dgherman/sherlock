# Whether the tracker has a required ratio at all, from the catalog in db/seeds.rb. A member's
# paranoia can still hide theirs; this says whether there is one to hide.
class AddIsRequiredRatioSupportedToSites < ActiveRecord::Migration[8.1]
  def change
    add_column :sites, :is_required_ratio_supported, :boolean, null: false, default: false
  end
end
