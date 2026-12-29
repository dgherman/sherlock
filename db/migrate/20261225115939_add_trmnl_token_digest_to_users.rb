# A SHA-256 of the token the user's TRMNL display reads their stats with. NULL means it can't.
class AddTrmnlTokenDigestToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :trmnl_token_digest, :text
    add_index :users, :trmnl_token_digest, unique: true
  end
end
