module ClubHelper
  FILTER_PILL_CLASSES = "inline-flex items-center rounded-full px-3 py-1.5 text-sm font-medium transition-colors " \
    "focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary".freeze

  # A filter pill on the clubs index, styled like the library's genre pills.
  def club_filter_pill(label, url, active:)
    link_to label, url,
      class: [ FILTER_PILL_CLASSES, active ? "bg-primary text-primary-contrast" : "text-content-subtle hover:text-accent" ],
      aria: { current: (active ? "page" : nil) }
  end

  # "about every 4 weeks" from ClubStats#usual_gap: in weeks from two weeks on.
  # scope holds the texts for days and weeks.
  def club_pace(days, scope:)
    days < 14 ? t("#{scope}.days", count: days) : t("#{scope}.weeks", count: (days / 7.0).round)
  end

  # A slice of ClubStats#genre_slices: its genre, or "Other" for the rest.
  def genre_slice_name(slice)
    slice.genres.one? ? t("genres.#{slice.genres.first.key}") : t("club_insights.stats.genres_other")
  end

  def genre_slice_percent(slice)
    number_to_percentage(slice.share * 100, precision: 0)
  end

  # SVG path for a slice of a pie centred on 0,0, clockwise from the top.
  # start and share are fractions of the whole pie.
  def pie_slice_path(start, share, radius: 50)
    # An arc can't end where it begins, so a whole pie is two halves.
    if share > 0.9999
      return "M0 #{-radius}A#{radius} #{radius} 0 1 1 0 #{radius}A#{radius} #{radius} 0 1 1 0 #{-radius}Z"
    end

    from, to = [ start, start + share ].map do |fraction|
      angle = fraction * 2 * Math::PI
      "#{(radius * Math.sin(angle)).round(3)} #{(-radius * Math.cos(angle)).round(3)}"
    end
    "M0 0L#{from}A#{radius} #{radius} 0 #{share > 0.5 ? 1 : 0} 1 #{to}Z"
  end

  # Human label for the signed-in viewer's relationship to a club.
  # Returns nil when the viewer is not signed in or not a member, so callers
  # can skip rendering a status badge entirely.
  def club_member_role_label(club, user)
    return nil unless user

    membership = club.book_club_members.find_by(user: user)
    return nil unless membership
    return "Owner" if club.owner_id == user.id

    membership.admin? ? "Admin" : "Member"
  end

  # Whether the viewer can schedule new sessions. Mirrors the controller's
  # authorize_club_owner! check (club owner or a club admin).
  def can_schedule_reads?(club, user)
    return false unless user

    club.owner_id == user.id || club.book_club_members.exists?(user: user, role: :admin)
  end

  # Whether the viewer can edit a reading session. Mirrors the controller's
  # authorize_club_owner! check, plus the host of the read.
  def can_manage_book_read?(club, book_read, user)
    return false unless user
    return true if book_read.host_id == user.id

    club.owner_id == user.id || club.book_club_members.exists?(user: user, role: :admin)
  end

  # Short human hint for a meetup time, e.g. "In 18 days • Saturday Afternoon".
  def relative_meetup_hint(time)
    return if time.blank?

    days = (time.to_date - Time.zone.today).to_i
    phrase =
      if days.zero?
        t("today")
      elsif days == 1
        t("tomorrow")
      elsif days.positive?
        t("in_days", count: days)
      else
        t("days_ago", count: days.abs)
      end

    period = if time.hour < 12
      t("morning")
    elsif time.hour < 17
      t("afternoon")
    else
      t("evening")
    end

    "#{phrase} • #{I18n.t("date.day_names")[time.wday]} #{period}"
  end

  # URL for adding the book read meetup to Google Calendar.
  def google_calendar_url(book_read, book_club)
    return nil unless book_read&.meetup_time

    title = book_read.display_title("Book Club Meetup")
    details = "Book Club Meetup with #{book_club.name}. #{book_club_book_read_url(book_club, book_read)}"
    location = book_read.meetup_location_with_address || ""
    start_time = book_read.meetup_time.utc.strftime("%Y%m%dT%H%M%SZ")
    end_time = (book_read.meetup_time + 2.hours).utc.strftime("%Y%m%dT%H%M%SZ")

    query = {
      action: "TEMPLATE",
      text: "#{book_club.name}: #{title}",
      dates: "#{start_time}/#{end_time}",
      details: details,
      location: location
    }.to_query

    "https://calendar.google.com/calendar/render?#{query}"
  end
end
