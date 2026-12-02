# The Test button in a site's status checks: runs one check on the URL as typed, saves nothing, and
# answers with the row, open, showing what came back. It takes a slot from the site like any request.
class Admin::Sites::StatusTestsController < Admin::Sites::BaseController
  def create
    @target = @site.status_targets.find_by!(kind: params[:kind])
    @target.url = params.dig(:status_target, :url)
    outcome = @target.test if @target.valid?
    render_row(outcome:, error: (@target.errors[:url].to_sentence.then { "URL #{_1}." } if @target.errors.any?))
  rescue Engines::Withheld => withheld
    render_row(error: "Nothing was sent. #{withheld.message}")
  end

  private
    def render_row(outcome: nil, error: nil)
      render partial: "admin/sites/status_target", locals: { target: @target, latest: StatusCheck.latest_by_target(@target)[@target.id], outcome:, error:, open: true },
        status: error ? :unprocessable_entity : :ok
    end
end
