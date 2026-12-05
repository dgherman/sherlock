# Trackers that only a user script in the member's own browser reads, from the pages the member is signed
# in to (app/views/user_scripts). The script sends the numbers to UserScripts::ReportsController, and
# Sherlock never contacts the tracker itself.
class Engines::UserScript
  def initialize(site)
    @site = site
  end

  def fetch(*, **)
    raise Engines::Error, "#{@site.name} is read by a user script in your browser, not by Sherlock."
  end
end
