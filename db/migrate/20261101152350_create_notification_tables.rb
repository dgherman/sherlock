# Push alerts about status checks, admin only for now: where each admin gets them (Pushover first),
# which checks they follow and what they were last told, and every push sent, for the hourly cap.
class CreateNotificationTables < ActiveRecord::Migration[8.1]
  def change
    create_enum :notification_channel_kind, %w[pushover]
    create_enum :status_alert_state, %w[up down]

    create_table :notification_channels do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.enum :kind, enum_type: :notification_channel_kind, null: false
      # Encrypted: Pushover's user key.
      t.text :credential, null: false
      # Null sends to all of the user's devices.
      t.text :device
      t.boolean :is_enabled, null: false, default: true
      # Null while the last push or test went through.
      t.text :last_error
      # Null before the first push.
      t.datetime :last_delivered_at

      t.timestamps
    end
    add_index :notification_channels, %i[user_id kind], unique: true
    add_check_constraint :notification_channels, "device ~ '^[A-Za-z0-9_-]{1,25}$'", name: "notification_channels_device_format"
    add_check_constraint :notification_channels, "char_length(last_error) <= 300", name: "notification_channels_last_error_length"

    create_table :status_alerts do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :status_target, null: false, foreign_key: { on_delete: :cascade }
      t.enum :notified_state, enum_type: :status_alert_state, null: false, default: "up"
      # When the user last heard about this check, or started following it.
      t.datetime :notified_at, null: false, default: -> { "now()" }
      # Null while the user was last told it's up.
      t.datetime :outage_started_at

      t.timestamps
    end
    add_index :status_alerts, %i[user_id status_target_id], unique: true
    add_check_constraint :status_alerts, "(notified_state = 'down') = (outage_started_at IS NOT NULL)", name: "status_alerts_outage_while_down"

    create_table :notification_deliveries do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.datetime :sent_at, null: false

      t.timestamps
    end
    add_index :notification_deliveries, %i[user_id sent_at]

    # How long a check has to stay down, and stay up again, before a push says so, in seconds, and the
    # most pushes an hour.
    add_column :users, :alert_down_after, :integer, null: false, default: 0
    add_column :users, :alert_up_after, :integer, null: false, default: 600
    add_column :users, :alert_max_per_hour, :integer, null: false, default: 6
    add_check_constraint :users, "alert_down_after IN (0, 300, 900, 1800)", name: "users_alert_down_after_values"
    add_check_constraint :users, "alert_up_after IN (600, 1800, 3600)", name: "users_alert_up_after_values"
    add_check_constraint :users, "alert_max_per_hour IN (3, 6, 12)", name: "users_alert_max_per_hour_values"

    reversible do |dir|
      dir.up do
        %w[notification_channels status_alerts notification_deliveries].each do |table|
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
