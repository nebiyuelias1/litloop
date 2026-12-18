require "test_helper"

class FindBookGenresJobTest < ActiveJob::TestCase
  # The fixtures tag books with genres, which counts as picked by hand.
  setup { BookTag.delete_all }

  test "looks up a book whose categories give no genre" do
    looked_up = []
    Books::FindCategories.stub(:call, ->(book) { looked_up << book.id }) do
      FindBookGenresJob.perform_now(books(:one).id)
      FindBookGenresJob.perform_now(0)
      books(:two).update_columns(source_categories: [ "Law" ])
      FindBookGenresJob.perform_now(books(:two).id)
    end
    assert_equal [ books(:one).id ], looked_up
  end

  test "doesn't look up a book whose genre was picked by hand" do
    books(:one).tags << tags(:one)
    Books::FindCategories.stub(:call, ->(_) { flunk "looked up" }) do
      assert_nothing_raised { FindBookGenresJob.perform_now(books(:one).id) }
    end
  end

  test "a retry still looks up a book that only got general fiction" do
    book = Book.create!(title: "Dune", author: "Frank Herbert", source_categories: [ "Fiction" ])
    looked_up = []
    Books::FindCategories.stub(:call, ->(found) { looked_up << found.id }) { FindBookGenresJob.perform_now(book.id) }
    assert_equal [ book.id ], looked_up
  end

  test "tries again later when a provider couldn't answer" do
    Books::FindCategories.stub(:call, ->(_) { raise Books::FindCategories::LookupFailed }) do
      assert_enqueued_with(job: FindBookGenresJob) { FindBookGenresJob.perform_now(books(:one).id) }
    end
  end
end
