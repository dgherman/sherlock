# Redacted's required ratio, from its ratio rules and Gazelle's schedule: set by how much a member has
# downloaded, times the share of their snatches they don't seed, but never below what seeding all of
# them gives. It rises as they download, so a member at 0.05 today can be at 0.60 after another 80 GiB.
# The buffer is therefore how much more they can download before their ratio falls below the
# requirement at that point, assuming they keep seeding the same share. From 60 GiB uploaded that is
# always uploaded / 0.60 - downloaded.
class RequiredRatio
  GIB = 1024**3
  # Downloaded from, the required ratio at 0% seeded, and at 100% seeded. GiB, as Gazelle counts them.
  BRACKETS = [
    [ 0, "0", "0" ], [ 5, "0.15", "0" ], [ 10, "0.20", "0" ], [ 20, "0.30", "0.05" ], [ 30, "0.40", "0.10" ],
    [ 40, "0.50", "0.20" ], [ 50, "0.60", "0.30" ], [ 60, "0.60", "0.40" ], [ 80, "0.60", "0.50" ], [ 100, "0.60", "0.60" ]
  ].map { |from, unseeded, seeded| [ from * GIB, unseeded.to_r, seeded.to_r ] }.freeze
  # Redacted's own buffer, "the amount of data that can be downloaded until a 0.65 ratio is reached".
  TRACKER_BUFFER_RATIO = 0.65r
  SITES = %w[redacted].freeze

  # nil on trackers whose rules we don't know, which count at their reported required ratio instead.
  def self.for(site, **stats)
    new(**stats) if site.is_required_ratio_supported? && SITES.include?(site.slug)
  end

  def initialize(uploaded:, downloaded:, required_ratio:, seeding:, snatched:)
    @uploaded, @downloaded = uploaded, downloaded
    @unseeded_share = unseeded_share(required_ratio&.to_d&.to_r, seeding, snatched)
  end

  def buffer
    download_limit - @downloaded
  end

  # The buffer the tracker itself shows, so members can match it with theirs.
  def tracker_buffer
    (@uploaded / TRACKER_BUFFER_RATIO).floor - @downloaded
  end

  # The required ratio once the buffer is used up, so a change in upload and download counts at the
  # rate the member will be held to.
  def counted_ratio
    @uploaded.positive? ? Rational(@uploaded, download_limit) : brackets.first.last
  end

  # [downloaded from, required ratio] for the next rise in the required ratio, at the member's
  # seeding. nil when it stays where it is.
  def next_rise
    current = brackets.first.last
    brackets.drop(1).find { |*, ratio| ratio != current }&.values_at(0, 2)
  end

  private
    # The most the member can have downloaded and still meet the requirement. Below what they have
    # downloaded when they're already under it.
    def download_limit
      @download_limit ||= brackets.reduce(nil) do |limit, (from, to, ratio)|
        most = ratio.zero? ? to - 1 : (@uploaded / ratio).floor
        most = [ most, to - 1 ].min if to
        break limit if limit && most < from
        break most unless to && most == to - 1
        most
      end
    end

    # [from, to, required ratio] for the bracket the member is in and every one above it.
    def brackets
      @brackets ||= BRACKETS.each_with_index.filter_map do |(from, unseeded, seeded), index|
        to = BRACKETS.dig(index + 1, 0)
        [ from, to, [ unseeded * @unseeded_share, seeded ].max ] if to.nil? || @downloaded < to
      end
    end

    # 1 - seeding / snatched. The reported required ratio gives it, unless it sits at the bracket's floor,
    # where it only caps it and the seeding and snatched counts say more. Without either, assume nothing
    # is seeded.
    def unseeded_share(required_ratio, seeding, snatched)
      _, unseeded, seeded = BRACKETS.reverse.find { |from, *| @downloaded >= from }
      counted = 1 - [ Rational(seeding, snatched), 1 ].min if seeding && snatched&.positive?

      if required_ratio.nil? || unseeded.zero?
        counted || 1
      elsif required_ratio > seeded
        [ required_ratio / unseeded, 1 ].min
      else
        [ counted || 1, seeded / unseeded ].min
      end
    end
end
