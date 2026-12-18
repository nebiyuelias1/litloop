module BookTimelineHelper
  def timeline_year(year)
    year.negative? ? t("book_timeline.year_bc", year: -year) : year.to_s
  end

  def timeline_decade(decade)
    decade.negative? ? t("book_timeline.decade_bc", decade: -decade) : t("book_timeline.decade", decade: decade)
  end

  # Spine thickness in px, by page count; thinner books where there's no count.
  def timeline_spine_height(book, min:, max:)
    pages = book.page_count.to_i
    return min unless pages.positive?

    (min + (max - min) * [ pages / 600.0, 1 ].min).round
  end
end
