# One thing Sherlock checks to tell whether a site is up: its website, its tracker or its IRC. Every
# check starts off, and only the admin turns one on.
class StatusTarget < ApplicationRecord
  enum :kind, { website: "website", tracker: "tracker", irc: "irc" }
  enum :state, { up: "up", pending: "pending", down: "down", unknown: "unknown" }

  INTERVALS = { "website" => 5.minutes, "tracker" => 5.minutes, "irc" => 10.minutes }.freeze
  RETRY_AFTER = 1.minute
  # A failed check makes a target pending; this many in a row make it down and open an incident.
  FAILURES_BEFORE_DOWN = 3
  # How long the job holds a claimed target before another run may pick it again.
  CLAIM = 5.minutes
  PASSKEY = /\h{32}/

  belongs_to :site
  has_many :checks, class_name: "StatusCheck"
  has_many :incidents, class_name: "StatusIncident"
  has_many :alerts, class_name: "StatusAlert"

  normalizes :url, with: -> { _1.strip.presence }

  validates :url, presence: { message: "is needed to turn the check on" }, if: :is_enabled?
  validate :url_allowed, if: -> { url.present? }

  # A check that was switched, or now asks another address, starts over: its old state, failures and
  # certificate are about something else. An ongoing outage ends there.
  before_save :start_over, if: -> { will_save_change_to_is_enabled? || will_save_change_to_url? }

  scope :in_kind_order, -> { in_order_of(:kind, kinds.keys) }

  # Marks the targets that are due as taken for CLAIM, so runs of the job that overlap don't check one
  # twice, and returns them. The check itself sets the real next time.
  def self.claim_due!
    # uncached: the query cache would answer a second claim in the same job or request with the first.
    ids = uncached { connection.select_values(sanitize_sql([ <<~SQL, claim: CLAIM.to_i ])) }
      UPDATE status_targets t
      SET next_check_at = clock_timestamp() + make_interval(secs => :claim)
      WHERE t.id IN (
        SELECT s.id FROM status_targets s
        WHERE s.is_enabled AND s.next_check_at <= clock_timestamp()
        FOR UPDATE SKIP LOCKED
      )
      RETURNING t.id
    SQL
    where(id: ids).to_a
  end

  # Runs the check and records it. While the site is paused or busy, or after it answered 429, nothing
  # is recorded, and the check waits until the pause ends, or a minute if it has no end.
  def check!
    record!(Probes.for(self).check(url))
  rescue Engines::Withheld
    update!(next_check_at: [ site.paused_until, RETRY_AFTER.from_now ].compact.max)
  end

  # The Test button: checks the URL as it is now, saved or not, and records nothing.
  def test
    Probes.for(self).check(url, purpose: "status_test")
  end

  # Saves a check's outcome and moves the state: up, pending after a failure, down after
  # FAILURES_BEFORE_DOWN in a row. An unknown outcome (a Cloudflare challenge) changes nothing.
  def record!(outcome, at: Time.current)
    transaction do
      checks.create!(checked_at: at, result: outcome.result, reason: outcome.reason, total_ms: outcome.total_ms, http_status: outcome.http_status)
      case outcome.result
      when "up" then recovered(at)
      when "down" then failed(outcome.reason, at)
      end
      update!(checked_at: at, next_check_at: at + (pending? ? RETRY_AFTER : interval),
        cert_expires_at: outcome.cert_expires_at || cert_expires_at)
    end
    Rails.event.notify("status.checked", site: site.slug, kind:, result: outcome.result, duration: outcome.total_ms&./(1000.0))
  end

  def interval
    INTERVALS.fetch(kind)
  end

  def label
    irc? ? "IRC" : kind.capitalize
  end

  private
    # Followers start over too, without a push: the admin made this change, so nobody needs telling.
    def start_over
      now = Time.current
      incidents.ongoing.update_all(ended_at: now)
      alerts.update_all(notified_state: "up", outage_started_at: nil, notified_at: now)
      self.attributes = { state: :unknown, state_since: now, failure_count: 0, next_check_at: now }
      self.cert_expires_at = nil if will_save_change_to_url?
    end

    def recovered(at)
      ended = incidents.ongoing.update_all(ended_at: at).positive?
      self.attributes = { state: :up, state_since: at } unless up?
      self.failure_count = 0
      site.outage_over! if ended && !irc?
    end

    # state_since of a pending target is its first failed check, so an incident starts there.
    def failed(reason, at)
      self.failure_count += 1
      if down?
        nil
      elsif failure_count >= FAILURES_BEFORE_DOWN
        self.state = :down
        incidents.create!(reason:, started_at: state_since)
      elsif !pending?
        self.attributes = { state: :pending, state_since: at }
      end
    end

    def url_allowed
      errors.add(:url, "can't contain a passkey") if url.match?(PASSKEY)
      if irc?
        errors.add(:url, "must look like ircs://host:port") unless url.match?(%r{\Aircs://[^/:]+:\d+\z})
      else
        errors.add(:url, "must start with https://") unless url.start_with?("https://")
      end
    end
end
