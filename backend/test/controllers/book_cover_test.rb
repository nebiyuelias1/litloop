require "test_helper"

class BookCoverTest < ActionDispatch::IntegrationTest
  test "a cover that isn't a web URL can't be saved, so the proxy can't run it" do
    marker = Rails.root.join("tmp", "book_cover_#{SecureRandom.hex(4)}")

    assert_no_difference -> { Book.count } do
      post books_path, params: { book: { title: "Cover #{SecureRandom.hex(4)}", author: "Nobody", cover_image: "|touch #{marker}" } }
    end
    assert_response :unprocessable_content

    # Even one already stored (e.g. saved before the validation) is never run.
    book = Book.new(title: "Stored #{SecureRandom.hex(4)}", author: "Nobody")
    book.save!
    book.update_column(:cover_image, "|touch #{marker}")
    get cover_book_path(book)
    assert_response :not_found
    assert_not File.exist?(marker)
  end

  test "a dead cover link is a warning, not an error, and isn't refetched for a while" do
    book = Book.create!(title: "Dead #{SecureRandom.hex(4)}", author: "Nobody", cover_image: "https://covers.example.com/gone.jpg")
    fetches = 0
    fetch = ->(_url) { fetches += 1; raise RemoteImage::Unavailable, "HTTP 404" }
    log = StringIO.new
    logger = ActiveSupport::Logger.new(log)

    Rails.stub(:cache, ActiveSupport::Cache::MemoryStore.new) do
      Rails.stub(:logger, logger) do
        RemoteImage.stub(:fetch, fetch) do
          2.times do
            get cover_book_path(book)
            assert_response :not_found
          end
        end
      end
    end

    assert_equal 1, fetches
    assert_match "Book #{book.id} cover unavailable: HTTP 404", log.string
    assert_no_match(/Failed to proxy/, log.string)
  end

  test "a passing failure (site down, rate limited) is retried on the next request" do
    book = Book.create!(title: "Down #{SecureRandom.hex(4)}", author: "Nobody", cover_image: "https://covers.example.com/busy.jpg")
    fetches = 0
    fetch = ->(_url) { fetches += 1; raise RemoteImage::Error, "HTTP 503" }

    Rails.stub(:cache, ActiveSupport::Cache::MemoryStore.new) do
      RemoteImage.stub(:fetch, fetch) do
        2.times do
          get cover_book_path(book)
          assert_response :not_found
        end
      end
    end

    assert_equal 2, fetches
  end

  test "a broken cache still answers 404, not 500" do
    book = Book.create!(title: "Cache #{SecureRandom.hex(4)}", author: "Nobody", cover_image: "https://covers.example.com/gone.jpg")
    broken = ActiveSupport::Cache::MemoryStore.new
    def broken.write(*) = raise(ActiveRecord::StatementInvalid, "no such table: solid_cache_entries")

    Rails.stub(:cache, broken) do
      RemoteImage.stub(:fetch, ->(_url) { raise RemoteImage::Unavailable, "HTTP 404" }) do
        get cover_book_path(book)
      end
    end

    assert_response :not_found
  end
end
