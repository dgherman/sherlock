class Settings::PrivaciesController < ApplicationController
  def update
    Current.user.update!(params.expect(user: [ :is_on_leaderboard ]))
    notice = Current.user.is_on_leaderboard? ? "You're on the leaderboard." : "You're private. Nobody else sees your stats."
    redirect_back_or_to settings_account_path, notice:
  end
end
