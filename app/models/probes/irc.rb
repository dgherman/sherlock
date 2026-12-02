require "socket"

# The IRC status check: a TLS connection to ircs://host:port that waits for the server's first line, then
# sends QUIT. No nick, no registration, so the network never sees a client.
#
# Networks hand out their servers through one name with several addresses. Every address is checked
# (at most MAX_SERVERS, at once), and the network is up when one answers, since an IRC client tries the
# next address too. The whole check takes one request slot from the site.
class Probes::Irc
  MAX_SERVERS = 4
  TIMEOUT = 10
  # Opens a TLS connection to one checked address and returns [first line, certificate]. Swapped in tests
  # so they never touch the network.
  mattr_accessor :connector, default: ->(ip, host, port) {
    Timeout.timeout(TIMEOUT) do
      tcp = Socket.tcp(ip.to_s, port, connect_timeout: TIMEOUT)
      context = OpenSSL::SSL::SSLContext.new.tap { _1.set_params(verify_mode: OpenSSL::SSL::VERIFY_PEER) }
      ssl = OpenSSL::SSL::SSLSocket.new(tcp, context).tap { _1.hostname = host; _1.sync_close = true }
      begin
        ssl.connect
        ssl.post_connection_check(host)
        line = ssl.gets or raise EOFError
        ssl.write("QUIT\r\n")
        [ line, ssl.peer_cert ]
      ensure
        ssl.close
      end
    end
  }

  def initialize(site)
    @site = site
  end

  def check(url, purpose: Probes::PURPOSE)
    uri = URI(url)
    Current.set(tracker_purpose: purpose) do
      ips = Engines::Http.public_addresses(uri.host).first(MAX_SERVERS)
      waited = Engines::Http.take_slot(@site)
      answers = ips.map { |ip| Thread.new { answer(ip, uri.host, uri.port) } }.map(&:value)
      report(answers, waited)
      outcome(answers)
    end
  rescue Engines::Withheld
    raise
  rescue Engines::Error
    Probes::Outcome.new(result: "down", reason: "connectivity", http_status: nil, total_ms: nil, cert_expires_at: nil)
  end

  private
    Answer = Data.define(:error, :ms, :cert_expires_at)

    def answer(ip, host, port)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      _line, cert = connector.call(ip, host, port)
      Answer.new(error: nil, ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round, cert_expires_at: cert&.not_after)
    rescue OpenSSL::SSL::SSLError
      Answer.new(error: "tls", ms: nil, cert_expires_at: nil)
    rescue Timeout::Error, SystemCallError, SocketError, IOError
      Answer.new(error: "connectivity", ms: nil, cert_expires_at: nil)
    end

    def outcome(answers)
      answered = answers.select { _1.error.nil? }
      if answered.any?
        Probes::Outcome.new(result: "up", reason: nil, http_status: nil, total_ms: answered.map(&:ms).min,
          cert_expires_at: answered.filter_map(&:cert_expires_at).min)
      else
        reason = answers.all? { _1.error == "tls" } ? "tls" : "connectivity"
        Probes::Outcome.new(result: "down", reason:, http_status: nil, total_ms: nil, cert_expires_at: nil)
      end
    end

    # Counted in /metrics like an HTTP request, with "answered" or the reason in place of a status.
    def report(answers, waited)
      status = answers.any? { _1.error.nil? } ? "answered" : answers.first.error
      Rails.event.notify("tracker.request", site: @site.slug, status:, purpose: Engines::Http.purpose, key_owner: @site.key_owner,
        wait: waited, duration: answers.filter_map(&:ms).min.to_f / 1000)
    end
end
