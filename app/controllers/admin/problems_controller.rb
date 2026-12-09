# Members whose tracking has a problem, on every site. Failing ones still cost the tracker a request every
# hour, so they come first and are what the badge counts; the rest wait on the member and cost nothing.
class Admin::ProblemsController < Admin::BaseController
  def index
    @failing = Connection.still_failing.includes(:user, :site).order(failure_count: :desc)
    @waiting = Connection.where(status: %i[needs_key needs_check]).includes(:user, :site)
      .order(Connection.arel_table[:polled_at].desc.nulls_last)
  end
end
