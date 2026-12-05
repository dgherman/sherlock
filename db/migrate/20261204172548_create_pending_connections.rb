# A tracker a member set up with the user script, before the script sent its first update. The connection
# only exists from that update on, since it needs the member's account on the tracker.
class CreatePendingConnections < ActiveRecord::Migration[8.1]
  def change
    create_table :pending_connections do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :site, null: false, foreign_key: { on_delete: :cascade }

      t.timestamps
    end
    add_index :pending_connections, %i[user_id site_id], unique: true

    reversible do |dir|
      dir.up do
        execute <<~SQL
          CREATE TRIGGER set_updated_at_on_pending_connections
          BEFORE UPDATE ON pending_connections
          FOR EACH ROW EXECUTE FUNCTION set_updated_at();
        SQL
      end
    end
  end
end
