# Status checks, one class per kind of check. Each takes a Site and answers #check(url, purpose:) with an
# Outcome, or raises Engines::Withheld when nothing was learned: the site is paused or busy, or asked
# Sherlock to slow down. Probes never use a member's key or passkey.
module Probes
  # result: up, down or unknown. reason: nil when up. total_ms and http_status: nil when not measured.
  Outcome = Data.define(:result, :reason, :http_status, :total_ms, :cert_expires_at)

  # The job's purpose. The Test button on a site's page uses "status_test", which waits less.
  PURPOSE = "status"

  def self.for(target)
    (target.irc? ? Irc : Http).new(target.site)
  end
end
