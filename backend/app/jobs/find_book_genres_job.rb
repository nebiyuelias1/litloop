# Looks up a book's categories so it gets its genres. Runs after the book is
# saved: search results arrive too fast to wait for every provider.
class FindBookGenresJob < ApplicationJob
  queue_as :default

  retry_on Books::FindCategories::LookupFailed, wait: 1.hour, attempts: 3 do |_job, error|
    Rails.logger.warn("[FindBookGenresJob] gave up: #{error.message}")
  end

  def perform(book_id)
    book = Book.find_by(id: book_id)
    return if book.nil? || Genres.for(book.source_categories).any?

    Books::FindCategories.call(book)
  end
end
