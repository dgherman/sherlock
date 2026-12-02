# The website and tracker status checks: one GET to the target's URL through Engines::Http, so it takes
# the site's request slot like any other request. A tracker URL is the announce URL with 32 x's in place
# of the passkey: the tracker answers it itself, where a bare /announce only reaches the web server.
#
# Cloudflare sits in front of many trackers. Its challenge page comes from its own edge, so it says
# nothing about the site behind it, and counts as unknown. When Cloudflare can't reach the site it
# answers with its own codes (520-524, 530, and 525/526 when TLS to the site fails), which are outages.
class Probes::Http
  CLOUDFLARE_TLS = [ 525, 526 ].freeze
  CLOUDFLARE_UNREACHABLE = [ 520, 521, 522, 523, 524, 530 ].freeze

  def initialize(site)
    @site = site
  end

  def check(url, purpose: Probes::PURPOSE)
    http = Engines::Http.new(URI(url), site: @site)
    response = Current.set(tracker_purpose: purpose) { http.get({}) }
    # The site asked Sherlock to slow down and is paused by now. That says nothing about whether it's up.
    raise Engines::RateLimited, "#{@site.name} asked Sherlock to slow down." if response.code == "429"

    result, reason = judge(response)
    Probes::Outcome.new(result:, reason:, http_status: response.code.to_i, total_ms: (http.duration * 1000).round,
      cert_expires_at: http.cert_expires_at)
  rescue Engines::Withheld
    raise
  rescue Engines::Error => error
    reason = error.cause.is_a?(OpenSSL::SSL::SSLError) ? "tls" : "connectivity"
    Probes::Outcome.new(result: "down", reason:, http_status: nil, total_ms: nil, cert_expires_at: nil)
  end

  private
    def judge(response)
      code = response.code.to_i
      # Cloudflare answered for the site, so whether the site works can't be told.
      if response["cf-mitigated"] == "challenge" then [ "unknown", "blocked" ]
      elsif code < 400 then [ "up", nil ]
      elsif CLOUDFLARE_TLS.include?(code) then [ "down", "tls" ]
      elsif CLOUDFLARE_UNREACHABLE.include?(code) then [ "down", "connectivity" ]
      else [ "down", "service" ]
      end
    end
end
