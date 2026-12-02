# Whether other users see this user on the leaderboard. Off until the user opts in.
class AddIsOnLeaderboardToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :is_on_leaderboard, :boolean, null: false, default: false
  end
end
