require "test_helper"

class Admin::BookClubsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    sign_in users(:one)
    @club = book_clubs(:one)
  end

  test "saves the city, online flag and application form from the admin form" do
    patch admin_book_club_path(@club), params: {
      book_club: { city: "hawassa", online: "1", application_form_url: "https://example.com/apply" }
    }

    @club.reload
    assert_equal "hawassa", @club.city
    assert @club.online
    assert_equal "https://example.com/apply", @club.application_form_url
  end

  test "clears the city when the blank option is chosen" do
    @club.update!(city: "taipei")

    patch admin_book_club_path(@club), params: { book_club: { city: "" } }

    assert_nil @club.reload.city
  end
end
