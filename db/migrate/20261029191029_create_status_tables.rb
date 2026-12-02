# Whether each site's website, tracker and IRC are up: one target per site and kind, every check it
# ran, and the outages those checks confirmed. Admin only for now.
class CreateStatusTables < ActiveRecord::Migration[8.1]
  def change
    create_enum :status_kind, %w[website tracker irc]
    create_enum :status_state, %w[up pending down unknown]
    create_enum :status_result, %w[up down unknown]
    create_enum :status_reason, %w[connectivity tls service blocked]

    create_table :status_targets do |t|
      t.references :site, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.enum :kind, enum_type: :status_kind, null: false
      # Null until someone knows the address.
      t.text :url
      t.boolean :is_enabled, null: false, default: false
      t.enum :state, enum_type: :status_state, null: false, default: "unknown"
      t.datetime :state_since, null: false, default: -> { "now()" }
      # Failed checks in a row.
      t.integer :failure_count, null: false, default: 0
      # The last leaf certificate seen. Null before one was seen.
      t.datetime :cert_expires_at
      # Null before the first check.
      t.datetime :checked_at
      t.datetime :next_check_at, null: false, default: -> { "now()" }

      t.timestamps
    end
    add_index :status_targets, %i[site_id kind], unique: true
    add_index :status_targets, :next_check_at, where: "is_enabled"
    add_check_constraint :status_targets, "NOT is_enabled OR url IS NOT NULL", name: "status_targets_enabled_has_url"
    add_check_constraint :status_targets, "(kind = 'irc' AND url ~ '^ircs://[^/:]+:[0-9]+$') OR (kind <> 'irc' AND url ~ '^https://')",
      name: "status_targets_url_format"
    # A 32-character hex run is what a passkey in an announce URL looks like. Checks never use one.
    add_check_constraint :status_targets, "url !~ '[0-9a-fA-F]{32}'", name: "status_targets_url_without_passkey"
    add_check_constraint :status_targets, "failure_count >= 0", name: "status_targets_failure_count_range"

    create_table :status_checks do |t|
      t.references :status_target, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.datetime :checked_at, null: false
      t.enum :result, enum_type: :status_result, null: false
      # Null when up.
      t.enum :reason, enum_type: :status_reason
      # Null when not measured: the check failed before an answer came.
      t.integer :total_ms
      # Null when there was no HTTP answer, and for IRC.
      t.integer :http_status, limit: 2

      t.timestamps
    end
    add_index :status_checks, %i[status_target_id checked_at], order: { checked_at: :desc }
    add_check_constraint :status_checks, "(result = 'up') = (reason IS NULL)", name: "status_checks_reason_unless_up"
    add_check_constraint :status_checks, "total_ms >= 0", name: "status_checks_total_ms_range"

    create_table :status_incidents do |t|
      t.references :status_target, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.enum :reason, enum_type: :status_reason, null: false
      t.datetime :started_at, null: false
      # Null while ongoing.
      t.datetime :ended_at

      t.timestamps
    end
    add_index :status_incidents, %i[status_target_id started_at]
    add_index :status_incidents, :status_target_id, unique: true, where: "ended_at IS NULL", name: "index_status_incidents_one_ongoing"
    add_check_constraint :status_incidents, "ended_at IS NULL OR ended_at >= started_at", name: "status_incidents_ends_after_start"

    reversible do |dir|
      dir.up do
        %w[status_targets status_checks status_incidents].each do |table|
          execute <<~SQL
            CREATE TRIGGER set_updated_at_on_#{table}
            BEFORE UPDATE ON #{table}
            FOR EACH ROW EXECUTE FUNCTION set_updated_at();
          SQL
        end
      end
    end
  end
end
