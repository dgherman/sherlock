# A tracker's members can send their stats with the user script instead of giving Sherlock a key, while
# the admin keeps reading their own account with theirs (HDBits). key_owner says which: the script reads
# members' stats. is_user_script_supported says the shared script has a parser for the tracker.
class AddUserScriptKeyOwnerToSites < ActiveRecord::Migration[8.1]
  disable_ddl_transaction! # ALTER TYPE ... ADD VALUE

  def up
    execute "ALTER TYPE site_key_owner ADD VALUE IF NOT EXISTS 'user_script'"

    transaction do
      remove_check_constraint :sites, name: "sites_instance_key_fields"
      add_check_constraint :sites, "key_owner <> 'instance' OR (instance_credential IS NOT NULL AND privacy_settings_url IS NOT NULL)",
        name: "sites_instance_key_fields"
      add_column :sites, :is_user_script_supported, :boolean, null: false, default: false
      execute "UPDATE sites SET key_owner = 'user_script', is_user_script_supported = true WHERE engine = 'user_script'"
      add_check_constraint :sites, "key_owner <> 'user_script' OR is_user_script_supported", name: "sites_user_script_supported"
      add_check_constraint :sites, "engine IS DISTINCT FROM 'user_script' OR key_owner = 'user_script'", name: "sites_user_script_engine_key_owner"
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Postgres can't drop an enum value"
  end
end
