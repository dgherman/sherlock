# Trackers whose stats come from a user script in the member's browser instead of an API Sherlock
# polls (PassThePopcorn). Such a site has no key to ask for, each snapshot says where its numbers
# came from, and each user has one token their scripts send stats with.
class AddUserScripts < ActiveRecord::Migration[8.1]
  disable_ddl_transaction! # ALTER TYPE ... ADD VALUE

  def up
    execute "ALTER TYPE site_engine ADD VALUE IF NOT EXISTS 'user_script'"

    transaction do
      remove_check_constraint :sites, name: "sites_tier_fields"
      add_check_constraint :sites, <<~SQL.squish, name: "sites_tier_fields"
        (tier = 'unsupported' AND unsupported_reason IS NOT NULL)
        OR (tier <> 'unsupported' AND engine IS NOT NULL AND base_url ~ '^https://'
          AND (engine = 'user_script' OR (api_key_url IS NOT NULL AND key_instructions IS NOT NULL)))
      SQL

      create_enum :snapshot_source, %w[api user_script]
      add_column :snapshots, :source, :enum, enum_type: :snapshot_source, null: false, default: "api"

      # Encrypted deterministically, so a report finds its user, and so the member can link another
      # browser without the first one losing access.
      add_column :users, :user_script_token, :text
      add_index :users, :user_script_token, unique: true
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Postgres can't drop an enum value"
  end
end
