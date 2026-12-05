# History a tracker shows its members, like PassThePopcorn's stats tab, which the user script can import
# from before Sherlock's first update. Imported snapshots say so in their source, and the member decides
# per tracker whether to import it.
class AddTrackerHistoryImports < ActiveRecord::Migration[8.1]
  disable_ddl_transaction! # ALTER TYPE ... ADD VALUE

  def up
    execute "ALTER TYPE snapshot_source ADD VALUE IF NOT EXISTS 'tracker_history'"

    transaction do
      create_enum :connection_history_import, %w[undecided wanted declined]
      add_column :connections, :history_import, :enum, enum_type: :connection_history_import, null: false, default: "undecided"
      # Whether the script last found history on the tracker for this member.
      add_column :connections, :is_history_available, :boolean, null: false, default: false
      # NULL until the history was imported, and again after the member removed it.
      add_column :connections, :history_imported_at, :datetime
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Postgres can't drop an enum value"
  end
end
