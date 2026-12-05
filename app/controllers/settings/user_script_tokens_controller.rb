class Settings::UserScriptTokensController < ApplicationController
  # The next Sherlock page makes a new token, and links the browser it's opened in, this one included.
  def destroy
    Current.user.unlink_user_scripts!
    redirect_to settings_user_script_path, notice: "Unlinked every browser. Each one links again once you open Sherlock in it.", status: :see_other
  end
end
