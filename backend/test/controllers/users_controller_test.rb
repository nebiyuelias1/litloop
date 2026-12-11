require "test_helper"

class UsersControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @me = users(:one)
    @other = users(:two)
  end

  test "profiles require sign-in" do
    get user_path(@other)
    assert_redirected_to new_user_session_path
  end

  test "own profile shows the masked email and account controls" do
    sign_in @me
    get profile_path

    assert_response :success
    assert_select "h1", text: @me.to_s
    assert_includes response.body, @me.anonymized_email
    assert_select "header a[href=?][aria-label]", edit_user_registration_path
    # Sign out lives in Settings now
    assert_select "header form[action=?]", destroy_user_session_path, count: 0
  end

  test "someone else's profile shows them, without their email or account controls" do
    sign_in @me
    get user_path(@other)

    assert_response :success
    assert_select "h1", text: @other.to_s
    assert_not_includes response.body, @other.anonymized_email
    assert_select "a[href=?]", edit_user_registration_path, count: 0
    assert_select "form[action=?]", destroy_user_session_path, count: 0
  end

  test "profile lists the user's reviews, clubs and bookshelf" do
    sign_in @me
    get user_path(@other)

    assert_includes response.body, reviews(:two).body
    assert_select "a[href=?]", book_club_path(book_clubs(:two))
  end

  test "private clubs only show to viewers who can see them" do
    secret = BookClub.create!(name: "Secret Circle", owner: @other, is_private: true,
                              application_form_url: "https://example.com/apply")

    sign_in users(:three)
    get user_path(@other)
    assert_not_includes response.body, "Secret Circle"

    BookClubMember.create!(user: users(:three), book_club: secret)
    get user_path(@other)
    assert_includes response.body, "Secret Circle"
  end

  test "avatars link to the member's profile" do
    sign_in @me
    get book_path(books(:two))

    assert_select "a[href=?][aria-label]", user_path(@other)
  end

  test "clubs tab is open by default and ?tab= opens another" do
    sign_in @me
    get user_path(@other)
    assert_select "[role=tab][aria-selected=true]#profile-tab-clubs"
    assert_select "#profile-panel-reads[hidden]"

    get user_path(@other, tab: "reviews")
    assert_select "[role=tab][aria-selected=true]#profile-tab-reviews"
    assert_select "#profile-panel-clubs[hidden]"
  end

  test "review pages load in place" do
    (UsersController::REVIEWS_PAGE_SIZE + 1).times do |i|
      Review.create!(user: @other, book: books(:one), body: "Review number #{i}")
    end

    sign_in @me
    get user_path(@other, tab: "reviews")
    assert_select "turbo-frame#user-reviews-page-2"

    get reviews_user_path(@other, page: 2), headers: { "Turbo-Frame" => "frame" }
    assert_response :success
    assert_select "turbo-frame#user-reviews-page-2 article", minimum: 1
  end

  test "your own empty profile points to a next step" do
    sign_in users(:three)
    get profile_path

    assert_select "#profile-panel-clubs a[href=?]", book_clubs_path
    assert_select "#profile-panel-reads a[href=?]", book_clubs_path
    assert_select "#profile-panel-reviews a[href=?]", books_path
  end

  test "reads tab shows upcoming reads and past reads with their club and event" do
    past = book_reads(:two)
    past.update_column(:meetup_time, 3.days.ago)

    sign_in @me
    get user_path(@other, tab: "reads")

    assert_select "#profile-panel-reads a[href=?]", book_club_book_read_path(book_clubs(:two), past) do
      assert_select "*", text: /#{Regexp.escape(book_clubs(:two).name)}/
      assert_select "*", text: /Dreamers cafe/
      assert_select "*", text: I18n.t("users.show.hosted")
    end
  end

  test "reads in a private club stay hidden from viewers outside it" do
    secret = BookClub.create!(name: "Secret Circle", owner: @other, is_private: true,
                              application_form_url: "https://example.com/apply")
    read = BookRead.create!(book_club: secret, host: @other, book: books(:one),
                            meetup_time: 2.days.from_now, meetup_location: "Hidden Room")
    read.update_column(:meetup_time, 2.days.ago)

    sign_in users(:three)
    get user_path(@other, tab: "reads")
    assert_not_includes response.body, "Hidden Room"

    get reads_user_path(@other, page: 1), headers: { "Turbo-Frame" => "frame" }
    assert_not_includes response.body, "Hidden Room"
  end

  test "a visitor sees the clubs they share with the member" do
    BookClubMember.create!(user: @me, book_club: book_clubs(:two)) unless book_clubs(:two).has_member?(@me)

    sign_in @me
    get user_path(@other)
    assert_select "header a[href=?]", book_club_path(book_clubs(:two)), text: book_clubs(:two).name

    get profile_path
    assert_select "header a[href=?]", book_club_path(book_clubs(:two)), count: 0
  end

  test "past reads show the member's own rating and RSVP-based wording" do
    past = book_reads(:two)
    past.update_column(:meetup_time, 3.days.ago)
    Rating.find_or_initialize_by(user: @other, book: past.book).update!(score: 4)

    sign_in @me
    get user_path(@other, tab: "reads")
    assert_select "#profile-panel-reads [role=img][aria-label=?]", I18n.t("books.show.rated_out_of_5", score: 4)
  end

  test "signed-out visitors see avatars without a link to the sign-in-only profile" do
    get book_path(books(:two))
    assert_response :success
    assert_select "a[href=?]", user_path(@other), count: 0
  end

  test "show-more pages opened outside their frame go to the profile tab" do
    sign_in @me
    get reads_user_path(@other, page: 2)
    assert_redirected_to user_path(@other, tab: "reads")

    get reviews_user_path(@me, page: 2)
    assert_redirected_to profile_path(tab: "reviews")
  end

  test "a malformed page number falls back to the first page" do
    sign_in @me
    get reviews_user_path(@other, "page[]": 2), headers: { "Turbo-Frame" => "frame" }
    assert_response :success
  end

  test "the reads frame is in the response even when there are no reads" do
    sign_in users(:three)
    get user_path(users(:three), tab: "reads")
    assert_select "turbo-frame#profile-reads a[href=?]", book_clubs_path
  end

  test "someone else's profile is titled with their name, never My Profile" do
    @other.update_columns(name: nil)
    sign_in @me
    get user_path(@other)
    assert_select "title", text: /#{Regexp.escape(@other.to_s)}/
  end

  test "a member's uploaded photo opens whole from the avatar on their profile" do
    @other.update!(photo: fixture_file_upload("thirds.png", "image/png"), photo_crop: { x: 0, y: 0, width: 0.5, height: 0.75 })
    sign_in @me
    get user_path(@other)

    assert_select "header button[aria-haspopup=dialog][aria-label=?][onclick*=?]",
      "View #{@other}'s photo", "profile-photo-dialog"
    assert_select "dialog#profile-photo-dialog" do
      assert_select "h2", text: @other.to_s
      assert_select "img[src*='/rails/active_storage/representations/'][alt=?][loading=lazy]", "#{@other}'s profile photo"
      assert_select "a[href=?]", edit_user_registration_path, count: 0
    end
  end

  test "your own photo viewer offers a way to change it" do
    @me.update!(photo: fixture_file_upload("thirds.png", "image/png"))
    sign_in @me
    get profile_path

    assert_select "dialog#profile-photo-dialog a[href=?]", edit_user_registration_path, text: "Change photo"
  end

  test "a member's sign-in picture opens from their profile too, as large as Google serves it" do
    @other.update!(avatar_url: "https://lh3.googleusercontent.com/a/ACg8ocK=s96-c")
    sign_in @me
    get user_path(@other)

    assert_select "header button[aria-haspopup=dialog][aria-label=?]", "View #{@other}'s photo"
    assert_select "dialog#profile-photo-dialog img[src=?][referrerpolicy=no-referrer]",
      "https://lh3.googleusercontent.com/a/ACg8ocK=s1600"
  end

  test "with only the drawn reader, the avatar opens nothing" do
    @other.update!(avatar_url: nil)
    sign_in @me
    get user_path(@other)

    assert_select "dialog#profile-photo-dialog", count: 0
    assert_select "header button[aria-haspopup=dialog]", count: 0
  end
end
