require "test_helper"

class FindBookGenresJobTest < ActiveJob::TestCase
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

  test "tries again later when a provider couldn't answer" do
    Books::FindCategories.stub(:call, ->(_) { raise Books::FindCategories::LookupFailed }) do
      assert_enqueued_with(job: FindBookGenresJob) { FindBookGenresJob.perform_now(books(:one).id) }
    end
  end
end
