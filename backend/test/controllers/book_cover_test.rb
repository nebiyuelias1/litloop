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
end
