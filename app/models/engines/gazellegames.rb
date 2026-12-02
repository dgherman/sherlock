# GazelleGames. Gazelle underneath, but its API is api.php?request=..., with the key in an X-API-Key
# header, and answers {"status": "success", "response": {...}} or {"status": "failure", "error": "..."}.
# Every read is request=user&id=, the profile page: one request a poll. Only the first read of a key asks
# quick_user (the User permission) for the account's id; after that the connection's stored id is used.
#
# Read with the account's own key, the profile shows everything and carries the account's passkey;
# Sherlock only checks that it's there, so a key never reads another account's profile as its own. With
# the instance key (Site#instance_key?), it's what other members see, so only what the member's paranoia
# allows. Sherlock only reads members who put their opt-in link on it.
class Engines::Gazellegames
  MESSAGE_LIMIT = 200
  # What a profile may show besides uploaded and downloaded, depending on the member's paranoia. Unlike
  # other Gazelle sites, GGn profiles show gold, its bonus points.
  PROFILE_STATS = %i[ratio required_ratio bonus_points seeding leeching snatched uploads torrent_comments].freeze

  # The tracker answered, but with "failure" and a reason other than a bad key.
  class Failure < Engines::Error; end

  def initialize(site)
    @site = site
  end

  # external_user_id: the account Sherlock already knows the key is for, which saves the quick_user request.
  def fetch(api_key, external_user_id: nil)
    user_id = external_user_id || request(api_key, "quick_user").fetch("id")
    profile = request(api_key, "user", id: user_id)
    raise Engines::AccessDenied, "This #{@site.name} key is for another account. Add a key from your own." unless profile.fetch("personal").key?("passkey")

    stats_from(profile, user_id, nulls_are_zero: true)
  rescue KeyError, TypeError, ArgumentError, NoMethodError
    raise Engines::Error, "#{@site.name} sent a response Sherlock doesn't understand."
  end

  # The member's id from a profile link like https://gazellegames.net/user.php?id=123, or nil.
  def profile_user_id(uri)
    id = URI.decode_www_form(uri.query.to_s).to_h["id"].to_s
    id if uri.path == "/user.php" && id.match?(/\A[1-9]\d{0,9}\z/)
  end

  # Reads a member's profile with the instance key. Raises Engines::CheckNeeded when the member's opt-in
  # link isn't on it, before looking at anything else, or when the account is disabled or GGn won't show
  # the profile. Stats the profile hides come back nil. If GGn refuses the instance key itself, the whole
  # site pauses until the admin saves one that works.
  def fetch_profile(user_id, profile_code)
    profile = request(@site.instance_credential, "user", id: user_id)
    text = profile.values_at("profileText", "bbProfileText").join("\n")
    raise Engines::CheckNeeded, "The Sherlock link isn't on your #{@site.name} profile." unless Engines.opt_in_link?(text, profile_code)
    raise Engines::CheckNeeded, "#{@site.name} reports this account as disabled." if profile.dig("personal", "enabled") == false

    # With paranoia off nothing is hidden from other members either.
    stats_from(profile, user_id, nulls_are_zero: profile.dig("personal", "paranoiaText") == "Off")
  rescue Engines::AccessDenied
    @site.pause!(:key_refused)
    raise Engines::Paused, "Sherlock can't read #{@site.name} profiles right now. Try again later."
  rescue Failure
    raise Engines::CheckNeeded, "#{@site.name} didn't show this profile. The account may be disabled, or the link may be wrong."
  rescue KeyError, TypeError, NoMethodError
    raise Engines::Error, "#{@site.name} sent a response Sherlock doesn't understand."
  end

  # Before the admin's key reads everyone: it must work, and reach the user request for its own profile.
  # Returns the key's own user id.
  def check_instance_key(api_key)
    id = request(api_key, "quick_user").fetch("id")
    request(api_key, "user", id:)
    id.to_s
  rescue Failure => error
    raise Engines::Error, "#{error.message} The key needs the User permission, so Sherlock can read profiles."
  end

  private
    # GGn sends null rather than 0 for a count with nothing in it (no downloads yet, nothing seeding). When
    # the profile hides nothing, null is a reported zero; otherwise it may be hidden.
    def stats_from(profile, user_id, nulls_are_zero:)
      stats, personal, community = profile["stats"] || {}, profile["personal"] || {}, profile["community"] || {}
      count = nulls_are_zero ? ->(value) { value.nil? ? 0 : lenient_count(value) } : method(:lenient_count)
      Engines::Stats.new(
        external_user_id: user_id.to_s,
        external_username: profile.fetch("username"),
        uploaded: count.(stats["uploaded"]),
        downloaded: count.(stats["downloaded"]),
        ratio: decimal(stats["ratio"]),
        required_ratio: decimal(stats["requiredRatio"]),
        bonus_points: count.(stats["gold"]),
        seeding: count.(community["seeding"]),
        leeching: count.(community["leeching"]),
        snatched: count.(community["snatched"]),
        hit_and_runs: count.(personal["hnrs"]),
        user_class: personal["class"].presence,
        uploads: count.(community["uploaded"]),
        forum_posts: count.(community["posts"]),
        torrent_comments: count.(community["torrentComments"])
      )
    end

    def request(api_key, name, **params)
      uri = URI.join(@site.base_url, "/api.php")
      uri.query = URI.encode_www_form(request: name, **params)
      response = Engines::Http.get(uri, "X-API-Key" => api_key, site: @site)

      case response.code.to_i
      when 200
        body = parse(response.body)
        return body.fetch("response") if body["status"] == "success"

        raise Failure, "#{@site.name} said: #{message(body["error"], api_key)}"
      when 401, 403
        raise Engines::AccessDenied, "#{@site.name} returned #{response.code}. Your API key may be wrong, revoked, or missing the User permission."
      when 429
        raise Engines::RateLimited, "#{@site.name} asked us to slow down."
      else
        raise Engines::Error, "#{@site.name} returned HTTP #{response.code}."
      end
    end

    def parse(body)
      JSON.parse(body)
    rescue JSON::ParserError
      raise Engines::Error, "#{@site.name} sent a response that isn't JSON."
    end

    def message(text, api_key)
      text.to_s.scrub("").gsub(api_key, "[key]").squish.truncate(MESSAGE_LIMIT).presence || "no reason given"
    end

    # Profiles write large ratios with thousands separators, like "134,958.90841".
    def decimal(value)
      return if value.nil?

      BigDecimal(value.to_s.delete(","))
    rescue ArgumentError, TypeError
      nil
    end

    # A profile field paranoia may hide: nil when it's missing, null or not a number.
    def lenient_count(value)
      Integer(value.to_s.delete(","), exception: false) unless value.nil?
    end
end
