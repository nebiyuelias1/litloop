module BookLookup
  Result = Struct.new(
    :title,
    :author,
    :description,
    :cover_image,
    :isbn,
    :publisher,
    :published_at,
    :page_count,
    :language,
    :categories,
    :source,
    :source_url,
    :confidence,
    :candidates,
    # Every provider result folded into this one by BookLookup::Merger,
    # as [{ source:, source_url: }], best-ranked first.
    :sources,
    keyword_init: true
  )
end
