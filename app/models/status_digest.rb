# The one push a run of NotifyStatusChangesJob sends a user: every change since their last push, in
# their time zone. When most of what they follow is down at once, the cause is more likely Sherlock's
# own connection, so the push says that instead of listing every check.
class StatusDigest
  include StatusHelper

  REASONS = { "connectivity" => "no answer", "tls" => "TLS failed", "service" => "error answer", "blocked" => "blocked" }.freeze
  # At least this many checks down, and more than half of those followed, reads as Sherlock's problem.
  MASS_OUTAGE = 3

  def initialize(user, changes, at:, following:, down:, more_after: nil)
    @user, @changes, @at, @following, @down, @more_after = user, changes, at, following, down, more_after
  end

  def to_h
    { title:, message:, priority: @changes.all? { _1.event != :down } ? -1 : 0, url: }
  end

  private
    def title
      return "#{@down} of #{@following} checks down" if mass_outage?
      return "#{@changes.size} status changes" if @changes.many?

      change = @changes.first
      { down: "#{name(change)} is down", up: "#{name(change)} is back up", was_down: "#{name(change)} was down" }.fetch(change.event)
    end

    def message
      lines = @changes.map { line(_1) }
      lines.unshift("Sherlock's own connection may be the problem.") if mass_outage?
      lines << "More alerts after #{time(@more_after)}." if @more_after
      lines.join("\n")
    end

    def line(change)
      drops = " Dropped #{change.drops} times." if change.drops > 1
      case change.event
      when :down then "#{name(change)} is down since #{time(change.started_at)} (#{REASONS.fetch(change.reason)})."
      when :up then "#{name(change)} is back up after #{status_duration(change.ended_at - change.started_at)}.#{drops}"
      when :was_down then "#{name(change)} was down #{time(change.started_at)}–#{time(change.ended_at)} (#{REASONS.fetch(change.reason)}).#{drops}"
      end
    end

    def mass_outage?
      @down >= MASS_OUTAGE && @down * 2 > @following && @changes.count { _1.event == :down } >= MASS_OUTAGE
    end

    # "RED tracker", "Redacted IRC": the user's choice of short or full names.
    def name(change)
      target = change.alert.status_target
      site = @user.is_tracker_name_short? ? target.site.short_name : target.site.name
      "#{site} #{target.irc? ? "IRC" : target.kind}"
    end

    def time(at)
      at.in_time_zone(@user.time_zone).strftime("%H:%M")
    end

    def url
      Rails.application.routes.url_helpers.status_url(**(Rails.application.config.action_controller.default_url_options || { host: Rails.configuration.x.app_host }))
    end
end
